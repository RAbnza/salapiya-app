import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

import '../theme.dart';

// The first motion patterns (0.9 plan §10, DESIGN_SYSTEM Motion): Press,
// Saved's success tick, the error shake and rolling amounts. Every one is
// instant, or still, with reduced motion, and none delays a tap or a value.

/// Press: the child sinks while a pointer is down and springs back when it
/// lifts. How far follows its size (an icon button 94%, a button 96%, a row
/// or card 98%), half as deep on Windows, where hover leads.
///
/// It listens to raw pointers, so it never delays or takes a tap from the
/// child's own gestures. A finger that moves past the touch slop (a scroll)
/// lets go at once, so a list doesn't shrink under a scrolling finger.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.depth,
  });
  final Widget child;

  /// Off when the control is disabled.
  final bool enabled;

  /// [Motion.pressIcon], [Motion.pressButton] or [Motion.pressSurface] for
  /// a control that knows what it is (a full-width phone button is still a
  /// button); left out, it's read from the size when pressed.
  final double? depth;

  /// How far a box of [size] sinks: an icon-sized box (56 or less each way)
  /// 0.94, a button-sized one (60 tall, 320 wide at most) 0.96, anything
  /// bigger 0.98. [given] overrides the size. Half as deep on Windows.
  static double depthFor(Size size, {required bool desktop, double? given}) {
    final depth =
        given ??
        (size.width <= Space.target + Space.sm &&
                size.height <= Space.target + Space.sm
            ? Motion.pressIcon
            : size.height <= Space.target + Space.md &&
                  size.width <= Space.popoverMaxWidth
            ? Motion.pressButton
            : Motion.pressSurface);
    return desktop ? 1 - (1 - depth) / 2 : depth;
  }

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 pressed; the spring takes it a little below 0 on release.
  late final press = AnimationController.unbounded(vsync: this);
  double depth = Motion.pressSurface;
  Offset? down;

  @override
  void dispose() {
    press.dispose();
    super.dispose();
  }

  void start(PointerDownEvent e) {
    if (!widget.enabled || Motion.reduced(context)) return;
    final size = context.size;
    if (size == null) return;
    depth = PressScale.depthFor(
      size,
      desktop: Density.of(context),
      given: widget.depth,
    );
    down = e.position;
    press.animateTo(1, duration: Motion.quick, curve: Motion.enter);
  }

  void move(PointerMoveEvent e) {
    if (down != null && (e.position - down!).distance > kTouchSlop) release();
  }

  void release([PointerEvent? _]) {
    if (down == null) return;
    down = null;
    void back() {
      if (mounted && down == null) {
        press.animateTo(0, duration: Motion.medium, curve: Motion.spring);
      }
    }

    // A quick tap still shows a short dip: finish going down first.
    if (press.isAnimating) {
      press
          .animateTo(1, duration: Motion.quick * (1 - press.value).clamp(0, 1))
          .whenCompleteOrCancel(back);
    } else {
      back();
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: start,
    onPointerMove: move,
    onPointerUp: release,
    onPointerCancel: release,
    child: AnimatedBuilder(
      animation: press,
      child: widget.child,
      builder: (context, child) =>
          Transform.scale(scale: 1 - (1 - depth) * press.value, child: child),
    ),
  );
}

/// Saved: a ring draws, the tick follows before the ring finishes, and a
/// small spring pop ends it, [Motion.tick] in all. [onLanded] fires as the
/// tick lands (the success cue goes there). With reduced motion it's drawn
/// still and [onLanded] fires straight away.
class SuccessTick extends StatefulWidget {
  const SuccessTick({
    super.key,
    required this.size,
    required this.color,
    this.onLanded,
  });
  final double size;
  final Color color;
  final VoidCallback? onLanded;

  /// Where the tick lands, as a share of [Motion.tick].
  static const landsAt = .8;

  @override
  State<SuccessTick> createState() => _SuccessTickState();
}

class _SuccessTickState extends State<SuccessTick>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Motion.tick,
  );
  bool landed = false;

  @override
  void initState() {
    super.initState();
    controller.addListener(() {
      if (!landed && controller.value >= SuccessTick.landsAt) land();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Motion.reduced(context)) {
        controller.value = 1;
        land();
      } else {
        controller.forward();
      }
    });
  }

  void land() {
    if (landed) return;
    landed = true;
    widget.onLanded?.call();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final t = controller.value;
        double part(double from, double to, Curve curve) =>
            curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));
        final pop = .92 + .08 * part(.6, 1, Motion.spring);
        return Transform.scale(
          scale: t == 0 ? .92 : pop,
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _TickPainter(
              color: widget.color,
              ring: part(0, .62, Motion.enter),
              tick: part(.4, SuccessTick.landsAt, Motion.enter),
            ),
          ),
        );
      },
    ),
  );
}

