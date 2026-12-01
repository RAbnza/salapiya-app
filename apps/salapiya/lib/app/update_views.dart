import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../profile/profile_data.dart' show manilaWhen;
import 'demo_routes.dart';
import 'update_controller.dart';
import 'update_install.dart';
import 'updates.dart';

// What the updater shows (0.8, 3.19): About's status, What's new, the
// Updates card in Settings › Notifications, the Windows Overview's notice,
// the before-install sheet and Android's permission sheet. The words follow
// §7: this is about the app, never about money.

/// "17 MB", "88 MB", "1.2 MB".
String updateSize(int bytes) {
  final mb = bytes / 1000000;
  return '${mb < 10 ? mb.toStringAsFixed(1) : mb.round()} MB';
}

/// "Checked today, 9:14 AM", in the app's Manila time.
String checkedLine(DateTime at) {
  final when = manilaWhen(at.toUtc().toIso8601String());
  return 'Checked ${when[0].toLowerCase()}${when.substring(1)}';
}

bool get _android => currentUpdatePlatform == UpdatePlatform.android;

/// Install on a phone, Install and restart on Windows, where the app closes.
String get installLabel => _android ? 'Install' : 'Install and restart';

/// The download's progress, with Cancel.
class _Progress extends StatelessWidget {
  const _Progress(this.updates);
  final UpdateController updates;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final size = updates.offer?.asset.size ?? 1;
    final installing = updates.phase == UpdatePhase.installing;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            installing
                ? _android
                      ? 'Opening Android’s installer…'
                      : 'Starting setup. Salapiya closes and opens again.'
                : 'Downloading ${updateSize(updates.received)} of ${updateSize(size)}',
            style: text.titleSmall,
          ),
          const SizedBox(height: Space.sm),
          LinearProgressIndicator(
            value: installing ? null : (updates.received / size).clamp(0, 1),
            color: c.primary,
            backgroundColor: c.subtle,
          ),
          if (!installing) ...[
            const SizedBox(height: Space.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.tertiary(
                'Cancel',
                key: const ValueKey('update-cancel'),
                onPressed: updates.cancelDownload,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// About Salapiya's status block, under the version: a newer version with
/// Install and What's new, or the latest version with when it was checked
/// and Check for updates.
class UpdateAboutStatus extends StatelessWidget {
  const UpdateAboutStatus({super.key, required this.updates});
  final UpdateController updates;

  String? _answer(BuildContext context) => switch (updates.answer) {
    UpdateUnreachable() || UpdateSkipped(why: UpdateSkip.offline) =>
      'Couldn’t reach GitHub. Check your connection and try again.',
    UpdateWaiting(:final until) =>
      'GitHub asked to wait. Try again after ${manilaWhen(until.toUtc().toIso8601String()).split(', ').last}.',
    UpdateFailed() => 'GitHub’s answer couldn’t be read. Try again later.',
    _ => null,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final offer = updates.offer;
    final busy = updates.phase != UpdatePhase.idle;
    final answer = _answer(context);
    return Column(
      key: const ValueKey('update-about'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (updateTestFeed.isNotEmpty) ...[
          Text(
            'Test updates from $updateTestFeed',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          const SizedBox(height: Space.sm),
        ],
        if (busy)
          _Progress(updates)
        else if (offer != null)
          InlineNotice(
            '${updateSize(offer.asset.size)}. Salapiya checks the file before it installs.',
            key: const ValueKey('update-available'),
            title: 'Salapiya ${offer.version} is available',
            live: true,
            action: Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                AppButton(
                  installLabel,
                  key: const ValueKey('update-install'),
                  onPressed: () => startUpdate(context, updates),
                ),
                AppButton.secondary(
                  'What’s new',
                  key: const ValueKey('update-whats-new'),
                  onPressed: () => openWhatsNew(context, offer),
                ),
              ],
            ),
          )
        else
          Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  updates.lastChecked == null
                      ? 'Not checked yet'
                      : 'You have the latest version',
                  key: const ValueKey('update-status'),
                  style: text.titleSmall,
                ),
                if (updates.lastChecked case final at?)
                  Text(
                    checkedLine(at),
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
              ],
            ),
          ),
        if (answer != null && offer == null && !busy) ...[
          const SizedBox(height: Space.sm),
          InlineNotice(answer, tone: NoticeTone.warning, live: true),
        ],
        if (updates.problem case final problem? when !busy) ...[
          const SizedBox(height: Space.sm),
          InlineNotice(
            problem,
            key: const ValueKey('update-problem'),
            tone: NoticeTone.warning,
            live: true,
          ),
        ],
        if (offer == null && !busy) ...[
          const SizedBox(height: Space.md),
          // The card's full width (my review, 26 November).
          AppButton.secondary(
            'Check for updates',
            key: const ValueKey('update-check'),
            busy: updates.checking,
            expand: true,
            onPressed: updates.checking ? null : updates.checkNow,
          ),
        ],
      ],
    );
  }
}

