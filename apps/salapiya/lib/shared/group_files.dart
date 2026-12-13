import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/app_lock.dart' show AppLock;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/bounded_file_read.dart';
import '../finance/file_preview.dart';
import '../local/finance_domain.dart';

/// Group attachments (0.8, Simpler groups review 2, rule R14): pictures and
/// PDFs on notes, polls, poll options, questions and replies.
///
/// Pictures are decoded and drawn again as a PNG of at most 1280 px on the
/// device, so only pixels are uploaded. PDFs are checked by their first bytes
/// and never opened inside the app: they're saved as a copy. Nothing is
/// scanned, and a PDF says so. The bytes live in a private bucket only the
/// group's members can read; a row keeps references in its `files` field.

/// The most a stored file may be, after a picture is drawn again.
const maxFileBytes = 5 * 1024 * 1024;

/// The most a picked picture may be before it's made smaller.
const maxPickedPicture = 25 * 1024 * 1024;

/// The longest side a stored picture keeps.
const maxPictureSide = 1280;

/// How many a thing may hold.
const maxNoteFiles = 10, maxPostFiles = 4, maxOptionFiles = 1;

/// One attachment, as a row refers to it: `<uuid>.<png|pdf>|<bytes>|<name>`.
class GroupFile {
  const GroupFile({
    required this.id,
    required this.ext,
    required this.bytes,
    required this.name,
  });
  final String id, ext, name;
  final int bytes;
  bool get picture => ext == 'png';
  String get object => '$id.$ext';
  String get line => '$object|$bytes|$name';

  /// Where it's kept in the bucket: under its group.
  String path(String group) => '$group/$object';

  static GroupFile? parse(String line) {
    final m = RegExp(r'^([0-9a-f-]{36})\.(png|pdf)\|([0-9]+)\|(.+)$')
        .firstMatch(line);
    if (m == null) return null;
    return GroupFile(
      id: m.group(1)!,
      ext: m.group(2)!,
      bytes: int.parse(m.group(3)!),
      name: m.group(4)!,
    );
  }
}

List<GroupFile> parseFiles(String raw) => [
  for (final line in raw.split('\n')) ?GroupFile.parse(line),
];

String writeFiles(Iterable<GroupFile> files) =>
    [for (final f in files) f.line].join('\n');

/// A name the field can hold: no `|` or control characters, at most 120
/// characters, ending in what the file now is.
String fileName(String picked, String ext) {
  var base = p
      .basenameWithoutExtension(picked)
      .replaceAll(RegExp(r'[|\x00-\x1f\x7f]'), ' ')
      .replaceFirst(RegExp(r'^\.+'), '')
      .trim();
  if (base.isEmpty) base = ext == 'pdf' ? 'Document' : 'Picture';
  final most = 120 - ext.length - 1;
  if (base.length > most) base = base.substring(0, most).trim();
  return '$base.$ext';
}

bool isPdf(Uint8List b) =>
    b.length > 5 &&
    b[0] == 0x25 &&
    b[1] == 0x50 &&
    b[2] == 0x44 &&
    b[3] == 0x46 &&
    b[4] == 0x2d;

bool isPng(Uint8List b) =>
    b.length > 8 &&
    b[0] == 0x89 &&
    b[1] == 0x50 &&
    b[2] == 0x4e &&
    b[3] == 0x47;

bool isJpeg(Uint8List b) =>
    b.length > 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff;

/// A picture drawn again as a PNG, its longest side at most [side]. Only
/// pixels survive, whatever else the original carried.
Future<Uint8List> redrawPicture(
  Uint8List bytes, {
  int side = maxPictureSide,
}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  try {
    final w = descriptor.width, h = descriptor.height;
    final longest = math.max(w, h);
    final scale = longest > side ? side / longest : 1.0;
    final codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (w * scale).round()),
      targetHeight: math.max(1, (h * scale).round()),
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    if (data == null) reject('This picture can’t be read. Choose another.');
    return data.buffer.asUint8List();
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}

