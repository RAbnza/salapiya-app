import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app/app_lock.dart' show AppLock;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/bounded_file_read.dart';
import '../local/finance_domain.dart' show LocalRuleException;
import 'picture_data.dart';
import 'picture_view.dart';

/// Asks for a photo and reads it, or null when nothing was picked.
typedef PhotoPicker = Future<Uint8List?> Function();

/// The system's file picker, PNG, JPEG and WebP only. A file over 10 MB is
/// refused from its reported size, before it's read.
Future<Uint8List?> pickPhotoFile() async {
  final picked = await AppLock.trip(
    () => FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    ),
  );
  if (picked == null) return null;
  final size = await picked.length();
  if (size != null) checkPhotoBytes(size);
  return readBoundedFinancialFile(picked, maxPhotoBytes);
}

/// Profile picture (0.8, 3.10; picked 26 November): one modal, a dialog on
/// Windows and a sheet on Android. A preview, then Initial · Built-in ·
/// Photo; the body under them changes. Photo opens the file picker, then
/// the crop step in the same modal.
Future<void> showPictureChooser(
  BuildContext context, {
  required String name,
  required ProfilePicture current,
  required Future<void> Function(ProfilePicture picture) save,
  PhotoPicker pick = pickPhotoFile,
  String title = 'Profile picture',
  String photoNote =
      'It stays on this device unless you show it in your groups.',
}) async {
  final chooser = GlobalKey<_ChooserState>();
  final ready = ValueNotifier(true);
  try {
    await showAdaptiveModal<bool>(
      context,
      title: title,
      purpose: ModalPurpose.choice,
      body: _Chooser(
        photoNote: photoNote,
        key: chooser,
        name: name,
        current: current,
        save: save,
        pick: pick,
        ready: ready,
      ),
      primary: ModalAction(
        'Save picture',
        value: true,
        ready: ready,
        onPressed: () async => await chooser.currentState?.submit() ?? false,
      ),
    );
  } finally {
    ready.dispose();
  }
}

enum _Mode { initial, builtIn, photo }

class _Chooser extends StatefulWidget {
  const _Chooser({
    super.key,
    required this.name,
    required this.current,
    required this.save,
    required this.pick,
    required this.ready,
    required this.photoNote,
  });
  final String name, photoNote;
  final ProfilePicture current;
  final Future<void> Function(ProfilePicture picture) save;
  final PhotoPicker pick;
  final ValueNotifier<bool> ready;
  @override
  State<_Chooser> createState() => _ChooserState();
}

class _ChooserState extends State<_Chooser> {
  late _Mode mode = switch (widget.current) {
    BuiltInPicture() => _Mode.builtIn,
    PhotoPicture() => _Mode.photo,
    _ => _Mode.initial,
  };
  late String icon = switch (widget.current) {
    BuiltInPicture(:final icon) => icon,
    _ => builtInIcons.keys.first,
  };
  late int colour = switch (widget.current) {
    BuiltInPicture(:final colour) => colour,
    _ => 0,
  };

