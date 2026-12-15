import 'package:flutter/material.dart';

import '../app/shell_navigation.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart' show LocalRuleException;
import 'picture_chooser.dart';
import 'picture_data.dart';
import 'picture_view.dart';
import 'profile_data.dart';
import 'profile_source.dart';

/// Profile: "Who is this profile, and where is it kept?" How the app behaves
/// is on Settings' General tab ([GeneralTab]).
class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.source,
    required this.onTab,
    this.note,
    this.noteLoaded = false,
    this.demoTools,
    this.onSettings,
  });
  final ProfileSource source;
  final ValueChanged<String> onTab;

  /// Opens Settings: a row at the end on a phone (9.5). Windows has it at
  /// the end of the page's heading.
  final VoidCallback? onSettings;

  /// The last backup noted on this device.
  final BackupNote? note;
  final bool noteLoaded;

  /// The demo's scenario controls. They're no part of a real profile.
  final Widget? demoTools;

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final profile = _ThisProfile(source: source);
    // On a phone At a glance's rows are Profile's list, with no title (9.5).
    final glance = _AtAGlance(
      source: source,
      onTab: onTab,
      titled: desktop,
      backup: !noteLoaded
          ? 'Not available yet'
          : note == null
          ? 'No backup on this device yet'
          : 'Last backup ${manilaWhen(note!.at)}',
    );
    final settings = desktop || onSettings == null
        ? null
        : SurfaceCard(
            child: ListGroup(
              leading: true,
              children: [
                ListRow(
                  key: const ValueKey('profile-settings'),
                  leading: Icons.settings_outlined,
                  title: 'Settings',
                  subtitle: 'How the app behaves on this device',
                  onTap: onSettings,
                ),
              ],
            ),
          );
    return DashboardGrid(
      key: const ValueKey('profile-grid'),
      cards: desktop
          ? [
              (profile, 8, 12),
              (glance, 4, 12),
              ?(demoTools == null ? null : (demoTools!, 12, 12)),
            ]
          : null,
      stacked: [profile, glance, ?settings, ?demoTools],
    );
  }
}

/// Settings › General: "How does the app look and behave on this device?"
class GeneralTab extends StatelessWidget {
  const GeneralTab({super.key, required this.source, this.whatToShow});
  final ProfileSource source;

  /// What to show, the last card: which tabs Money and Life show.
  final Widget? whatToShow;

  Future<void> chooseGroup(
    BuildContext context,
    DefaultGroupChoices choices,
  ) async {
    final hub = source.hub!;
    final picked = await showAdaptiveModal<(String?,)>(
      context,
      title: 'Default group',
      purpose: ModalPurpose.choice,
      primary: null,
      body: ListGroup(
        children: [
          for (final (id, name) in choices.options)
            ListRow(
              key: ValueKey('default-group-${id ?? 'none'}'),
              title: name,
              trailing: id == choices.chosen
                  ? Icon(Icons.check, color: CraftTheme.of(context).primary)
                  : null,
              onTap: () =>
                  Navigator.of(context, rootNavigator: true).pop((id,)),
            ),
        ],
      ),
    );
    if (picked != null) hub.setDefault(picked.$1);
  }

  @override
  Widget build(BuildContext context) {
    final hub = source.hub;
    final groups = hub == null
        ? null
        : defaultGroupChoices(hub.source(), hub.defaultGroup);
    final appearance = _Appearance(source: source);
    final privacy = _Privacy(source: source);
    // Notifications is a tab beside this one, so it has no row here.
    final defaults = OverviewCard(
      key: const ValueKey('profile-defaults'),
      title: 'Defaults',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            children: [
              if (groups != null)
                AdaptiveRow(
                  key: const ValueKey('profile-default-group'),
                  title: 'Default group',
                  subtitle: groups.lost
                      ? '${groups.shown}. Your default was archived or you '
                            'left it.'
                      : groups.shown,
                  onTap: () => chooseGroup(context, groups),
                ),
              AdaptiveRow(
                key: const ValueKey('profile-life-settings'),
                title: 'Life preferences',
                subtitle: 'What shows on the Calendar, and its timezone',
                onTap: source.openLifeSettings,
              ),
            ],
          ),
          const ListEnd(),
        ],
      ),
    );
    return DashboardGrid(
      key: const ValueKey('settings-grid'),
      cards: isDesktop(context)
          ? [
              (appearance, 8, 12),
              (SideStack(top: privacy, rest: defaults), 4, 12),
              ?(whatToShow == null ? null : (whatToShow!, 12, 12)),
            ]
          : null,
      stacked: [appearance, privacy, defaults, ?whatToShow],
    );
  }
}