class _TickPainter extends CustomPainter {
  const _TickPainter({
    required this.color,
    required this.ring,
    required this.tick,
  });
  final Color color;
  final double ring, tick;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = Space.xxs;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final r = size.width / 2 - stroke;
    final c = size.center(Offset.zero);
    if (ring > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        2 * math.pi * ring,
        false,
        paint,
      );
    }
    if (tick > 0) {
      // The tick's two strokes, as shares of the ring: down to the corner,
      // then up to the right.
      final a = c + Offset(-r * .42, r * .02);
      final b = c + Offset(-r * .12, r * .32);
      final e = c + Offset(r * .45, -r * .3);
      final first = (a - b).distance, second = (e - b).distance;
      final drawn = (first + second) * tick;
      final path = Path()..moveTo(a.dx, a.dy);
      if (drawn <= first) {
        final p = Offset.lerp(a, b, drawn / first)!;
        path.lineTo(p.dx, p.dy);
      } else {
        final p = Offset.lerp(b, e, (drawn - first) / second)!;
        path
          ..lineTo(b.dx, b.dy)
          ..lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.ring != ring || old.tick != tick || old.color != color;
}

/// Debt paid off (0.9, §10), once per debt, in the form's Saved card: a
/// large tick draws as [SuccessTick] does and, as it lands, [onLanded]
/// fires (`Cue.paidOff` goes there) and a burst of [dots] spreads out from
/// it and fades, [Motion.moment] in all. [child] (the words) shows under
/// the tick from the first frame. A tap skips to the still end, playing
/// the cue then if the tick hadn't landed. With reduced motion it's still
/// from the start, with no dots, and [onLanded] fires straight away.
class PaidOffMoment extends StatefulWidget {
  const PaidOffMoment({
    super.key,
    required this.size,
    required this.color,
    required this.dots,
    required this.child,
    this.onLanded,
  });
  final double size;

  /// The tick's colour and the dots' (the brand purple).
  final Color color, dots;
  final Widget child;
  final VoidCallback? onLanded;

  /// How many dots burst out.
  static const dotCount = 12;

  /// Where the tick lands, as a share of [Motion.moment].
  static double get landsAt =>
      Motion.tick.inMicroseconds *
      SuccessTick.landsAt /
      Motion.moment.inMicroseconds;

  @override
  State<PaidOffMoment> createState() => _PaidOffMomentState();
}

class _PaidOffMomentState extends State<PaidOffMoment>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Motion.moment,
  );
  bool landed = false;

  @override
  void initState() {
    super.initState();
    controller.addListener(() {
      if (!landed && controller.value >= PaidOffMoment.landsAt) land();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Motion.reduced(context)) {
        controller.value = 1;
        land();
      } else {
        controller.forward();
      }
    });
  }

  void land() {
    if (landed) return;
    landed = true;
    widget.onLanded?.call();
  }

  /// A tap: straight to the still end.
  void skip() {
    if (!controller.isAnimating) return;
    controller.stop();
    controller.value = 1;
    land();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tickShare = Motion.tick.inMicroseconds / Motion.moment.inMicroseconds;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: skip,
      child: AnimatedBuilder(
        animation: controller,
        child: widget.child,
        builder: (context, words) {
          final v = controller.value;
          final t = (v / tickShare).clamp(0.0, 1.0);
          final land = PaidOffMoment.landsAt;
          final burst = v <= land ? 0.0 : ((v - land) / (1 - land));
          double part(double from, double to, Curve curve) =>
              curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));
          final pop = .92 + .08 * part(.6, 1, Motion.spring);
          return CustomPaint(
            painter: burst <= 0 || burst >= 1
                ? null
                : _BurstPainter(
                    color: widget.dots,
                    progress: Motion.enter.transform(burst),
                    from: widget.size / 2,
                    center: widget.size / 2,
                  ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Transform.scale(
                    scale: t == 0 ? .92 : pop,
                    child: CustomPaint(
                      size: Size.square(widget.size),
                      painter: _TickPainter(
                        color: widget.color,
                        ring: part(0, .62, Motion.enter),
                        tick: part(.4, SuccessTick.landsAt, Motion.enter),
                      ),
                    ),
                  ),
                ),
                words!,
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The paid-off moment's dots: out from the tick's ring, fading as they go.
class _BurstPainter extends CustomPainter {
  const _BurstPainter({
    required this.color,
    required this.progress,
    required this.from,
    required this.center,
  });
  final Color color;
  final double progress, from, center;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, center);
    final travel = from * 1.6;
    final paint = Paint()..color = color.withValues(alpha: 1 - progress);
    for (var i = 0; i < PaidOffMoment.dotCount; i++) {
      final angle = 2 * math.pi * i / PaidOffMoment.dotCount + math.pi / 12;
      // Every other dot goes a little further, so the burst isn't a ring.
      final reach = from + travel * progress * (i.isEven ? 1 : .7);
      canvas.drawCircle(
        c + Offset(math.cos(angle), math.sin(angle)) * reach,
        Space.xs * (1 - progress * .5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) =>
      old.progress != progress || old.color != color;
}

/// Refused or error: the field shakes three times, [Motion.shakeDistance]
/// each way, over [Motion.shake], each time [trigger] goes up. Still with
/// reduced motion.
class ErrorShake extends StatefulWidget {
  const ErrorShake({super.key, required this.trigger, required this.child});
  final int trigger;
  final Widget child;
  @override
  State<ErrorShake> createState() => _ErrorShakeState();
}

class _ErrorShakeState extends State<ErrorShake>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Motion.shake,
  );

  @override
  void didUpdateWidget(ErrorShake old) {
    super.didUpdateWidget(old);
    if (widget.trigger > old.trigger && !Motion.reduced(context)) {
      controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (context, child) {
      final t = controller.value;
      final dx = t == 0 || t == 1
          ? 0.0
          : math.sin(t * 3 * 2 * math.pi) * Motion.shakeDistance * (1 - t);
      return Transform.translate(offset: Offset(dx, 0), child: child);
    },
  );
}

/// My own changes, for [RollingAmount]: `LocalStore.commit` marks one each
/// time I save (app.dart connects them). A total that changes within
/// [window] of a mark rolls; a sync, a screen opening or Hide amounts
/// never marks, so they never roll.
abstract final class MyChange {
  static DateTime? _at;

  /// Long enough for the save to reload the records and rebuild.
  static const window = Duration(seconds: 2);
  static void mark() => _at = DateTime.now();
  static bool get fresh =>
      _at != null && DateTime.now().difference(_at!) < window;

  @visibleForTesting
  static void reset() => _at = null;
}

/// Amount change: a total that changed because of something I did rolls
/// its changed digits from the old figure to the new one. Each digit slides
/// straight from its old value to its new one (up when the total went up,
/// down when it went down), starting [Motion.digitStagger] apart from the
/// right, and every digit is done within [Motion.long].
///
/// - Layout and the screen reader always have the final value.
/// - At rest it's the same plain `Text` as before.
/// - A first build, a screen opening, a sync or hidden amounts swap
///   without rolling, as does everything with reduced motion.
/// - If a form covers the total when it changes, the roll waits until the
///   form closes. If the total is on a hidden tab, it just swaps.
class RollingAmount extends StatefulWidget {
  const RollingAmount(
    this.text, {
    super.key,
    required this.style,
    this.textAlign,
    this.softWrap = false,
  });
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  /// As the plain `Text` it stands in for; a figure stays on one line.
  final bool softWrap;

  /// Only figures roll: "Amount hidden" or "Not available yet" swap.
  static bool rolls(String from, String to) {
    final words = RegExp('[A-Za-z]');
    final digit = RegExp('[0-9]');
    return from != to &&
        digit.hasMatch(from) &&
        digit.hasMatch(to) &&
        !words.hasMatch(from) &&
        !words.hasMatch(to);
  }

  /// Whether the figure went up, read from its digits and sign.
  static bool wentUp(String from, String to) {
    double? value(String s) {
      final negative = s.contains('-') || s.contains('−');
      final n = double.tryParse(s.replaceAll(RegExp('[^0-9.]'), ''));
      return n == null ? null : (negative ? -n : n);
    }

    final a = value(from), b = value(to);
    return a == null || b == null || b >= a;
  }

  @override
  State<RollingAmount> createState() => _RollingAmountState();
}

class _RollingAmountState extends State<RollingAmount>
    with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(vsync: this, duration: Motion.long)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) {
            setState(() => from = null);
          }
        });

  /// The figure it's rolling from, while it rolls.
  String? from;

  /// A roll waiting for the form over it to close.
  String? waiting;

  @override
  void didUpdateWidget(RollingAmount old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    if (RollingAmount.rolls(old.text, widget.text) && MyChange.fresh) {
      waiting = from ?? old.text;
      from = null;
      controller.stop();
      _tryRoll();
    } else {
      waiting = from = null;
      controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on whether its page is on top and whether it's shown, so a
    // waiting roll starts when the form over it closes.
    ModalRoute.isCurrentOf(context);
    TickerMode.valuesOf(context);
    if (waiting != null) _tryRoll();
  }

  void _tryRoll() {
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (!current) return; // Waits for the form to close.
    final start = waiting;
    waiting = null;
    if (start == null ||
        !TickerMode.valuesOf(context).enabled ||
        Motion.reduced(context)) {
      from = null;
      return;
    }
    from = start;
    controller.forward(from: 0);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plain = Text(
      widget.text,
      softWrap: widget.softWrap,
      textAlign: widget.textAlign,
      style: widget.style,
    );
    final start = from;
    if (start == null) return plain;
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) => CustomPaint(
          painter: _RollPainter(
            from: start,
            to: widget.text,
            style: widget.style,
            scaler: MediaQuery.textScalerOf(context),
            direction: Directionality.of(context),
            t: controller.value,
            up: RollingAmount.wentUp(start, widget.text),
          ),
          // Sized by the final figure, so nothing around it moves.
          child: Opacity(opacity: 0, child: plain),
        ),
      ),
    );
  }
}