/// Settings › Notifications' last card: the automatic check.
class UpdatesCard extends StatelessWidget {
  const UpdatesCard({super.key, required this.updates});
  final UpdateController updates;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final at = updates.lastChecked;
    return OverviewCard(
      key: const ValueKey('updates-card'),
      title: 'Updates',
      toggle: AppSwitch(
        key: const ValueKey('updates-automatic'),
        label: 'Check for updates automatically',
        value: updates.automatic,
        onChanged: updates.setAutomatic,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Check for updates automatically', style: text.titleSmall),
          const SizedBox(height: Space.xxs),
          Text(
            [
              updates.automatic
                  ? 'Once a day when online. Sends no account or device details.'
                  : 'Off: nothing is sent. Help › About can still check when you ask.',
              if (at != null) '${checkedLine(at)}.',
            ].join(' '),
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
        ],
      ),
    );
  }
}

/// The Windows Overview's notice under the tabs: Install and restart, What's
/// new, Not now (this version, this device).
class UpdateNotice extends StatelessWidget {
  const UpdateNotice({super.key, required this.updates});
  final UpdateController updates;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final offer = updates.offer;
    if (offer == null) return const SizedBox.shrink();
    if (updates.phase != UpdatePhase.idle) {
      return SurfaceCard(child: _Progress(updates));
    }
    return InlineNotice(
      updates.problem ?? 'Installing takes about a minute. Salapiya closes and opens again on this profile.',
      key: const ValueKey('update-notice'),
      title: 'Salapiya ${offer.version} is available',
      tone: updates.problem == null
          ? NoticeTone.information
          : NoticeTone.warning,
      action: Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          AppButton(
            installLabel,
            key: const ValueKey('update-notice-install'),
            onPressed: () => startUpdate(context, updates),
          ),
          AppButton.secondary(
            'What’s new',
            onPressed: () => openWhatsNew(context, offer),
          ),
          AppButton.tertiary(
            'Not now',
            key: const ValueKey('update-not-now'),
            onPressed: updates.notNow,
          ),
        ],
      ),
    );
  }
}

/// What's new in a version: the release notes as plain text. Nothing is
/// rendered as web content or links.
class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key, required this.offer});
  final UpdateOffer offer;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final notes = offer.manifest.notes;
    return SectionPage(
      title: 'What’s new in ${offer.version}',
      caption: updateSize(offer.asset.size),
      child: SurfaceCard(
        child: notes.isEmpty
            ? const EmptyState(
                icon: Icons.notes_outlined,
                title: 'No notes for this version',
                message: 'The release didn’t say what changed.',
              )
            : SelectableText(
                notes,
                key: const ValueKey('whats-new-notes'),
                style: text.bodyMedium,
              ),
      ),
    );
  }
}

void openWhatsNew(BuildContext context, UpdateOffer offer) =>
    openDemoPage<void>(
      context,
      WhatsNewPage(offer: offer),
      'help/whats-new',
      title: 'What’s new',
    );

/// "today", "yesterday" or "on 23 Nov 2026", for the backup line.
String _backupDay(String at) => switch (manilaWhen(at).split(', ').first) {
  'Today' => 'today',
  'Yesterday' => 'yesterday',
  final day => 'on $day',
};

/// The before-install sheet's body: the backup line, the waiting changes and
/// what happens next.
class BeforeInstallBody extends StatelessWidget {
  const BeforeInstallBody({
    super.key,
    required this.backup,
    required this.waiting,
  });
  final ({String at, bool changed})? backup;
  final int waiting;
  @override
  Widget build(BuildContext context) {
    final b = backup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          b == null
              ? 'Save a backup first? There’s no backup from this device yet.'
              : 'Save a backup first? Your last one was ${_backupDay(b.at)}'
                    '${b.changed ? ', and your records changed since.' : ', and nothing changed since.'}',
          key: const ValueKey('before-install-backup'),
        ),
        if (waiting > 0) ...[
          const SizedBox(height: Space.md),
          InlineNotice(
            '${waiting == 1 ? '1 change is' : '$waiting changes are'} waiting to sync. '
            '${waiting == 1 ? 'It’s' : 'They’re'} saved on this device and upload after the update.',
            key: const ValueKey('before-install-waiting'),
          ),
        ],
        const SizedBox(height: Space.md),
        Text(
          _android
              ? 'Android asks you to confirm, and keeps your records.'
              : 'Salapiya closes, installs and opens again on this profile.',
        ),
      ],
    );
  }
}

