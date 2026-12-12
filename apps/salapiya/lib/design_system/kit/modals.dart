import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'buttons.dart';
import 'compact_form.dart';
import 'fields.dart';
import 'focus_ring.dart';

/// A modal's body as short paragraphs.
class ModalParagraphs extends StatelessWidget {
  const ModalParagraphs(this.lines, {super.key});
  final List<String> lines;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, line) in lines.indexed) ...[
        if (i > 0) const SizedBox(height: Space.sm),
        Text(line),
      ],
    ],
  );
}

/// A modal button. The modal closes with [value] unless [onPressed] returns
/// false (e.g. a short form that fails validation).
class ModalAction<T> {
  const ModalAction(
    this.label, {
    this.value,
    this.destructive = false,
    this.onPressed,
    this.ready,
  });
  const ModalAction.cancel({this.label = 'Cancel'})
    : value = null,
      destructive = false,
      onPressed = null,
      ready = null;
  final String label;
  final T? value;
  final bool destructive;
  final FutureOr<bool> Function()? onPressed;

  /// When set, the button stays off until this is true. Null is always on.
  final ValueListenable<bool>? ready;
}

/// What a modal is for; [showAdaptiveModal] picks the surface from it.
enum ModalPurpose {
  /// A confirmation with at most two actions: a dialog on every platform.
  confirm,

  /// A choice or a short form (about 3 fields): a dialog on Windows, a bottom
  /// sheet on Android. Long forms are pages, not modals.
  choice,
}

enum ModalPresentation { dialog, sheet }

/// Title, a scrolling body and fixed actions. A destructive primary starts
/// with focus on Cancel, so Enter never confirms it by accident. A choice
/// list whose rows close the modal passes a null [primary] and keeps Cancel.
class ModalScaffold<T> extends StatelessWidget {
  const ModalScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.primary,
    this.secondary = const ModalAction.cancel(),
    this.extra,
    this.presentation = ModalPresentation.dialog,
    this.bodySide = Space.dialogPadding,
  });
  final String title;
  final Widget body;

  /// The body's side padding. A sheet of rows passes
  /// `Space.dialogPadding - ListRow.horizontalPadding`, so the rows' own
  /// padding brings their icons and text under the title (0.9, §7).
  final double bodySide;
  final ModalAction<T>? primary;
  final ModalAction<T>? secondary;

  /// A third action at the same size as the other two, such as Delete item
  /// on an edit form: last in a sheet, first in a dialog's row. Usually
  /// destructive.
  final ModalAction<T>? extra;
  final ModalPresentation presentation;

  Future<void> _press(BuildContext context, ModalAction<T> action) async {
    final close = await action.onPressed?.call() ?? true;
    if (close && context.mounted) Navigator.of(context).pop(action.value);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sheet = presentation == ModalPresentation.sheet;
    final cancelFirst = primary?.destructive ?? false;
    Widget primaryNow(bool ready) => AppButton(
      primary!.label,
      variant: primary!.destructive
          ? AppButtonVariant.destructive
          : AppButtonVariant.primary,
      onPressed: ready ? () => _press(context, primary!) : null,
      expand: sheet,
    );
    final primaryButton = primary == null
        ? null
        : primary!.ready == null
        ? primaryNow(true)
        : ValueListenableBuilder<bool>(
            valueListenable: primary!.ready!,
            builder: (_, ready, _) => primaryNow(ready),
          );
    final secondaryButton = secondary == null
        ? null
        : AppButton(
            secondary!.label,
            variant: sheet
                ? AppButtonVariant.secondary
                : AppButtonVariant.tertiary,
            onPressed: () => _press(context, secondary!),
            autofocus: cancelFirst,
            expand: sheet,
          );
    final extraButton = extra == null
        ? null
        : AppButton(
            extra!.label,
            key: ValueKey('modal-extra-${extra!.label}'),
            variant: extra!.destructive
                ? AppButtonVariant.destructive
                : sheet
                ? AppButtonVariant.secondary
                : AppButtonVariant.tertiary,
            onPressed: () => _press(context, extra!),
            expand: sheet,
          );
    final actions = sheet
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?primaryButton,
              if (primaryButton != null && secondaryButton != null)
                const SizedBox(height: Space.sm),
              ?secondaryButton,
              if (extraButton != null) ...[
                const SizedBox(height: Space.sm),
                extraButton,
              ],
            ],
          )
        : OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            overflowDirection: VerticalDirection.up,
            spacing: Space.sm,
            overflowSpacing: Space.sm,
            children: [?extraButton, ?secondaryButton, ?primaryButton],
          );
    // The side padding sits inside the scroll view, so its scrollbar runs
    // along the popup's edge, not over the fields (review 4).
    const side = EdgeInsets.symmetric(horizontal: Space.dialogPadding);
    return Padding(
      padding: EdgeInsets.only(
        top: sheet ? 0 : Space.dialogPadding,
        bottom: Space.dialogPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // An empty title leaves the heading to the body (the profile sheet
          // names its profile under the picture).
          if (title.isNotEmpty) ...[
            Padding(
              padding: side,
              child: Semantics(
                header: true,
                child: Text(title, style: text.headlineSmall),
              ),
            ),
            const SizedBox(height: Space.dialogTitleGap),
          ],
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: bodySide),
              child: DefaultTextStyle.merge(
                style: text.bodyMedium,
                child: body,
              ),
            ),
          ),
          const SizedBox(height: Space.actionsGap),
          Padding(padding: side, child: actions),
        ],
      ),
    );
  }
}