/// What a picked file becomes before it's stored: a picture drawn again as
/// a PNG, or a PDF as it is. Anything else is refused, as is anything over
/// the limit.
Future<(Uint8List, String)> prepareFile(Uint8List bytes) async {
  if (isPdf(bytes)) {
    if (bytes.length > maxFileBytes) {
      reject('This PDF is over 5 MB. Choose a smaller one.');
    }
    return (bytes, 'pdf');
  }
  if (isPng(bytes) || isJpeg(bytes)) {
    final png = await redrawPicture(bytes);
    if (png.length > maxFileBytes) {
      reject(
        'This picture is still over 5 MB once made smaller. Choose another.',
      );
    }
    return (png, 'png');
  }
  reject('Choose a picture (PNG or JPEG) or a PDF.');
}

/// Where a group's attachments live.
abstract class AttachmentStore {
  /// Adding needs a connection; reading cached ones doesn't.
  bool get canAdd;
  Future<void> upload(String group, GroupFile file, Uint8List bytes);

  /// The file's bytes, from the cache when they're there. Null when they
  /// can't be had right now (offline and not cached).
  Future<Uint8List?> read(String group, GroupFile file);
  Future<void> remove(String group, GroupFile file);
}

/// The demo's and tests' store: everything in memory. Seeded pictures are
/// drawn the first time they're read.
class MemoryAttachments implements AttachmentStore {
  MemoryAttachments({Map<String, Future<Uint8List> Function()>? seeded})
    : _seeded = {...?seeded};
  final _bytes = <String, Uint8List>{};
  final Map<String, Future<Uint8List> Function()> _seeded;
  final removed = <String>[];
  @override
  bool canAdd = true;
  @override
  Future<void> upload(String group, GroupFile file, Uint8List bytes) async {
    _bytes[file.path(group)] = bytes;
  }

  @override
  Future<Uint8List?> read(String group, GroupFile file) async {
    final key = file.path(group);
    if (_bytes[key] case final b?) return b;
    final make = _seeded[file.object];
    if (make == null) return null;
    return _bytes[key] = await make();
  }

  @override
  Future<void> remove(String group, GroupFile file) async {
    removed.add(file.path(group));
    _bytes.remove(file.path(group));
  }
}

/// The real store: the private `group-files` bucket, with a cache on this
/// device under the profile's own folder.
class SupabaseAttachments implements AttachmentStore {
  SupabaseAttachments({required this.client, required this.profile});

  /// Null while signed out.
  final SupabaseClient? Function() client;
  final String Function() profile;
  static const bucket = 'group-files';

  @override
  bool get canAdd => client()?.auth.currentSession != null;

  Future<File> _cached(String group, GroupFile file) async {
    final support = await getApplicationSupportDirectory();
    return File(
      p.join(support.path, 'group-files', profile(), group, file.object),
    );
  }

