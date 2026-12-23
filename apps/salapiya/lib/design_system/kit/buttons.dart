import 'package:flutter/material.dart';

import '../theme.dart';
import 'focus_ring.dart';
import 'motion_patterns.dart';

enum AppButtonVariant { primary, secondary, tertiary, destructive }

/// A labelled action. The label starts with a verb and names the result.
///
/// Busy shows a spinner in the icon slot and disables the button; give a
/// button that can be busy an [icon] so its width doesn't change.
/// [disabledReason] explains a disabled button (tooltip and screen reader).
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.busy = false,
    this.disabledReason,
    this.expand = false,
    this.autofocus = false,
    this.focusNode,
  });
  const AppButton.secondary(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.disabledReason,
    this.expand = false,
    this.autofocus = false,
    this.focusNode,
  }) : variant = AppButtonVariant.secondary;
  const AppButton.tertiary(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.disabledReason,
    this.expand = false,
    this.autofocus = false,
    this.focusNode,
  }) : variant = AppButtonVariant.tertiary;
  const AppButton.destructive(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.disabledReason,
    this.expand = false,
    this.autofocus = false,
    this.focusNode,
  }) : variant = AppButtonVariant.destructive;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool busy, expand, autofocus;
  final String? disabledReason;
  final FocusNode? focusNode;

  static ButtonStyle destructiveStyle(BuildContext context) {
    final c = CraftTheme.of(context);
    final (error, _) = c.tone(NoticeTone.error);
    return ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? c.subtle : error,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? c.secondary : c.surface,
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.pressed)
            ? c.surface.withValues(alpha: .16)
            : s.contains(WidgetState.hovered)
            ? c.surface.withValues(alpha: .10)
            : null,
      ),
      side: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.focused)
            ? BorderSide(color: c.surface, width: 2)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    final action = enabled ? onPressed : null;
    final iconWidget = busy
        ? SizedBox.square(
            dimension: Space.lg,
            child: CircularProgressIndicator(
              strokeWidth: Space.xxs,
              color: CraftTheme.of(context).secondary,
            ),
          )
        : icon == null
        ? null
        : Icon(icon);
    // A label that wraps fills the button's width, so its lines need centring
    // themselves (1.0).
    final text = Text(label, textAlign: TextAlign.center);
    Widget button = switch (variant) {
      AppButtonVariant.primary || AppButtonVariant.destructive =>
        iconWidget == null
            ? FilledButton(
                onPressed: action,
                autofocus: autofocus,
                focusNode: focusNode,
                style: variant == AppButtonVariant.destructive
                    ? destructiveStyle(context)
                    : null,
                child: text,
              )
            : FilledButton.icon(
                onPressed: action,
                autofocus: autofocus,
                focusNode: focusNode,
                style: variant == AppButtonVariant.destructive
                    ? destructiveStyle(context)
                    : null,
                icon: iconWidget,
                label: text,
              ),
      AppButtonVariant.secondary =>
        iconWidget == null
            ? OutlinedButton(
                onPressed: action,
                autofocus: autofocus,
                focusNode: focusNode,
                child: text,
              )
            : OutlinedButton.icon(
                onPressed: action,
                autofocus: autofocus,
                focusNode: focusNode,
                icon: iconWidget,
                label: text,
              ),
      AppButtonVariant.tertiary =>
        iconWidget == null
            ? TextButton(
                onPressed: action,
                autofocus: autofocus,
                focusNode: focusNode,
                child: text,
              )
            : TextButton.icon(
                onPressed: action,
                autofocus: autofocus,
                focusNode: focusNode,
                icon: iconWidget,
                label: text,
              ),
    };
    button = PressScale(
      enabled: enabled,
      depth: Motion.pressButton,
      child: button,
    );
    if (expand) button = SizedBox(width: double.infinity, child: button);
    final reason = busy
        ? 'Working'
        : onPressed == null
        ? disabledReason
        : null;
    if (reason == null) return button;
    return Semantics(
      hint: reason,
      child: onPressed == null && !busy
          ? Tooltip(message: reason, child: button)
          : button,
    );
  }
}