  /// The saved photo, until another is picked.
  late final Uint8List? saved = switch (widget.current) {
    PhotoPicture(:final png) => png,
    _ => null,
  };
  ui.Image? picked;
  Rect? crop;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    picked?.dispose();
    super.dispose();
  }

  void _ready() => WidgetsBinding.instance.addPostFrameCallback((_) {
    widget.ready.value =
        !busy && (mode != _Mode.photo || picked != null || saved != null);
  });

  void choose(_Mode next) {
    setState(() {
      mode = next;
      error = null;
    });
    _ready();
  }

  Future<void> pickPhoto() async {
    setState(() {
      busy = true;
      error = null;
    });
    _ready();
    try {
      final bytes = await widget.pick();
      if (bytes == null) return;
      checkPhoto(bytes);
      final image = await decodeForCrop(bytes);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        picked?.dispose();
        picked = image;
        crop = null;
      });
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'This picture can’t be read. Choose another.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
      _ready();
    }
  }

  ProfilePicture? get _builtIn => mode == _Mode.builtIn
      ? BuiltInPicture(icon, colour)
      : mode == _Mode.initial
      ? const InitialPicture()
      : null;

  /// False keeps the modal open, with the reason in it.
  Future<bool> submit() async {
    if (busy) return false;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final ProfilePicture next;
      if (_builtIn case final p?) {
        next = p;
      } else if (picked != null && crop != null) {
        next = PhotoPicture(await cropToPng(picked!, crop!, photoSide));
      } else if (saved != null) {
        next = widget.current;
      } else {
        setState(() => error = 'Choose a photo first.');
        return false;
      }
      if (next != widget.current) await widget.save(next);
      return true;
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => error = e.message);
      return false;
    } catch (_) {
      if (mounted) setState(() => error = 'That didn’t save. Nothing changed.');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium?.copyWith(color: c.secondary);
    final cropping = mode == _Mode.photo && picked != null;
    final preview =
        _builtIn ??
        (saved == null ? const InitialPicture() : PhotoPicture(saved!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!cropping) ...[
          Center(
            child: PictureCircle(
              key: const ValueKey('picture-preview'),
              name: widget.name,
              picture: preview,
              size: Space.xxxl + Space.lg,
            ),
          ),
          const SizedBox(height: Space.md),
        ],
        Center(
          child: MiniSegmented<_Mode>(
            key: const ValueKey('picture-mode'),
            label: 'Picture',
            options: const [
              (_Mode.initial, 'Initial'),
              (_Mode.builtIn, 'Built-in'),
              (_Mode.photo, 'Photo'),
            ],
            selected: mode,
            onSelected: choose,
          ),
        ),
        const SizedBox(height: Space.lg),
        switch (mode) {
          _Mode.initial => Text(
            'The first letter of ${widget.name}, as it’s been until now.',
            style: quiet,
          ),
          _Mode.builtIn => _BuiltInPicker(
            icon: icon,
            colour: colour,
            onIcon: (v) => setState(() => icon = v),
            onColour: (v) => setState(() => colour = v),
          ),
          _Mode.photo when cropping => _CropStep(
            image: picked!,
            crop: crop,
            onCrop: (r) => setState(() => crop = r),
            onAnother: busy ? null : pickPhoto,
          ),
          _Mode.photo => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PNG, JPEG or WebP, up to 10 MB and at least 128 × 128. '
                '${widget.photoNote}',
                style: quiet,
              ),
              const SizedBox(height: Space.md),
              AppButton.secondary(
                saved == null ? 'Choose a photo' : 'Choose another photo',
                key: const ValueKey('picture-choose-photo'),
                icon: Icons.photo_library_outlined,
                // On a phone it lines up with Save and Cancel (review 1).
                expand: !isDesktop(context),
                busy: busy,
                onPressed: busy ? null : pickPhoto,
              ),
            ],
          ),
        },
        if (error != null) ...[
          const SizedBox(height: Space.md),
          InlineNotice(
            error!,
            key: const ValueKey('picture-error'),
            tone: NoticeTone.warning,
            live: true,
          ),
        ],
      ],
    );
  }
}

