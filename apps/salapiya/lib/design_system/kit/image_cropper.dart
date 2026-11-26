import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'buttons.dart';
import 'focus_ring.dart';

/// Crops a picture to a square (§5, `ImageCropper`; 0.8, the profile
/// picture). The area shows exactly what's kept, under a round mask, and the
/// picture always covers it, so there's never an empty edge.
///
/// - Drag (touch or mouse) moves the picture; pinch, the scroll wheel, the
///   slider or − and + zoom.
/// - Keyboard: the arrow keys move by 8 (Shift: 32), + and − zoom, 0 starts
///   over.
/// - [onChanged] gets the square in [image]'s own pixels after every change,
///   and once after the first frame.
class ImageCropper extends StatefulWidget {
  const ImageCropper({
    super.key,
    required this.image,
    required this.onChanged,
    this.maxSide = Space.xxxl * 7,
  });
  final ui.Image image;
  final ValueChanged<Rect> onChanged;

  /// The crop area's largest side; it shrinks to fit narrower space.
  final double maxSide;

  /// Never closer than this many of the picture's pixels across, or 5×.
  static const minCropPixels = 96.0, maxZoom = 5.0;

  @override
  State<ImageCropper> createState() => _ImageCropperState();
}

class _Move extends Intent {
  const _Move(this.by);
  final Offset by;
}

class _Zoom extends Intent {
  const _Zoom(this.factor);
  final double factor;
}

class _Reset extends Intent {
  const _Reset();
}

/// Takes the pointer at once, so a drag inside a scrolling sheet moves the
/// picture rather than the sheet.
class _EagerScale extends ScaleGestureRecognizer {
  _EagerScale({super.debugOwner});
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolvePointer(event.pointer, GestureDisposition.accepted);
  }
}

class _ImageCropperState extends State<ImageCropper> {
  late Offset centre;
  double zoom = 1, _startZoom = 1;
  bool focused = false;

  double get _w => widget.image.width.toDouble();
  double get _h => widget.image.height.toDouble();
  double get _short => math.min(_w, _h);
  double get _maxZoom =>
      (_short / ImageCropper.minCropPixels).clamp(1.0, ImageCropper.maxZoom);

  /// The kept square, in the picture's pixels.
  Rect get crop => Rect.fromCenter(
    center: centre,
    width: _short / zoom,
    height: _short / zoom,
  );