/// Runs [show] and then returns focus to whatever had it before.
Future<T?> restoringFocus<T>(Future<T?> Function() show) async {
  final previous = FocusManager.instance.primaryFocus;
  final result = await show();
  if (previous != null &&
      previous.context != null &&
      previous.canRequestFocus) {
    previous.requestFocus();
  }
  return result;
}

/// A centered, width-bounded dialog. Esc and the scrim close it.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required String title,
  required Widget body,
  required ModalAction<T>? primary,
  ModalAction<T>? secondary = const ModalAction.cancel(),
  ModalAction<T>? extra,
  double maxWidth = Space.dialogMaxWidth,
}) => restoringFocus(
  () => showDialog<T>(
    context: context,
    animationStyle: Motion.of(context, Motion.medium) == Duration.zero
        ? AnimationStyle.noAnimation
        : null,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(Space.lg),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ModalScaffold<T>(
          title: title,
          body: body,
          primary: primary,
          secondary: secondary,
          extra: extra,
        ),
      ),
    ),
  ),
);

/// A modal bottom sheet with a drag handle; respects the keyboard. It opens on
/// the root navigator so it covers the app shell's dock.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required Widget body,
  required ModalAction<T>? primary,
  ModalAction<T>? secondary = const ModalAction.cancel(),
  ModalAction<T>? extra,
  double bodySide = Space.dialogPadding,
}) => restoringFocus(
  () => showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: Motion.of(context, Motion.medium) == Duration.zero
        ? AnimationStyle.noAnimation
        : null,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ModalScaffold<T>(
        title: title,
        body: body,
        primary: primary,
        secondary: secondary,
        extra: extra,
        presentation: ModalPresentation.sheet,
        bodySide: bodySide,
      ),
    ),
  ),
);

/// Picks the surface from [purpose] and the platform (§5 modal rule).
Future<T?> showAdaptiveModal<T>(
  BuildContext context, {
  required String title,
  required Widget body,
  required ModalAction<T>? primary,
  ModalAction<T>? secondary = const ModalAction.cancel(),
  ModalAction<T>? extra,
  ModalPurpose purpose = ModalPurpose.confirm,
}) {
  if (purpose == ModalPurpose.choice && !isDesktop(context)) {
    return showAppSheet<T>(
      context,
      title: title,
      body: body,
      primary: primary,
      secondary: secondary,
      extra: extra,
    );
  }
  return showAppDialog<T>(
    context,
    title: title,
    body: body,
    primary: primary,
    secondary: secondary,
    extra: extra,
    maxWidth: purpose == ModalPurpose.choice
        ? Space.formMaxWidth
        : Space.dialogMaxWidth,
  );
}

/// A consequential action behind a typed phrase. It opens with focus on
/// Cancel and its button stays off until [phrase] is typed exactly. True
/// means confirmed.
Future<bool> showTypedConfirmation(
  BuildContext context, {
  required String title,
  required String body,
  required String phrase,
  required String action,
}) async {
  final ready = ValueNotifier(false);
  final done = await showAdaptiveModal<bool>(
    context,
    title: title,
    body: _TypedBody(body: body, phrase: phrase, ready: ready),
    primary: ModalAction(action, value: true, destructive: true, ready: ready),
  );
  return done == true;
}

class _TypedBody extends StatefulWidget {
  const _TypedBody({
    required this.body,
    required this.phrase,
    required this.ready,
  });
  final String body, phrase;
  final ValueNotifier<bool> ready;
  @override
  State<_TypedBody> createState() => _TypedBodyState();
}

class _TypedBodyState extends State<_TypedBody> {
  // Owned here, so it outlives the closing animation.
  final typed = TextEditingController();
  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.body),
      const SizedBox(height: Space.md),
      CompactForm(
        child: HelpTextField(
          key: const ValueKey('typed-confirmation'),
          label: 'Type ${widget.phrase}',
          controller: typed,
          onChanged: (text) => widget.ready.value = text == widget.phrase,
        ),
      ),
    ],
  );
}
