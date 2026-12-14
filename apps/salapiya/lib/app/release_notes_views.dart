import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'app_lock.dart';
import 'demo_routes.dart';
import 'release_identity.dart';
import 'release_notes.dart';
import 'updates.dart' show UpdateStore;

// What's new after an update (0.9, §15): once per profile on a device, the
// first open after an update shows the new versions' highlights (a sheet on
// a phone, a dialog on Windows), and All notes and Help › About open every
// version's notes in full. The words follow §7: this is about the app.

/// A version's notes as text: paragraphs, bullets and area headings.
class ReleaseNotesView extends StatelessWidget {
  const ReleaseNotesView(this.blocks, {super.key});
  final List<NoteBlock> blocks;

  static double _gap(NoteBlock before, NoteBlock block) =>
      switch ((before.kind, block.kind)) {
        (_, NoteKind.heading) => Space.lg,
        (NoteKind.heading, _) => Space.xs,
        (NoteKind.bullet, NoteKind.bullet) => Space.xs,
        _ => Space.sm,
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, block) in blocks.indexed) ...[
          if (i > 0) SizedBox(height: _gap(blocks[i - 1], block)),
          switch (block.kind) {
            NoteKind.paragraph => Text(block.text, style: text.bodyMedium),
            NoteKind.heading => Semantics(
              header: true,
              child: Text(block.text, style: text.titleSmall),
            ),
            NoteKind.bullet => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text('•', style: text.bodyMedium)),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(block.text, style: text.bodyMedium)),
              ],
            ),
          },
        ],
      ],
    );
  }
}

/// What the launch sheet or dialog says: each version's highlights, newest
/// first, under its number when there's more than one, then where to read
/// them again.
class WhatsNewBody extends StatelessWidget {
  const WhatsNewBody({super.key, required this.notes});
  final List<ReleaseNotes> notes;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final several = notes.length > 1;
    return Column(
      key: const ValueKey('whats-new-body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, version) in notes.indexed) ...[
          if (i > 0) const SizedBox(height: Space.lg),
          if (several) ...[
            Semantics(
              header: true,
              child: Text(version.version, style: text.titleSmall),
            ),
            const SizedBox(height: Space.xs),
          ],
          ReleaseNotesView(version.highlights),
        ],
        const SizedBox(height: Space.lg),
        Text(
          'Help › About keeps every version’s notes.',
          style: text.bodySmall?.copyWith(color: c.secondary),
        ),
      ],
    );
  }
}

/// The versions due at launch, newest first, each with its notes. Nothing
/// is saved here: [showWhatsNewUnlocked] saves the running version when it
/// opens the sheet, because the shell can be built twice at launch (under
/// the lock's fade-out, then on its own) and the first one may go before it
/// shows anything. With [skip] true after the reads (a shortcut, an invite
/// link or a reminder opened something), nothing shows and they wait for the
/// next open. With nothing to show, the running version is saved at once.
Future<({List<ReleaseNotes> notes, String? since})> whatsNewDue(
  UpdateStore store, {
  bool Function()? skip,
  AssetBundle? bundle,
  String current = salapiyaReleaseVersion,
}) async {
  const none = (notes: <ReleaseNotes>[], since: null);
  final seen = seenVersionOf(await store.readUpdateNote(updateSeenKey));
  final now = releaseNameOf(current);
  if (parseRelease(now) == null) return none;
  if (seen != null && compareReleases(seen, now) >= 0) return none;
  final from = bundle ?? rootBundle;
  final versions = versionsToShow(
    seen: seen,
    current: current,
    available: await releaseNoteVersions(from),
  );
  final notes = [for (final v in versions) ?await loadReleaseNotes(from, v)];
  if (skip?.call() ?? false) return none;
  if (notes.isEmpty) {
    await store.writeUpdateNote(updateSeenKey, seenNote(current));
  }
  return (notes: notes, since: seen);
}

/// The launch sheet (phone) or dialog (Windows). True when All notes was
/// chosen.
Future<bool> showWhatsNew(
  BuildContext context,
  List<ReleaseNotes> notes, {
  String? since,
}) async {
  if (notes.isEmpty) return false;
  final choice = await showAdaptiveModal<String>(
    context,
    title: notes.length == 1 || since == null
        ? 'What’s new in ${notes.first.version}'
        : 'What’s new since $since',
    body: WhatsNewBody(notes: notes),
    primary: const ModalAction('Done'),
    secondary: const ModalAction('All notes', value: 'all'),
    purpose: ModalPurpose.choice,
  );
  return choice == 'all';
}

/// One sheet at a time, whichever shell asks.
bool _whatsNewOpen = false;

/// Shows [notes] once App lock isn't locked or still fading out: now, or
/// right after unlocking, never over the lock screen. Opening it saves the
/// running version in [store], so it shows once even if the app closes
/// before Done. [host] gives the shell's current context, or null once it
/// has gone; All notes opens from it again, after the sheet closes.
void showWhatsNewUnlocked(
  BuildContext? Function() host,
  List<ReleaseNotes> notes, {
  required UpdateStore store,
  String? since,
  AppLock? lock,
  String current = salapiyaReleaseVersion,
}) {
  final appLock = lock ?? AppLock.instance;
  void show() {
    final context = host();
    if (context == null || !context.mounted || notes.isEmpty) return;
    if (_whatsNewOpen) return;
    _whatsNewOpen = true;
    unawaited(store.writeUpdateNote(updateSeenKey, seenNote(current)));
    // If this shell has gone by then, All notes opens on the app's own
    // navigator, which outlives it.
    final root = Navigator.of(context, rootNavigator: true);
    unawaited(
      showWhatsNew(context, notes, since: since).then((all) {
        _whatsNewOpen = false;
        final now = host() ?? (root.mounted ? root.context : null);
        if (all && now != null && now.mounted) openReleaseNotes(now);
      }, onError: (Object _) => _whatsNewOpen = false),
    );
  }

  // Held while locked, and while the lock is still fading out.
  appLock.whenUnlocked(show);
}

/// Every version's notes in full, newest first, the running one marked.
class ReleaseNotesPage extends StatefulWidget {
  const ReleaseNotesPage({super.key, this.bundle});

  /// Tests pass their own.
  final AssetBundle? bundle;
  @override
  State<ReleaseNotesPage> createState() => _ReleaseNotesPageState();
}

class _ReleaseNotesPageState extends State<ReleaseNotesPage> {
  late final Future<List<ReleaseNotes>> notes = _load();

  Future<List<ReleaseNotes>> _load() async {
    final from = widget.bundle ?? rootBundle;
    return [
      for (final v in await releaseNoteVersions(from))
        ?await loadReleaseNotes(from, v),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final running = releaseNameOf(salapiyaReleaseVersion);
    return SectionPage(
      title: 'What’s new',
      caption: 'Every version’s notes, newest first.',
      child: FutureBuilder<List<ReleaseNotes>>(
        future: notes,
        builder: (context, shot) {
          final all = shot.data ?? const <ReleaseNotes>[];
          return SelectionArea(
            child: Column(
              key: const ValueKey('release-notes'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, version) in all.indexed) ...[
                  if (i > 0) SizedBox(height: Space.cardGapOf(context)),
                  OverviewCard(
                    key: ValueKey('release-notes-${version.version}'),
                    title: version.version == running
                        ? '${version.version} · This version'
                        : version.version,
                    accent: version.version == running,
                    child: ReleaseNotesView(version.blocks),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

void openReleaseNotes(BuildContext context) => openDemoPage<void>(
  context,
  const ReleaseNotesPage(),
  'help/notes',
  title: 'What’s new',
);