class _RollPainter extends CustomPainter {
  _RollPainter({
    required this.from,
    required this.to,
    required this.style,
    required this.scaler,
    required this.direction,
    required this.t,
    required this.up,
  });
  final String from, to;
  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;
  final double t;
  final bool up;

  static bool _digit(String c) =>
      c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;

  TextPainter _painter(String text, {Color? color}) => TextPainter(
    text: TextSpan(
      text: text,
      style: color == null ? style : style.copyWith(color: color),
    ),
    textScaler: scaler,
    textDirection: direction,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final whole = _painter(to);
    // The final figure sits at the box's end, as the plain text would.
    final origin = Offset(size.width - whole.width, 0);
    final shift = to.length - from.length;
    // Every figure passes its color; none would mean nothing to draw.
    final color = style.color ?? Colors.transparent;
    final transparent = color.withValues(alpha: 0);
    // Which characters move: aligned from the right.
    final moving = <int>[];
    for (var i = 0; i < to.length; i++) {
      final j = i - shift;
      final old = j >= 0 && j < from.length ? from[j] : null;
      if (old != to[i]) moving.add(i);
    }
    // Everything that stays, in place, with the moving ones left out.
    final still = TextPainter(
      text: TextSpan(
        style: style,
        children: [
          for (var i = 0; i < to.length; i++)
            TextSpan(
              text: to[i],
              style: moving.contains(i) ? TextStyle(color: transparent) : null,
            ),
        ],
      ),
      textScaler: scaler,
      textDirection: direction,
      maxLines: 1,
    )..layout();
    still.paint(canvas, origin);
    final total = Motion.long.inMicroseconds;
    final step = Motion.digitStagger.inMicroseconds;
    for (final (k, i) in moving.reversed.indexed) {
      // The k-th from the right starts k staggers in, capped so the last
      // still has half the time; all finish together.
      final begin = math.min(k * step, total ~/ 2) / total;
      final p = Motion.move.transform(((t - begin) / (1 - begin)).clamp(0, 1));
      final box = whole
          .getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: i + 1),
          )
          .firstOrNull;
      if (box == null) continue;
      final cell = box.toRect().shift(origin);
      final j = i - shift;
      final old = j >= 0 && j < from.length ? from[j] : null;
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(cell.left, 0, cell.right, size.height));
      final h = size.height;
      final sign = up ? 1 : -1;
      if (old != null && _digit(old) && _digit(to[i])) {
        final leaving = _painter(old);
        leaving.paint(canvas, Offset(cell.left, -sign * p * h));
        final arriving = _painter(to[i]);
        arriving.paint(canvas, Offset(cell.left, sign * (1 - p) * h));
      } else {
        // A new leading digit, comma or sign fades in where it lands.
        final arriving = _painter(to[i], color: color.withValues(alpha: p));
        arriving.paint(canvas, Offset(cell.left, 0));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RollPainter old) =>
      old.t != t || old.from != from || old.to != to || old.style != style;
}