class _ThisProfile extends StatelessWidget {
  const _ThisProfile({required this.source});
  final ProfileSource source;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final save = source.setPicture;
    final share = source.setSharePicture;
    return OverviewCard(
      key: const ValueKey('profile-this'),
      title: 'This profile',
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              void change() => showPictureChooser(
                context,
                name: source.name,
                current: source.picture,
                save: save!,
              );
              // Change picture beside Edit name, and the picture itself with
              // its pencil (my review, 27 November).
              final links = Wrap(
                spacing: Space.md,
                children: [
                  if (save != null)
                    CardLink(
                      'Change picture',
                      key: const ValueKey('profile-change-picture'),
                      onPressed: change,
                    ),
                  CardLink(
                    'Edit name',
                    key: const ValueKey('profile-edit-name'),
                    onPressed: () => showEditName(context, source),
                  ),
                ],
              );
              // Room for the picture, a short name and both links.
              final narrow = narrowAt(context, box.maxWidth, Space.xxxl * 10);
              final size = Space.xxxl + Space.lg;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (save != null)
                        EditablePicture(
                          key: const ValueKey('profile-picture-button'),
                          pictureKey: const ValueKey('profile-picture'),
                          name: source.name,
                          picture: source.picture,
                          size: size,
                          onAccent: true,
                          onTap: change,
                        )
                      else
                        ProfileInitial(
                          key: const ValueKey('profile-picture'),
                          name: source.name,
                          picture: source.picture,
                          size: size,
                          onAccent: true,
                        ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text(source.name, style: text.titleLarge),
                      ),
                      if (!narrow) ...[const SizedBox(width: Space.sm), links],
                    ],
                  ),
                  if (narrow) ...[const SizedBox(height: Space.xs), links],
                ],
              );
            },
          ),
          const SizedBox(height: Space.sm),
          const FactRow('Currency', 'Philippine peso (PHP)'),
          const FactRow('Timezone', 'Asia/Manila'),
          FactRow('Where it’s kept', keptLine(connected: source.connected)),
          const FactRow('Protection', 'Encrypted on this device'),
          if (share != null) _SharePicture(source: source, share: share),
          const SizedBox(height: Space.xs),
          FormMoreDetails(
            label: 'View details',
            children: [FactRow('Profile ID', source.profileId)],
          ),
        ],
      ),
    );
  }
}

/// Show my picture in my groups: off until I turn it on, and only on a
/// profile signed in with Google, which is what can be in a group.
class _SharePicture extends StatelessWidget {
  const _SharePicture({required this.source, required this.share});
  final ProfileSource source;
  final Future<void> Function(bool on) share;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final initial = source.picture is InitialPicture;
    final on = source.sharePicture && !initial;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchRow(
            label: 'Show my picture in my groups',
            switchKey: const ValueKey('profile-share-picture'),
            value: on,
            note: initial ? 'Choose a picture first' : null,
            onChanged: initial ? null : (v) => share(v),
          ),
          Text(
            on
                ? 'Members of your groups see it in People and History. '
                      'Turning this off deletes the copy on the service. '
                      'Removing this profile from a device doesn’t, so turn '
                      'this off first.'
                : 'Members see your initial. Nothing is shared until you '
                      'turn this on.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.secondary),
          ),
        ],
      ),
    );
  }
}

class _AtAGlance extends StatelessWidget {
  const _AtAGlance({
    required this.source,
    required this.onTab,
    required this.backup,
    this.titled = true,
  });
  final ProfileSource source;
  final ValueChanged<String> onTab;
  final String backup;

  /// False on a phone: the rows stand alone, like Settings' (9.5).
  final bool titled;
  @override
  Widget build(BuildContext context) {
    final rows = ListGroup(
      leading: !titled,
      children: [
        AdaptiveRow(
          key: const ValueKey('glance-connection'),
          leading: Icons.cloud_outlined,
          title: 'Connection',
          subtitle: source.syncLine,
          pill: source.needsReview
              ? const StatusPill(
                  'Needs review',
                  icon: Icons.error_outline,
                  tone: PillTone.warning,
                )
              : null,
          onTap: () => onTab('Connection'),
        ),
        AdaptiveRow(
          key: const ValueKey('glance-devices'),
          leading: Icons.devices_outlined,
          title: 'Devices',
          subtitle: source.connected
              ? 'See what’s signed in'
              : 'This device only',
          onTap: () => onTab('Devices'),
        ),
        AdaptiveRow(
          key: const ValueKey('glance-backup'),
          leading: Icons.restore,
          title: 'Backup & Recovery',
          subtitle: backup,
          onTap: () => onTab('Backup & Recovery'),
        ),
      ],
    );
    if (!titled) {
      return SurfaceCard(key: const ValueKey('profile-glance'), child: rows);
    }
    return OverviewCard(
      key: const ValueKey('profile-glance'),
      title: 'At a glance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [rows, const ListEnd()],
      ),
    );
  }
}