/// Twelve pictures, then six colours (picked 26 November): 6 × 2 on
/// Windows, 4 × 3 on Android, each drawn in the chosen colour.
class _BuiltInPicker extends StatelessWidget {
  const _BuiltInPicker({
    required this.icon,
    required this.colour,
    required this.onIcon,
    required this.onColour,
  });
  final String icon;
  final int colour;
  final ValueChanged<String> onIcon;
  final ValueChanged<int> onColour;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final perRow = isDesktop(context) ? 6 : 4;
    final ids = builtInIcons.keys.toList();
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: text.labelMedium?.copyWith(color: c.secondary),
        ),
      ),
    );
    Widget cell(String id) {
      final selected = id == icon;
      return Semantics(
        container: true,
        button: true,
        selected: selected,
        label: builtInNames[id],
        onTap: () => onIcon(id),
        excludeSemantics: true,
        child: Pressable(
          key: ValueKey('picture-icon-$id'),
          onTap: () => onIcon(id),
          radius: Radii.pill,
          border: Border.all(
            color: selected ? c.primary : Colors.transparent,
            width: Space.xxs,
          ),
          padding: const EdgeInsets.all(Space.xxs),
          child: PictureCircle(
            name: '',
            picture: BuiltInPicture(id, colour),
            size: Space.target - Space.sm,
          ),
        ),
      );
    }

    Widget swatch(int i) {
      final selected = i == colour;
      return Semantics(
        container: true,
        button: true,
        selected: selected,
        label: pictureColourNames[i],
        onTap: () => onColour(i),
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: hitTarget(context),
          child: Pressable(
            key: ValueKey('picture-colour-$i'),
            onTap: () => onColour(i),
            radius: Radii.pill,
            child: Center(
              child: Container(
                width: Space.xxl - Space.xs,
                height: Space.xxl - Space.xs,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.chartSeries[i],
                  border: selected
                      ? Border.all(color: c.text, width: Space.xxs)
                      : c.highContrast
                      ? Border.all(color: c.text)
                      : null,
                ),
                child: selected
                    ? Icon(Icons.check, size: Space.lg, color: c.surface)
                    : null,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading('Picture'),
        for (var row = 0; row * perRow < ids.length; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final id in ids.skip(row * perRow).take(perRow)) cell(id),
              ],
            ),
          ),
        const SizedBox(height: Space.md),
        heading('Colour'),
        Wrap(
          spacing: Space.xs,
          children: [
            for (var i = 0; i < pictureColourNames.length; i++) swatch(i),
          ],
        ),
      ],
    );
  }
}

/// The crop step (picked 26 November): the crop area with − slider +, one
/// line on how, and the result at 64 and 28 beside it on Windows, at 64
/// under it on Android.
class _CropStep extends StatelessWidget {
  const _CropStep({
    required this.image,
    required this.crop,
    required this.onCrop,
    required this.onAnother,
  });
  final ui.Image image;
  final Rect? crop;
  final ValueChanged<Rect> onCrop;
  final VoidCallback? onAnother;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final desktop = isDesktop(context);
    final quiet = text.bodySmall?.copyWith(color: c.secondary);
    final cropper = ImageCropper(
      key: const ValueKey('picture-cropper'),
      image: image,
      onChanged: onCrop,
    );
    Widget result(double size, String label) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CropPreview(image: image, crop: crop, size: size),
        const SizedBox(height: Space.xs),
        Text(label, style: quiet),
      ],
    );
    final how = Text(
      desktop
          ? 'Drag to move. Scroll, pinch or use the slider to zoom. The arrow '
                'keys work too.'
          : 'Drag to move. Pinch or use the slider to zoom.',
      style: quiet,
    );
    final another = CardLink(
      'Choose another photo',
      key: const ValueKey('picture-another'),
      chevron: false,
      onPressed: onAnother ?? () {},
    );
    if (desktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(child: cropper),
              const SizedBox(width: Space.xl),
              Column(
                children: [
                  result(Space.xxxl + Space.lg, 'Profile'),
                  const SizedBox(height: Space.lg),
                  result(Space.navAvatar, 'Sidebar'),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          how,
          another,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: cropper),
        const SizedBox(height: Space.xs),
        how,
        const SizedBox(height: Space.md),
        Center(
          child: _CropPreview(
            image: image,
            crop: crop,
            size: Space.xxxl + Space.lg,
          ),
        ),
        Center(child: another),
      ],
    );
  }
}

/// What the crop will look like, in its circle.
class _CropPreview extends StatelessWidget {
  const _CropPreview({
    required this.image,
    required this.crop,
    required this.size,
  });
  final ui.Image image;
  final Rect? crop;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final shown =
        crop ??
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: c.highContrast
              ? Border.all(color: c.text, width: Space.xxs)
              : null,
        ),
        child: ClipOval(
          child: CustomPaint(painter: _PreviewPainter(image, shown)),
        ),
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.image, this.crop);
  final ui.Image image;
  final Rect crop;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    crop,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );
  @override
  bool shouldRepaint(_PreviewPainter old) =>
      !identical(old.image, image) || old.crop != crop;
}