/// Android's "Install unknown apps" explanation.
class InstallPermissionBody extends StatelessWidget {
  const InstallPermissionBody({super.key});
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    Widget step(int n, String words) => Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$n.', style: text.bodyMedium),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(words, style: text.bodyMedium)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        step(1, 'Tap Open settings.'),
        step(2, 'Turn on Allow from this source.'),
        step(3, 'Come back. The update carries on.'),
        const SizedBox(height: Space.xs),
        Text(
          'Android still asks you to confirm and checks the update comes from '
          'Salapiya. You can turn this off afterwards.',
          style: text.bodySmall?.copyWith(color: c.secondary),
        ),
      ],
    );
  }
}

/// Waits until the app is back in front, after Android's settings.
Future<void> _nextResume() {
  final done = Completer<void>();
  late final AppLifecycleListener listener;
  listener = AppLifecycleListener(
    onResume: () {
      listener.dispose();
      if (!done.isCompleted) done.complete();
    },
  );
  return done.future;
}

Future<void> _delete(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {}
}

/// Install: the before-install sheet, the download and its check, then
/// Android's installer (after its permission, if needed) or Windows setup.
/// Nothing is installed from a file that didn't match.
Future<void> startUpdate(BuildContext context, UpdateController updates) async {
  final offer = updates.offer;
  if (offer == null || updates.phase != UpdatePhase.idle) return;
  ({String at, bool changed})? backup;
  try {
    backup = await updates.lastBackup?.call();
  } catch (_) {}
  final waiting = updates.waiting?.call() ?? 0;
  if (!context.mounted) return;
  final choice = await showAdaptiveModal<String>(
    context,
    title: 'Install Salapiya ${offer.version}?',
    body: BeforeInstallBody(backup: backup, waiting: waiting),
    primary: ModalAction(installLabel, value: 'install'),
    extra: const ModalAction('Save a backup first', value: 'backup'),
    purpose: ModalPurpose.choice,
  );
  if (choice == 'backup') {
    updates.openBackup?.call();
    return;
  }
  if (choice != 'install') return;
  final file = await updates.download();
  if (file == null) return;
  updates.installing();
  if (_android) {
    // The page Install was pressed on may have closed during the download.
    await _installOnAndroid(
      () => updates.host?.call() ?? (context.mounted ? context : null),
      updates,
      file,
    );
  } else {
    await _installOnWindows(updates, file);
  }
}

Future<void> _installOnAndroid(
  BuildContext? Function() host,
  UpdateController updates,
  File file,
) async {
  const android = AndroidUpdates();
  var allowed = false;
  try {
    allowed = await android.canInstall();
  } catch (_) {}
  if (!allowed) {
    final context = host();
    if (context == null || !context.mounted) {
      await _delete(file);
      return updates.finished();
    }
    final go = await showAppSheet<bool>(
      context,
      title: 'Let Salapiya install its update',
      body: const InstallPermissionBody(),
      primary: const ModalAction('Open settings', value: true),
    );
    if (go != true) {
      await _delete(file);
      return updates.finished();
    }
    final back = _nextResume();
    try {
      await android.openInstallSettings();
      await back;
      allowed = await android.canInstall();
    } catch (_) {
      allowed = false;
    }
    if (!allowed) {
      await _delete(file);
      return updates.finished(
        'Installing wasn’t allowed, so nothing was installed. You can try again any time.',
      );
    }
  }
  var opened = false;
  try {
    opened = await android.install(file);
  } catch (_) {}
  // The file stays for the installer to read; the next start clears it.
  updates.finished(
    opened ? null : 'Android’s installer didn’t open, so nothing was installed. Try again.',
  );
}

Future<void> _installOnWindows(UpdateController updates, File file) async {
  try {
    // Finish what's being written, then start setup before anything closes,
    // so a setup that can't start leaves the app as it was.
    await updates.flush?.call();
    await startWindowsSetup(file);
  } catch (_) {
    await _delete(file);
    return updates.finished(
      'Setup couldn’t start, so nothing was installed. Try again.',
    );
  }
  try {
    await updates.closeData?.call();
  } catch (_) {
    // Setup's CloseApplications is the backstop.
  }
  exit(0);
}