  @override
  void initState() {
    super.initState();
    centre = Offset(_w / 2, _h / 2);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onChanged(crop);
    });
  }

  @override
  void didUpdateWidget(ImageCropper old) {
    super.didUpdateWidget(old);
    if (!identical(old.image, widget.image)) {
      zoom = 1;
      centre = Offset(_w / 2, _h / 2);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(crop);
      });
    }
  }

  void _set(Offset next, double nextZoom) {
    final z = nextZoom.clamp(1.0, _maxZoom);
    final half = _short / z / 2;
    final c = Offset(
      next.dx.clamp(half, _w - half),
      next.dy.clamp(half, _h - half),
    );
    if (c == centre && z == zoom) return;
    setState(() {
      centre = c;
      zoom = z;
    });
    widget.onChanged(crop);
  }

  /// Moves the picture by [by] of the area's own pixels, as a drag does.
  void _move(Offset by, double side) =>
      _set(centre - by * (crop.width / side), zoom);

  /// Zooms to [to], keeping the point under [focal] (in the area) still.
  void _zoomAt(double to, Offset focal, double side) {
    final scale = side / crop.width;
    final point = centre + (focal - Offset(side / 2, side / 2)) / scale;
    final z = to.clamp(1.0, _maxZoom);
    final next = side * z / _short;
    _set(point - (focal - Offset(side / 2, side / 2)) / next, z);
  }

  void _zoomBy(double factor) => _set(centre, zoom * factor);

  static String _percent(double z) => 'Zoom ${(z * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final canZoom = _maxZoom > 1;
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth, widget.maxSide);
        final step = Space.sm;
        final area = FocusableActionDetector(
          mouseCursor: SystemMouseCursors.move,
          onShowFocusHighlight: (v) => setState(() => focused = v),
          shortcuts: {
            for (final (key, d) in [
              (LogicalKeyboardKey.arrowLeft, const Offset(-1, 0)),
              (LogicalKeyboardKey.arrowRight, const Offset(1, 0)),
              (LogicalKeyboardKey.arrowUp, const Offset(0, -1)),
              (LogicalKeyboardKey.arrowDown, const Offset(0, 1)),
            ]) ...{
              SingleActivator(key): _Move(d * step),
              SingleActivator(key, shift: true): _Move(d * step * 4),
            },
            const SingleActivator(LogicalKeyboardKey.equal): const _Zoom(1.25),
            const SingleActivator(LogicalKeyboardKey.equal, shift: true):
                const _Zoom(1.25),
            const SingleActivator(LogicalKeyboardKey.add): const _Zoom(1.25),
            const SingleActivator(LogicalKeyboardKey.numpadAdd): const _Zoom(
              1.25,
            ),
            const SingleActivator(LogicalKeyboardKey.minus): const _Zoom(.8),
            const SingleActivator(LogicalKeyboardKey.numpadSubtract):
                const _Zoom(.8),
            const SingleActivator(LogicalKeyboardKey.digit0): const _Reset(),
            const SingleActivator(LogicalKeyboardKey.numpad0): const _Reset(),
          },
          actions: {
            _Move: CallbackAction<_Move>(onInvoke: (i) => _move(i.by, side)),
            _Zoom: CallbackAction<_Zoom>(onInvoke: (i) => _zoomBy(i.factor)),
            _Reset: CallbackAction<_Reset>(
              onInvoke: (_) => _set(Offset(_w / 2, _h / 2), 1),
            ),
          },
          child: Semantics(
            container: true,
            label: 'Crop area',
            hint:
                'Drag to move. Pinch or scroll to zoom. The arrow keys move; '
                'plus and minus zoom.',
            value: _percent(zoom),
            increasedValue: _percent((zoom * 1.25).clamp(1.0, _maxZoom)),
            decreasedValue: _percent((zoom * .8).clamp(1.0, _maxZoom)),
            onIncrease: canZoom ? () => _zoomBy(1.25) : null,
            onDecrease: canZoom ? () => _zoomBy(.8) : null,
            child: Listener(
              onPointerSignal: (event) {
                if (event is! PointerScrollEvent) return;
                GestureBinding.instance.pointerSignalResolver.register(
                  event,
                  (e) => _zoomAt(
                    zoom *
                        ((e as PointerScrollEvent).scrollDelta.dy < 0
                            ? 1.1
                            : 1 / 1.1),
                    e.localPosition,
                    side,
                  ),
                );
              },
              child: RawGestureDetector(
                gestures: {
                  _EagerScale:
                      GestureRecognizerFactoryWithHandlers<_EagerScale>(
                        () => _EagerScale(debugOwner: this),
                        (r) => r
                          ..onStart = (_) {
                            _startZoom = zoom;
                          }
                          ..onUpdate = (d) {
                            _move(d.focalPointDelta, side);
                            if (d.pointerCount > 1) {
                              _zoomAt(
                                _startZoom * d.scale,
                                d.localFocalPoint,
                                side,
                              );
                            }
                          },
                      ),
                },
                child: FocusRing(
                  visible: focused,
                  radius: Radii.controlOf(context),
                  child: Container(
                    key: const ValueKey('image-cropper-area'),
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: c.highContrast ? c.text : c.divider,
                      ),
                      borderRadius: BorderRadius.circular(
                        Radii.controlOf(context),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        Radii.controlOf(context),
                      ),
                      child: CustomPaint(
                        painter: _CropPainter(
                          widget.image,
                          crop,
                          scrim: c.modalScrim,
                          ring: c.highContrast ? c.text : c.surface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            area,
            const SizedBox(height: Space.sm),
            SizedBox(
              width: side,
              child: Row(
                children: [
                  AppIconButton(
                    key: const ValueKey('image-cropper-out'),
                    icon: Icons.remove,
                    tooltip: 'Zoom out',
                    onPressed: canZoom && zoom > 1 ? () => _zoomBy(.8) : null,
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: c.primary,
                        inactiveTrackColor: c.highContrast ? c.text : c.border,
                        thumbColor: c.primary,
                        overlayColor: c.primary.withValues(alpha: .12),
                      ),
                      child: Semantics(
                        label: 'Zoom',
                        child: Slider(
                          key: const ValueKey('image-cropper-zoom'),
                          value: zoom,
                          min: 1,
                          max: math.max(_maxZoom, 1.0001),
                          semanticFormatterCallback: (v) =>
                              '${(v * 100).round()}%',
                          onChanged: canZoom ? (v) => _set(centre, v) : null,
                        ),
                      ),
                    ),
                  ),
                  AppIconButton(
                    key: const ValueKey('image-cropper-in'),
                    icon: Icons.add,
                    tooltip: 'Zoom in',
                    onPressed: canZoom && zoom < _maxZoom
                        ? () => _zoomBy(1.25)
                        : null,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The kept square fills the area; outside the circle a scrim, and a ring on
/// the circle's edge.
class _CropPainter extends CustomPainter {
  _CropPainter(
    this.image,
    this.crop, {
    required this.scrim,
    required this.ring,
  });
  final ui.Image image;
  final Rect crop;
  final Color scrim, ring;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawImageRect(
      image,
      crop,
      area,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(area),
        Path()..addOval(area),
      ),
      Paint()..color = scrim,
    );
    canvas.drawOval(
      area.deflate(Space.xxs / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Space.xxs
        ..color = ring,
    );
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      !identical(old.image, image) ||
      old.crop != crop ||
      old.scrim != scrim ||
      old.ring != ring;
}