/// `destructive`: deletes, removes, discards or lets go of something, so its
/// icon is in the error color (0.8). Archive, clear and sign out aren't.
enum AppIconButtonVariant { standard, filled, outlined, destructive }

/// An icon-only action. [tooltip] is required: it is the visible hover label
/// and the screen-reader name.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.variant = AppIconButtonVariant.standard,
    this.focusNode,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final AppIconButtonVariant variant;
  final FocusNode? focusNode;
  @override
  Widget build(BuildContext context) => PressScale(
    enabled: onPressed != null,
    depth: Motion.pressIcon,
    child: _button(context),
  );

  Widget _button(BuildContext context) => switch (variant) {
    AppIconButtonVariant.standard => IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
      focusNode: focusNode,
    ),
    // The theme's primary foreground would vanish on the primary fill.
    AppIconButtonVariant.filled => IconButton.filled(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
      focusNode: focusNode,
      style: IconButton.styleFrom(
        foregroundColor: CraftTheme.of(context).onPrimary,
        backgroundColor: CraftTheme.of(context).primary,
        disabledBackgroundColor: CraftTheme.of(context).subtle,
        disabledForegroundColor: CraftTheme.of(context).secondary,
      ),
    ),
    AppIconButtonVariant.outlined => IconButton.outlined(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
      focusNode: focusNode,
    ),
    AppIconButtonVariant.destructive => IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
      focusNode: focusNode,
      color: Theme.of(context).colorScheme.error,
    ),
  };
}

/// A ⋯ menu's Delete (or Remove) item, in the error color like every
/// destructive action (0.8). Null [onPressed] disables it.
class DeleteMenuItem extends StatelessWidget {
  const DeleteMenuItem({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.delete_outline,
  });
  final String label;
  final VoidCallback? onPressed;

  /// Null in a menu whose other items have no icons.
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final error = onPressed == null
        ? CraftTheme.of(context).secondary
        : Theme.of(context).colorScheme.error;
    return MenuItemButton(
      leadingIcon: icon == null ? null : Icon(icon, color: error),
      onPressed: onPressed,
      style: MenuItemButton.styleFrom(foregroundColor: error, iconColor: error),
      child: Text(label),
    );
  }
}

/// Two buttons offered as a choice in a sheet's or dialog's content, such
/// as Use fingerprint and Not now (0.9, milestone 9.7): stacked full width
/// on a phone, like the sheet's own actions under them, and two equal
/// halves side by side on Windows. A direction pair (‹ Previous, Save and
/// next ›) isn't a choice and stays side by side.
class ButtonPair extends StatelessWidget {
  const ButtonPair({super.key, required this.first, required this.second});
  final Widget first, second;
  @override
  Widget build(BuildContext context) => isDesktop(context)
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: Space.sm),
            Expanded(child: second),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            const SizedBox(height: Space.sm),
            second,
          ],
        );
}

/// Buttons a step smaller on a phone (review 5 of Simpler groups): about
/// 40 tall with tighter sides, the touch target still 48. Groups wraps its
/// body in it on Android; Windows' buttons are already compact.
class CompactButtons extends StatelessWidget {
  const CompactButtons({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, Space.xxxl - Space.sm)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: Space.md),
      ),
      textStyle: WidgetStatePropertyAll(theme.textTheme.labelLarge),
      iconSize: const WidgetStatePropertyAll(Space.lg),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.compact,
    );
    return Theme(
      data: theme.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: style.merge(theme.filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: style.merge(theme.outlinedButtonTheme.style),
        ),
        textButtonTheme: TextButtonThemeData(
          style: style.merge(theme.textButtonTheme.style),
        ),
      ),
      child: child,
    );
  }
}
