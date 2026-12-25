import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'shell_navigation.dart';

// The tools both platforms share, from one source (§2 Android parity): the
// bell, the sync status and Hide amounts. The Windows title bar shows them as
// compact pointer controls; Android's app bar and status row at touch size.

/// Something due soon, for the bell's Coming up: an overdue or upcoming due,
/// task or event, from `LifeSource.comingUp`.
@immutable
class ComingNotice {
  const ComingNotice(
    this.title, {
    required this.icon,
    required this.detail,
    this.late = false,
    this.amount,
    this.onTap,
  });
  final String title, detail;
  final IconData icon;
  final bool late;

  /// A due's amount, already masked when amounts are hidden.
  final String? amount;
  final VoidCallback? onTap;
}

/// The bell and its notification panel: Needs you (payments to confirm,
/// waiting to sync, sync needs review, signed out) and Coming up (overdue and
/// the next three days, at most six), each row going where it's handled. A
/// panel under the bell on Windows, a bottom sheet on Android.
class NotificationsButton extends StatelessWidget {
  const NotificationsButton({
    super.key,
    required this.notices,
    this.coming,
    this.onSeeAll,
    this.onSettings,
  });
  final List<SidebarNotice> notices;

  /// Read when the panel opens, so the shell doesn't work it out every frame.
  final List<ComingNotice> Function()? coming;

  /// Coming up's See all, and the panel's way to Settings › Notifications.
  final VoidCallback? onSeeAll, onSettings;

  /// Coming up's limit.
  static const comingShown = 6;

  Widget bell(BuildContext context, VoidCallback onPressed) {
    final c = CraftTheme.of(context);
    final count = notices.length;
    return IconButton(
      key: ValueKey(
        isDesktop(context) ? 'titlebar-notifications' : 'shell-notifications',
      ),
      tooltip: count == 0
          ? 'Notifications'
          : 'Notifications, $count need attention',
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: count > 0,
        // At large text the count stays inside the badge; the tooltip and
        // screen readers say it.
        label: MediaQuery.withNoTextScaling(child: Text('$count')),
        backgroundColor: c.primary,
        textColor: c.onPrimary,
        child: Icon(
          count == 0
              ? Icons.notifications_none_outlined
              : Icons.notifications_outlined,
        ),
      ),
    );
  }

  Future<void> sheet(BuildContext context) async {
    VoidCallback? chosen;
    await showAppSheet<void>(
      context,
      title: 'Notifications',
      body: Builder(
        builder: (sheet) => NotificationPanel(
          notices: notices,
          coming: coming?.call() ?? const [],
          onSeeAll: onSeeAll,
          onSettings: onSettings,
          close: (then) {
            chosen = then;
            Navigator.pop(sheet);
          },
        ),
      ),
      primary: null,
      secondary: const ModalAction.cancel(label: 'Close'),
    );
    chosen?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) return bell(context, () => sheet(context));
    return AppMenuAnchor(
      alignmentOffset: const Offset(0, Space.xs),
      menuChildren: [
        // Built when it opens, so Coming up is current.
        Builder(
          builder: (context) => SizedBox(
            width: Space.popoverMaxWidth,
            child: NotificationPanel(
              header: true,
              notices: notices,
              coming: coming?.call() ?? const [],
              onSeeAll: onSeeAll,
              onSettings: onSettings,
              close: (then) {
                MenuController.maybeOf(context)?.close();
                then?.call();
              },
            ),
          ),
        ),
      ],
      builder: (context, controller, _) => bell(
        context,
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// The bell's panel, the same on both platforms. Windows adds a header with
/// a settings button ([header]); Android's sheet has the title, so its way to
/// Settings is the last row.
class NotificationPanel extends StatelessWidget {
  const NotificationPanel({
    super.key,
    required this.notices,
    required this.coming,
    required this.close,
    this.onSeeAll,
    this.onSettings,
    this.header = false,
  });
  final List<SidebarNotice> notices;
  final List<ComingNotice> coming;

  /// Closes the panel, then does what was chosen.
  final void Function(VoidCallback? then) close;
  final VoidCallback? onSeeAll, onSettings;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final pad = header ? Space.md : 0.0;
    Widget eyebrow(String label) => Padding(
      padding: EdgeInsets.fromLTRB(pad, Space.md, pad, Space.xs),
      // Written in sentence case and shown in capitals, so screen readers
      // read the words.
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          semanticsLabel: label,
          style: text.labelSmall?.copyWith(color: c.secondary),
        ),
      ),
    );
    final shown = coming.take(NotificationsButton.comingShown).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: header ? Space.sm : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (header)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                Space.xs,
                Space.xs,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Notifications', style: text.titleSmall),
                    ),
                  ),
                  if (onSettings != null)
                    AppIconButton(
                      key: const ValueKey('notices-settings'),
                      icon: Icons.settings_outlined,
                      tooltip: 'Notification settings',
                      onPressed: () => close(onSettings),
                    ),
                ],
              ),
            ),
          if (notices.isEmpty && shown.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: pad,
                vertical: Space.lg,
              ),
              child: Column(
                children: [
                  _NoticeBadge(
                    icon: Icons.check,
                    tone: PillTone.success,
                    large: true,
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    'You’re all caught up',
                    key: const ValueKey('notices-empty'),
                    style: text.titleSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    'Payments to confirm, sync problems and what’s due soon '
                    'show here.',
                    style: text.bodySmall?.copyWith(color: c.secondary),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          if (notices.isNotEmpty) ...[
            eyebrow('Needs you'),
            for (final n in notices)
              _NoticeRow(
                key: ValueKey('notice-${n.label}'),
                icon: n.icon,
                tone: n.tone,
                title: n.label,
                detail: n.detail,
                inset: pad,
                onTap: () => close(n.onTap),
              ),
          ],
          if (shown.isNotEmpty) ...[
            eyebrow('Coming up'),
            for (final (i, n) in shown.indexed)
              _NoticeRow(
                key: ValueKey('coming-$i'),
                icon: n.icon,
                tone: n.late ? PillTone.overdue : PillTone.information,
                title: n.title,
                detail: n.detail,
                amount: n.amount,
                inset: pad,
                onTap: () => close(n.onTap),
              ),
            if (onSeeAll != null)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: CardLink(
                    coming.length > shown.length
                        ? 'See all ${coming.length}'
                        : 'See all',
                    key: const ValueKey('notices-see-all'),
                    onPressed: () => close(onSeeAll),
                  ),
                ),
              ),
          ],
          if (!header && onSettings != null) ...[
            const SectionRule(),
            _NoticeRow(
              key: const ValueKey('notices-settings'),
              icon: Icons.settings_outlined,
              tone: PillTone.neutral,
              title: 'Notification settings',
              detail: null,
              inset: 0,
              onTap: () => close(onSettings),
            ),
          ],
        ],
      ),
    );
  }
}

