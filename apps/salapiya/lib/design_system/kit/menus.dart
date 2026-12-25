import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme.dart';
import 'focus_ring.dart';

/// A [MenuAnchor] that Esc closes however it was opened (0.9, 9.7).
///
/// Flutter's own Esc only reaches a menu that has focus, and a menu opened
/// with the mouse leaves focus where it was. On Windows, Esc then went back
/// a page behind the open menu, or did nothing. Every open menu is kept
/// here, newest last, so the app's Esc closes it before going back.
///
/// A menu whose button sits near the window's right edge opens under it,
/// right edges lined up, rather than starting at the button and being
/// pushed flush against the window (0.9, 9.7). Flutter places a menu by
/// its anchor's reading direction, so only the placement reads right to
/// left; the button and the menu's items keep the page's direction.
class AppMenuAnchor extends StatefulWidget {
  const AppMenuAnchor({
    super.key,
    this.controller,
    this.style,
    this.alignmentOffset = Offset.zero,
    this.reservedPadding,
    this.useRootOverlay = false,
    this.crossAxisUnconstrained = true,
    this.onOpen,
    this.onClose,
    required this.menuChildren,
    this.builder,
    this.child,
  });

  final MenuController? controller;
  final MenuStyle? style;
  final Offset? alignmentOffset;
  final EdgeInsetsGeometry? reservedPadding;
  final bool useRootOverlay, crossAxisUnconstrained;
  final VoidCallback? onOpen, onClose;
  final List<Widget> menuChildren;
  final MenuAnchorChildBuilder? builder;
  final Widget? child;

  static final _open = <MenuController>[];

  /// Whether a menu is open: the shell keeps Android's Back in the app while
  /// one is (1.0).
  static final anyOpen = ValueNotifier(false);

  static void _changed() {
    // A menu can close as its page builds or goes.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _changed());
      return;
    }
    anyOpen.value = _open.any((c) => c.isOpen);
  }

  /// Closes the newest open menu. False when none is open.
  static bool closeNewest() {
    _open.removeWhere((c) => !c.isOpen);
    if (_open.isEmpty) return false;
    _open.removeLast().close();
    return true;
  }

  /// Closes every open menu (a guided tour's step ending, 1.0).
  static void closeAll() {
    while (closeNewest()) {}
  }

  /// Whether [context] is inside an open menu's items.
  static bool contains(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_InMenu>() != null;

  @override
  State<AppMenuAnchor> createState() => _AppMenuAnchorState();
}

class _AppMenuAnchorState extends State<AppMenuAnchor> {
  late MenuController controller = widget.controller ?? MenuController();
  final _anchor = GlobalKey();
  bool _fromEnd = false;

  @override
  void didUpdateWidget(AppMenuAnchor old) {
    super.didUpdateWidget(old);
    if (widget.controller != null && widget.controller != controller) {
      AppMenuAnchor._open.remove(controller);
      controller = widget.controller!;
    }
  }

  @override
  void dispose() {
    if (AppMenuAnchor._open.remove(controller)) AppMenuAnchor._changed();
    super.dispose();
  }

  /// Whether a menu of the usual width would run past the window's edge.
  void _measure() {
    if (!mounted) return;
    final box = _anchor.currentContext?.findRenderObject();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || overlay is! RenderBox) return;
    if (!box.attached || !box.hasSize || !overlay.hasSize) return;
    final right = box
        .localToGlobal(box.size.topRight(Offset.zero), ancestor: overlay)
        .dx;
    final fromEnd = overlay.size.width - right < Space.popoverMaxWidth;
    if (fromEnd != _fromEnd) setState(() => _fromEnd = fromEnd);
  }

  @override
  Widget build(BuildContext context) {
    final page = Directionality.of(context);
    final desktop = isDesktop(context);
    if (desktop) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
    Widget own(Widget child) =>
        Directionality(textDirection: page, child: child);
    final builder = widget.builder;
    final from = desktop && _fromEnd && page == TextDirection.ltr
        ? TextDirection.rtl
        : page;
    return Directionality(
      textDirection: from,
      child: MenuAnchor(
        controller: controller,
        style: widget.style,
        alignmentOffset: widget.alignmentOffset,
        reservedPadding: widget.reservedPadding,
        useRootOverlay: widget.useRootOverlay,
        crossAxisUnconstrained: widget.crossAxisUnconstrained,
        onOpen: () {
          AppMenuAnchor._open
            ..remove(controller)
            ..add(controller);
          AppMenuAnchor._changed();
          widget.onOpen?.call();
        },
        onClose: () {
          AppMenuAnchor._open.remove(controller);
          AppMenuAnchor._changed();
          widget.onClose?.call();
        },
        menuChildren: [
          for (final child in widget.menuChildren) _InMenu(child: own(child)),
        ],
        builder: builder == null
            ? null
            : (context, controller, child) => KeyedSubtree(
                key: _anchor,
                child: own(builder(context, controller, child)),
              ),
        // With a builder, the child is the builder's to place.
        child: widget.child == null
            ? null
            : builder != null
            ? widget.child
            : KeyedSubtree(key: _anchor, child: own(widget.child!)),
      ),
    );
  }
}

/// Marks a menu's items, so a guided tour knows a target is inside one.
class _InMenu extends InheritedWidget {
  const _InMenu({required super.child});
  @override
  bool updateShouldNotify(_InMenu old) => false;
}