  @override
  Future<void> upload(String group, GroupFile file, Uint8List bytes) async {
    final c = client();
    if (c == null) reject('Adding a file needs a connection.');
    await c.storage
        .from(bucket)
        .uploadBinary(
          file.path(group),
          bytes,
          fileOptions: FileOptions(
            contentType: file.picture ? 'image/png' : 'application/pdf',
          ),
        );
    final cached = await _cached(group, file);
    await cached.parent.create(recursive: true);
    await cached.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<Uint8List?> read(String group, GroupFile file) async {
    final cached = await _cached(group, file);
    if (await cached.exists()) return cached.readAsBytes();
    final c = client();
    if (c == null) return null;
    try {
      final bytes = await c.storage.from(bucket).download(file.path(group));
      await cached.parent.create(recursive: true);
      await cached.writeAsBytes(bytes, flush: true);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> remove(String group, GroupFile file) async {
    final c = client();
    if (c == null) reject('Removing a file needs a connection.');
    await c.storage.from(bucket).remove([file.path(group)]);
    final cached = await _cached(group, file);
    if (await cached.exists()) await cached.delete();
  }
}

/// Picks a file, makes it ready and uploads it. Null when nothing was
/// picked; a rule's refusal when it can't be added.
Future<GroupFile?> pickAndUpload(
  AttachmentStore store,
  String group, {
  bool pictureOnly = false,
}) async {
  if (!store.canAdd) reject('Adding a file needs a connection.');
  final picked = await AppLock.trip(() => FilePicker.pickFile());
  if (picked == null) return null;
  final raw = await readBoundedFinancialFile(picked, maxPickedPicture);
  if (pictureOnly && isPdf(raw)) reject('Choose a picture (PNG or JPEG).');
  final (bytes, ext) = await prepareFile(raw);
  final file = GroupFile(
    id: newLocalId(),
    ext: ext,
    bytes: bytes.length,
    name: fileName(picked.name, ext),
  );
  await store.upload(group, file, bytes);
  return file;
}

/// What a file's size reads as: "240 KB", "1.2 MB".
String fileSize(int bytes) => bytes < 1024 * 1024
    ? '${math.max(1, (bytes / 1024).round())} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

/// Attachments as a gallery: pictures as thumbnails that open full size,
/// PDFs as file cards with Save a copy and "Not scanned". [onRemove] shows a
/// remove control on each, for whoever may.
class FileGallery extends StatelessWidget {
  const FileGallery({
    super.key,
    required this.store,
    required this.group,
    required this.files,
    this.onRemove,
    this.thumb = Space.xxxl * 2,
    this.center = false,
  });
  final AttachmentStore store;
  final String group;
  final List<GroupFile> files;
  final ValueChanged<GroupFile>? onRemove;
  final double thumb;

  /// Pictures centred in the space (review 3: a poll's and a note's).
  final bool center;

  @override
  Widget build(BuildContext context) {
    final pictures = [
      for (final f in files)
        if (f.picture) f,
    ];
    final pdfs = [
      for (final f in files)
        if (!f.picture) f,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pictures.isNotEmpty)
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            alignment: center ? WrapAlignment.center : WrapAlignment.start,
            children: [
              for (final f in pictures)
                _Thumb(
                  key: ValueKey('file-${f.id}'),
                  store: store,
                  group: group,
                  file: f,
                  size: thumb,
                  onRemove: onRemove == null ? null : () => onRemove!(f),
                ),
            ],
          ),
        if (pictures.isNotEmpty && pdfs.isNotEmpty)
          const SizedBox(height: Space.sm),
        for (final f in pdfs)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: _PdfCard(
              key: ValueKey('file-${f.id}'),
              store: store,
              group: group,
              file: f,
              onRemove: onRemove == null ? null : () => onRemove!(f),
            ),
          ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    super.key,
    required this.store,
    required this.group,
    required this.file,
    required this.size,
    this.onRemove,
  });
  final AttachmentStore store;
  final String group;
  final GroupFile file;
  final double size;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return FutureBuilder<Uint8List?>(
      future: store.read(group, file),
      builder: (context, snap) {
        final bytes = snap.data;
        final picture = ClipRRect(
          borderRadius: BorderRadius.circular(Radii.control),
          child: Container(
            width: size,
            height: size,
            color: c.subtle,
            alignment: Alignment.center,
            child: bytes == null
                ? Icon(
                    snap.connectionState == ConnectionState.done
                        ? Icons.cloud_off_outlined
                        : Icons.image_outlined,
                    color: c.secondary,
                  )
                : Image.memory(
                    bytes,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    cacheWidth: (size * 2).round(),
                  ),
          ),
        );
        return Semantics(
          button: true,
          label: 'Picture ${file.name}',
          child: Stack(
            children: [
              Pressable(
                onTap: bytes == null
                    ? null
                    : () => showAdaptiveModal<void>(
                        context,
                        title: file.name,
                        purpose: ModalPurpose.choice,
                        primary: null,
                        secondary: const ModalAction.cancel(label: 'Close'),
                        body: ImagePreview(
                          bytes: bytes,
                          decodeWidth: maxPictureSide,
                          height: previewSize(context).height,
                        ),
                      ),
                radius: Radii.control,
                child: picture,
              ),
              if (onRemove != null)
                PositionedDirectional(
                  top: Space.xxs,
                  end: Space.xxs,
                  child: AppIconButton(
                    key: ValueKey('file-remove-${file.id}'),
                    icon: Icons.close,
                    tooltip: 'Remove ${file.name}',
                    variant: AppIconButtonVariant.destructive,
                    onPressed: onRemove,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PdfCard extends StatelessWidget {
  const _PdfCard({
    super.key,
    required this.store,
    required this.group,
    required this.file,
    this.onRemove,
  });
  final AttachmentStore store;
  final String group;
  final GroupFile file;
  final VoidCallback? onRemove;

  Future<void> save(BuildContext context) async {
    final bytes = await store.read(group, file);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (bytes == null) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('This file needs a connection the first time.'),
        ),
      );
      return;
    }
    final uri = await AppLock.trip(
      () => FilePicker.saveFile(fileName: file.name, bytes: bytes),
    );
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          uri == null ? 'Copy cancelled.' : 'Copy saved. It isn’t scanned, so open it only if you trust who sent it.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: c.divider),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      padding: const EdgeInsets.all(Space.sm),
      child: Row(
        children: [
          Icon(Icons.picture_as_pdf_outlined, color: c.secondary),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(file.name, style: text.titleSmall),
                Text(
                  '${fileSize(file.bytes)} · Not scanned. Open it only if you trust who sent it.',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          AppButton.secondary(
            'Save a copy',
            key: ValueKey('file-save-${file.id}'),
            icon: Icons.download_outlined,
            onPressed: () => save(context),
          ),
          if (onRemove != null)
            AppIconButton(
              key: ValueKey('file-remove-${file.id}'),
              icon: Icons.close,
              tooltip: 'Remove ${file.name}',
              variant: AppIconButtonVariant.destructive,
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}

/// A field with no frame of its own, for a box that draws one (a reply
/// box, a note's title and text): no border in any state, and room around
/// the text (review 3).
InputDecoration bareInput(String hint) => InputDecoration(
  hintText: hint,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  disabledBorder: InputBorder.none,
  errorBorder: InputBorder.none,
  focusedErrorBorder: InputBorder.none,
  filled: false,
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(vertical: Space.sm),
);

/// One picture inside a note's text: centred, at most 480 wide, opening
/// full size on a tap (review 3).
class FilePicture extends StatelessWidget {
  const FilePicture({
    super.key,
    required this.store,
    required this.group,
    required this.file,
  });
  final AttachmentStore store;
  final String group;
  final GroupFile file;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return FutureBuilder<Uint8List?>(
      future: store.read(group, file),
      builder: (context, snap) {
        final bytes = snap.data;
        final box = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Space.xxxl * 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.control),
            child: bytes == null
                ? Container(
                    height: Space.xxxl * 4,
                    color: c.subtle,
                    alignment: Alignment.center,
                    child: Icon(Icons.image_outlined, color: c.secondary),
                  )
                : Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    cacheWidth: maxPictureSide,
                  ),
          ),
        );
        return Center(
          child: Semantics(
            button: true,
            label: 'Picture ${file.name}',
            child: Pressable(
              onTap: bytes == null
                  ? null
                  : () => showAdaptiveModal<void>(
                      context,
                      title: file.name,
                      purpose: ModalPurpose.choice,
                      primary: null,
                      secondary: const ModalAction.cancel(label: 'Close'),
                      body: ImagePreview(
                        bytes: bytes,
                        decodeWidth: maxPictureSide,
                        height: previewSize(context).height,
                      ),
                    ),
              radius: Radii.control,
              child: box,
            ),
          ),
        );
      },
    );
  }
}

/// Picks several files at once, makes each ready and uploads it, in the
/// order picked, up to [most] (review 4: a note's pictures).
Future<List<GroupFile>> pickAndUploadMany(
  AttachmentStore store,
  String group, {
  required int most,
}) async {
  if (most <= 0) return const [];
  if (!store.canAdd) reject('Adding a file needs a connection.');
  final picked = await AppLock.trip(() => FilePicker.pickFiles());
  final out = <GroupFile>[];
  for (final one in picked.take(most)) {
    final raw = await readBoundedFinancialFile(one, maxPickedPicture);
    final (bytes, ext) = await prepareFile(raw);
    final file = GroupFile(
      id: newLocalId(),
      ext: ext,
      bytes: bytes.length,
      name: fileName(one.name, ext),
    );
    await store.upload(group, file, bytes);
    out.add(file);
  }
  return out;
}