/// A round, tinted icon, so each row reads at a glance.
class _NoticeBadge extends StatelessWidget {
  const _NoticeBadge({
    required this.icon,
    required this.tone,
    this.large = false,
  });
  final IconData icon;
  final PillTone tone;
  final bool large;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final (ink, fill) = StatusPill.colors(c, tone);
    final size = large ? Space.xxxl : Space.xxl;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: c.highContrast ? Border.all(color: ink) : null,
      ),
      child: Icon(icon, size: large ? Space.xl : Space.lg, color: ink),
    );
  }
}

/// One row of the panel: the badge, a line, and where or when.
class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.detail,
    required this.inset,
    required this.onTap,
    this.amount,
  });
  final IconData icon;
  final PillTone tone;
  final String title;
  final String? detail, amount;
  final double inset;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      container: true,
      label: [title, ?amount, ?detail].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        radius: Radii.controlOf(context),
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: Space.sm),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: hitTarget(context) - Space.lg),
          child: Row(
            children: [
              _NoticeBadge(icon: icon, tone: tone),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: text.titleSmall),
                    if (detail != null)
                      Text(
                        detail!,
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      ),
                  ],
                ),
              ),
              if (amount != null) ...[
                const SizedBox(width: Space.sm),
                MoneyAmount(amount),
              ],
              const SizedBox(width: Space.sm),
              Icon(Icons.chevron_right, size: Space.lg, color: c.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sync status, as a pill that opens the sync details. In the Windows
/// title bar it's icon-only below 600 wide ([compact]), and at large text once
/// its words don't fit the bar on one line, with the label in its tooltip. On
/// Android it sits at the start of the status row, with a 48 hit area, and
/// wraps at large text.
class SyncStatusButton extends StatelessWidget {
  const SyncStatusButton({
    super.key,
    required this.status,
    required this.onTap,
    this.compact = false,
  });
  final ShellStatus status;
  final bool compact;
  final VoidCallback onTap;

  /// Whether [pill] fits the title bar: one line of it no taller than the
  /// button, its words within the pill's widest.
  static bool _fits(BuildContext context, StatusPill pill) {
    final style = Theme.of(context).textTheme.labelMedium!;
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        (style.height ?? 1);
    return line + Space.pillPadding.vertical <= Space.pointerTarget &&
        pill.widthIn(context) <= Space.popoverMaxWidth;
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final pill = StatusPill(status.label, icon: status.icon, tone: status.tone);
    Widget named(Widget child) => Semantics(
      container: true,
      button: true,
      label: 'Sync status, ${status.label}',
      onTap: onTap,
      excludeSemantics: true,
      child: child,
    );
    if (!isDesktop(context)) {
      return named(
        TouchArea(
          onTap: onTap,
          alignment: AlignmentDirectional.centerStart,
          child: Pressable(
            key: const ValueKey('shell-sync'),
            onTap: onTap,
            radius: Radii.pill,
            child: pill,
          ),
        ),
      );
    }
    final compact = this.compact || !_fits(context, pill);
    return Tooltip(
      message: 'Sync status: ${status.label}',
      excludeFromSemantics: true,
      child: named(
        SizedBox(
          height: Space.pointerTarget,
          width: compact ? Space.pointerTarget : null,
          child: Pressable(
            key: const ValueKey('titlebar-sync'),
            onTap: onTap,
            radius: Radii.pill,
            padding: compact
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: Space.xs),
            child: Center(
              widthFactor: compact ? null : 1,
              child: compact
                  ? Icon(
                      status.icon,
                      size: Space.compactControlIcon,
                      color: StatusPill.colors(c, status.tone).$1,
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: Space.popoverMaxWidth,
                      ),
                      child: pill,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hide amounts, an eye reported as a toggle. On Windows its tooltip names
/// the shortcut (Ctrl+H).
class HideAmountsButton extends StatelessWidget {
  const HideAmountsButton({
    super.key,
    required this.hidden,
    required this.onPressed,
  });
  final bool hidden;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final shortcut = isDesktop(context) ? ' (Ctrl+H)' : '';
    return MergeSemantics(
      child: Semantics(
        toggled: hidden,
        child: AppIconButton(
          key: const ValueKey('shell-hide-amounts'),
          icon: hidden
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          tooltip: hidden ? 'Show amounts$shortcut' : 'Hide amounts$shortcut',
          onPressed: onPressed,
        ),
      ),
    );
  }
}
