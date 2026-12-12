import 'package:flutter/widgets.dart';

// Motion tokens (DESIGN_SYSTEM §3 Motion, 0.9 plan §10). Every duration,
// curve, scale and distance a widget animates with comes from here; the
// consistency sweep fails on a literal one in real-use code. theme.dart
// exports this file, so `import '../theme.dart'` still brings `Motion`.

abstract final class Motion {
  /// Press, hover, focus ring, toggles.
  static const quick = Duration(milliseconds: 100);

  /// Menus, tooltips, chips, the segmented pill, small disclosures.
  static const short = Duration(milliseconds: 160);

  /// Sheets, dialogs, panels, card expand, list insert and remove, and a
  /// press springing back. Was 200 before 0.9.
  static const medium = Duration(milliseconds: 240);

  /// Page transitions, rolling amounts, progress bars, the success tick
  /// (450 with its overlap).
  static const long = Duration(milliseconds: 360);

  /// A celebration, rare: the Debt paid off moment.
  static const moment = Duration(milliseconds: 1200);

  /// The success tick: the ring draws, the tick starts before it finishes.
  static const tick = Duration(milliseconds: 450);

  /// The error shake: three times, [shakeDistance] each way.
  static const shake = Duration(milliseconds: 300);

  /// How long a small field note stays up. Not an animation.
  static const note = Duration(seconds: 3);

  /// Something leaving takes about 75% of the time it took to arrive.
  static Duration exitOf(Duration enter) => enter * .75;

  /// Appearing.
  static const Curve enter = Curves.easeOutCubic;

  /// Leaving.
  static const Curve exit = Curves.easeInCubic;

  /// Going from one place to another on screen.
  static const Curve move = Curves.easeInOutCubic;

  /// A press or drag released, the tick's pop: a slight overshoot that
  /// settles. Small things only; pages, sheets and cards never bounce.
  static const Curve spring = Cubic(.34, 1.56, .64, 1);

  /// How far a press sinks, by size: an icon button, a button, a row or
  /// card. Windows presses half as deep, because hover leads there.
  static const double pressIcon = .94, pressButton = .96, pressSurface = .98;

  /// A dragged item lifts to this, with the overlay shadow.
  static const double lift = 1.03;

  /// A Windows dialog, or a donut showing for the first time, scales up
  /// from this as it fades in.
  static const double enterScale = .96;

  /// How far things slide when they enter.
  static const double distance = 24;

  /// How far a field moves each way when it shakes.
  static const double shakeDistance = 6;

  /// Lists appearing for the first time: this apart, for at most
  /// [staggerMax] items; the rest arrive together.
  static const stagger = Duration(milliseconds: 30);
  static const staggerMax = 6;

  /// A rolling amount's digits start this far apart, from the right, and all
  /// finish within [long].
  static const digitStagger = Duration(milliseconds: 20);

  /// True when the system setting or Appearance › Reduce motion is on
  /// (app.dart folds the second into the first).
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [duration], or zero when reduced motion is on.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}