/// A label with its control, which moves under it when the card is narrow.
class _Setting extends StatelessWidget {
  const _Setting(this.label, this.control);
  final String label;
  final Widget control;
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: hitTarget(context)),
      child: LayoutBuilder(
        builder: (context, box) => narrowAt(context, box.maxWidth)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: style),
                  const SizedBox(height: Space.xs),
                  control,
                ],
              )
            : Row(
                children: [
                  Expanded(child: Text(label, style: style)),
                  const SizedBox(width: Space.md),
                  control,
                ],
              ),
      ),
    );
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance({required this.source});
  final ProfileSource source;
  @override
  Widget build(BuildContext context) {
    final settings = source.settings;
    final phone = Theme.of(context).platform == TargetPlatform.android;
    return OverviewCard(
      key: const ValueKey('profile-appearance'),
      title: 'Appearance',
      caption: 'Saved with this profile',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Setting(
            'Theme',
            MiniSegmented<ThemeMode>(
              key: const ValueKey('profile-theme'),
              label: 'Theme',
              options: const [
                (ThemeMode.system, 'System'),
                (ThemeMode.light, 'Light'),
                (ThemeMode.dark, 'Dark'),
              ],
              selected: settings.themeMode,
              onSelected: (mode) =>
                  settings.change(() => settings.themeMode = mode),
            ),
          ),
          const SizedBox(height: Space.xs),
          _Setting(
            'Text size',
            MiniSegmented<double>(
              key: const ValueKey('profile-text-size'),
              label: 'Text size',
              options: const [
                (0, 'System'),
                (1, '100%'),
                (1.5, '150%'),
                (2, '200%'),
              ],
              selected: settings.textScale ?? 0,
              onSelected: (size) => settings.change(
                () => settings.textScale = size == 0 ? null : size,
              ),
            ),
          ),
          SwitchRow(
            label: 'Reduce motion',
            switchKey: const ValueKey('profile-reduce-motion'),
            value: settings.reduceMotion,
            onChanged: (v) => settings.change(() => settings.reduceMotion = v),
          ),
          // 0.9 (§10): a cue's sound and, on a phone, its vibration.
          SwitchRow(
            label: 'Sounds',
            switchKey: const ValueKey('profile-sounds'),
            note: phone
                ? 'A short sound when something saves or needs a change. '
                      'Quiet on silent and Do Not Disturb.'
                : 'A short sound when something saves or needs a change. '
                      'Follows the Windows volume.',
            value: settings.sounds,
            onChanged: (v) => settings.change(() => settings.sounds = v),
          ),
          if (phone)
            SwitchRow(
              label: 'Vibration',
              switchKey: const ValueKey('profile-vibration'),
              note: 'A light buzz with those sounds.',
              value: settings.vibration,
              onChanged: (v) => settings.change(() => settings.vibration = v),
            ),
        ],
      ),
    );
  }
}

class _Privacy extends StatelessWidget {
  const _Privacy({required this.source});
  final ProfileSource source;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return OverviewCard(
      key: const ValueKey('profile-privacy'),
      title: 'Hide amounts',
      caption: 'Stays on until you turn it off',
      toggle: AppSwitch(
        key: const ValueKey('profile-hide-amounts'),
        label: 'Hide amounts',
        value: source.hidden,
        onChanged: (_) => source.togglePrivacy(),
      ),
      child: Text(
        'Amounts read “Amount hidden” on every screen, and charts are hidden '
        'too, so you can use Salapiya with people around.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: c.secondary),
      ),
    );
  }
}

/// Edit name. It's a short form with one field, so it stays a modal.
Future<void> showEditName(BuildContext context, ProfileSource source) async {
  final form = GlobalKey<_EditNameState>();
  await showAdaptiveModal<bool>(
    context,
    title: 'Edit name',
    purpose: ModalPurpose.choice,
    body: _EditName(key: form, source: source),
    primary: ModalAction(
      'Save name',
      value: true,
      onPressed: () async => await form.currentState?.save() ?? false,
    ),
  );
}

class _EditName extends StatefulWidget {
  const _EditName({super.key, required this.source});
  final ProfileSource source;
  @override
  State<_EditName> createState() => _EditNameState();
}

class _EditNameState extends State<_EditName> {
  late final name = TextEditingController(text: widget.source.name);
  String? error;
  bool saving = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  /// False keeps the form open, with the reason on the field.
  Future<bool> save() async {
    if (saving) return false;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.source.rename(name.text);
      return true;
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is LocalRuleException
              ? e.message
              : 'That didn’t save. Nothing changed.';
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => CompactForm(
    child: HelpTextField(
      key: const ValueKey('profile-name-field'),
      label: 'Display name',
      controller: name,
      enabled: !saving,
      errorText: error,
      helper: widget.source.connected
          ? 'This changes the name on this device. Your other devices keep '
                'theirs.'
          : null,
    ),
  );
}
