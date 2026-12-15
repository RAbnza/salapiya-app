import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/cue.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';

import 'motion_test.dart' show RecordedCues, harness;

// Motion and sound everywhere (0.9 plan §10, milestone 7): every pattern is
// instant with reduced motion; list rows end in the right place; progress
// lands on its value; charts grow once; hiding amounts never rolls; the
// selection tick respects Vibration and never plays a sound.

/// Rows that change when [set] is called, as a save or a filter would.
class Rows extends StatefulWidget {
  const Rows({super.key, required this.initial});
  final List<String> initial;
  @override
  State<Rows> createState() => RowsState();
}

class RowsState extends State<Rows> {
  late List<String> rows = widget.initial;
  void set(List<String> next, {bool mine = true}) {
    if (mine) MyChange.mark();
    setState(() => rows = next);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 300,
    child: ListGroup(
      animate: true,
      children: [
        for (final r in rows)
          SizedBox(key: ValueKey(r), height: 40, child: Text(r)),
      ],
    ),
  );
}

/// A value that changes when [set] is called.
class Holder<T> extends StatefulWidget {
  const Holder({super.key, required this.initial, required this.build});
  final T initial;
  final Widget Function(T value) build;
  @override
  State<Holder<T>> createState() => HolderState<T>();
}

class HolderState<T> extends State<Holder<T>> {
  late T value = widget.initial;
  void set(T next) => setState(() => value = next);
  @override
  Widget build(BuildContext context) => widget.build(value);
}

/// Counts how often its state is made, so a test can tell a widget that
/// was built again from one that kept its state.
class Built extends StatefulWidget {
  const Built(this.label, {super.key});
  final String label;
  static int made = 0;
  @override
  State<Built> createState() => _BuiltState();
}

class _BuiltState extends State<Built> {
  @override
  void initState() {
    super.initState();
    Built.made++;
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 40, child: Text(widget.label));
}

/// Whether some row is part-way grown or shrunk.
bool moving(WidgetTester tester) => tester
    .widgetList<Align>(find.byType(Align))
    .any((a) => a.heightFactor != null && a.heightFactor! < 1);

double opacityOf(WidgetTester tester, Finder of) => tester
    .widget<FadeTransition>(
      find.ancestor(of: of, matching: find.byType(FadeTransition)).first,
    )
    .opacity
    .value;

void main() {
  late RecordedCues cues;
  setUp(() {
    cues = RecordedCues();
    Cue.output = cues;
    MyChange.reset();
    ChartGrowth.reset();
  });
  tearDown(() => Cue.output = SystemCueOutput());

  group('Pages', () {
    Future<void> push(WidgetTester tester, {required bool reduced}) async {
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => AppButton(
              'Open',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('The page')),
                ),
              ),
            ),
          ),
          reduced: reduced,
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(Motion.quick);
    }

    testWidgets('a phone page slides in from the end edge', (tester) async {
      await push(tester, reduced: false);
      expect(tester.getTopLeft(find.byType(Scaffold).last).dx, greaterThan(0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(Scaffold).last).dx, 0);
    });

    testWidgets('with reduced motion the page is in place at once', (
      tester,
    ) async {
      await push(tester, reduced: true);
      expect(tester.getTopLeft(find.byType(Scaffold).last).dx, 0);
    });
  });

  group('Dialogs', () {
    Future<void> open(
      WidgetTester tester, {
      required bool reduced,
      TargetPlatform platform = TargetPlatform.windows,
    }) async {
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => AppButton(
              'Open',
              onPressed: () => showAppDialog<void>(
                context,
                title: 'A dialog',
                body: const Text('Inside'),
                primary: null,
              ),
            ),
          ),
          reduced: reduced,
          platform: platform,
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(Motion.quick);
    }

    double? scale(WidgetTester tester) {
      final t = find.ancestor(
        of: find.byType(Dialog),
        matching: find.byType(Transform),
      );
      if (t.evaluate().isEmpty) return null;
      return tester.widget<Transform>(t.first).transform.entry(0, 0);
    }

    testWidgets('a Windows dialog scales up from 96%', (tester) async {
      await open(tester, reduced: false);
      expect(scale(tester), allOf(greaterThan(Motion.enterScale), lessThan(1)));
      await tester.pumpAndSettle();
      expect(find.text('Inside'), findsOneWidget);
      expect(scale(tester), 1);
    });

    testWidgets('its content is made once, opening and closing', (
      tester,
    ) async {
      Built.made = 0;
      for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
        await tester.pumpWidget(
          harness(
            Builder(
              builder: (context) => AppButton(
                'Open',
                onPressed: () => showAppDialog<void>(
                  context,
                  title: 'A dialog',
                  body: const Built('Inside'),
                  primary: null,
                ),
              ),
            ),
            platform: platform,
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.text('Inside'))).pop();
        for (var i = 0; i < 4; i++) {
          await tester.pump(Motion.quick ~/ 2);
        }
        await tester.pumpAndSettle();
        expect(find.text('Inside'), findsNothing);
      }
      expect(Built.made, 2);
    });

    testWidgets('with reduced motion it shows whole at once', (tester) async {
      await open(tester, reduced: true);
      expect(find.text('Inside'), findsOneWidget);
      expect(scale(tester), isNull);
    });
  });

  group('Tabs', () {
    Widget tabs(
      int index, {
      required bool reduced,
      TargetPlatform platform = TargetPlatform.windows,
    }) => harness(
      SizedBox(
        width: 300,
        height: 100,
        child: TabFade(
          index: index,
          children: const [Built('One'), Built('Two'), Built('Three')],
        ),
      ),
      reduced: reduced,
      platform: platform,
    );

    double shift(WidgetTester tester, [String of = 'Three']) => tester
        .widget<Transform>(
          find
              .ancestor(of: find.text(of), matching: find.byType(Transform))
              .first,
        )
        .transform
        .getTranslation()
        .x;

    // A hidden tab is offstage, as in an IndexedStack.
    bool drawn(WidgetTester tester, String label) =>
        find.text(label).evaluate().isNotEmpty;

    testWidgets('on Windows the new tab fades in over short', (tester) async {
      await tester.pumpWidget(tabs(0, reduced: false));
      await tester.pumpWidget(tabs(1, reduced: false));
      await tester.pump();
      await tester.pump(Motion.short ~/ 2);
      expect(opacityOf(tester, find.text('Two')), lessThan(1));
      expect(shift(tester, 'Two'), 0);
      // The tab I left is gone at once.
      expect(drawn(tester, 'One'), isFalse);
      await tester.pump(Motion.short);
      expect(opacityOf(tester, find.text('Two')), 1);
    });

    testWidgets('a slow frame building the tab doesn’t use up the fade', (
      tester,
    ) async {
      await tester.pumpWidget(tabs(0, reduced: false));
      await tester.pumpWidget(tabs(1, reduced: false));
      // The next frame comes late, as after a heavy build.
      await tester.pump(Motion.short * 2);
      expect(opacityOf(tester, find.text('Two')), lessThan(1));
      await tester.pumpAndSettle();
      expect(opacityOf(tester, find.text('Two')), 1);
    });

    testWidgets('on a phone the two tabs slide together over long', (
      tester,
    ) async {
      const android = TargetPlatform.android;
      Built.made = 0;
      await tester.pumpWidget(tabs(0, reduced: false, platform: android));
      await tester.pumpWidget(tabs(2, reduced: false, platform: android));
      // A slow frame first: the slide hasn't started.
      await tester.pump(Motion.long * 2);
      expect(shift(tester), 300);
      expect(shift(tester, 'One'), 0);
      await tester.pump(Motion.long ~/ 4);
      // The new tab comes from the right; the one I left goes out left,
      // the two a width apart.
      final x = shift(tester);
      expect(x, allOf(greaterThan(0), lessThan(300)));
      expect(shift(tester, 'One'), x - 300);
      expect(drawn(tester, 'One'), isTrue);
      expect(opacityOf(tester, find.text('Three')), 1);
      await tester.pump(Motion.long);
      expect(shift(tester), 0);
      expect(drawn(tester, 'One'), isFalse);
      // Back to an earlier tab: it comes from the left.
      await tester.pumpWidget(tabs(1, reduced: false, platform: android));
      await tester.pump();
      await tester.pump(Motion.long ~/ 4);
      expect(shift(tester, 'Two'), allOf(lessThan(0), greaterThan(-300)));
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(shift(tester, 'Two'), 0);
      // Every tab was made once, and kept.
      expect(Built.made, 3);
    });

    testWidgets('the tab sliding out takes no taps', (tester) async {
      const android = TargetPlatform.android;
      await tester.pumpWidget(tabs(0, reduced: false, platform: android));
      await tester.pumpWidget(tabs(1, reduced: false, platform: android));
      await tester.pump();
      await tester.pump(Motion.long ~/ 4);
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(
                    of: find.text('One'),
                    matching: find.byType(IgnorePointer),
                  )
                  .first,
            )
            .ignoring,
        isTrue,
      );
      await tester.pumpAndSettle();
    });

    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      testWidgets('with reduced motion it shows at once (${platform.name})', (
        tester,
      ) async {
        await tester.pumpWidget(tabs(0, reduced: true, platform: platform));
        await tester.pumpWidget(tabs(1, reduced: true, platform: platform));
        expect(opacityOf(tester, find.text('Two')), 1);
        expect(shift(tester, 'Two'), 0);
        expect(drawn(tester, 'One'), isFalse);
      });
    }
  });

  group('Disclosure', () {
    Widget fold(bool open, {required bool reduced}) => harness(
      SizedBox(
        width: 300,
        child: Reveal(
          open: open,
          child: const SizedBox(height: 120, child: Text('Details')),
        ),
      ),
      reduced: reduced,
    );

    testWidgets('opens by growing, closes quicker', (tester) async {
      await tester.pumpWidget(fold(false, reduced: false));
      expect(find.text('Details'), findsNothing);
      await tester.pumpWidget(fold(true, reduced: false));
      await tester.pump();
      await tester.pump(Motion.medium ~/ 2);
      expect(
        tester.getSize(find.byType(Reveal)).height,
        allOf(greaterThan(0), lessThan(120)),
      );
      await tester.pump(Motion.medium);
      expect(tester.getSize(find.byType(Reveal)).height, 120);
      await tester.pumpWidget(fold(false, reduced: false));
      await tester.pump();
      await tester.pump(Motion.exitOf(Motion.medium) ~/ 2);
      expect(tester.getSize(find.byType(Reveal)).height, lessThan(120));
      await tester.pump(Motion.exitOf(Motion.medium));
      expect(find.text('Details'), findsNothing);
    });

    testWidgets('with reduced motion it opens and closes at once', (
      tester,
    ) async {
      await tester.pumpWidget(fold(false, reduced: true));
      await tester.pumpWidget(fold(true, reduced: true));
      expect(tester.getSize(find.byType(Reveal)).height, 120);
      await tester.pumpWidget(fold(false, reduced: true));
      await tester.pump();
      expect(find.text('Details'), findsNothing);
    });
  });

  group('List insert and remove', () {
    final key = GlobalKey<RowsState>();
    List<String> order(WidgetTester tester) {
      final texts = tester.widgetList<Text>(find.byType(Text)).toList();
      final at = {
        for (final t in texts)
          t.data!: tester.getTopLeft(find.text(t.data!)).dy,
      };
      return at.keys.toList()..sort((a, b) => at[a]!.compareTo(at[b]!));
    }

    testWidgets('an arriving row grows in and ends in its place', (
      tester,
    ) async {
      await tester.pumpWidget(harness(Rows(key: key, initial: ['a', 'c'])));
      key.currentState!.set(['a', 'b', 'c']);
      await tester.pump();
      await tester.pump(Motion.medium ~/ 2);
      expect(moving(tester), isTrue);
      await tester.pump(Motion.medium);
      expect(moving(tester), isFalse);
      expect(order(tester), ['a', 'b', 'c']);
      expect(tester.getSize(find.byType(Rows)).height, greaterThan(120));
    });

    testWidgets('an arriving row keeps its state as it lands', (tester) async {
      Built.made = 0;
      final holder = GlobalKey<HolderState<List<String>>>();
      await tester.pumpWidget(
        harness(
          SizedBox(
            width: 300,
            child: Holder<List<String>>(
              key: holder,
              initial: const ['a'],
              build: (rows) => ListGroup(
                animate: true,
                children: [for (final r in rows) Built(r, key: ValueKey(r))],
              ),
            ),
          ),
        ),
      );
      MyChange.mark();
      holder.currentState!.set(const ['a', 'b']);
      await tester.pump();
      await tester.pump(Motion.medium ~/ 2);
      expect(moving(tester), isTrue);
      await tester.pump(Motion.medium);
      await tester.pump();
      expect(moving(tester), isFalse);
      expect(Built.made, 2);
    });

    testWidgets('a leaving row shrinks out, takes no taps, then goes', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(Rows(key: key, initial: ['a', 'b', 'c'])),
      );
      key.currentState!.set(['a', 'c']);
      await tester.pump();
      await tester.pump(Motion.quick);
      expect(find.text('b'), findsOneWidget);
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(
                    of: find.text('b'),
                    matching: find.byType(IgnorePointer),
                  )
                  .first,
            )
            .ignoring,
        isTrue,
      );
      await tester.pump(Motion.medium);
      expect(find.text('b'), findsNothing);
      expect(order(tester), ['a', 'c']);
      expect(moving(tester), isFalse);
    });

    testWidgets('a change that isn’t mine swaps at once', (tester) async {
      await tester.pumpWidget(
        harness(Rows(key: key, initial: ['a', 'b', 'c'])),
      );
      key.currentState!.set(['c', 'd'], mine: false);
      await tester.pump();
      expect(find.text('a'), findsNothing);
      expect(find.text('b'), findsNothing);
      expect(moving(tester), isFalse);
      expect(order(tester), ['c', 'd']);
    });

    testWidgets('more than six rows changing swaps', (tester) async {
      await tester.pumpWidget(harness(Rows(key: key, initial: ['a'])));
      key.currentState!.set(['a', for (var i = 0; i < 7; i++) 'n$i']);
      await tester.pump();
      await tester.pump(Motion.quick);
      expect(moving(tester), isFalse);
    });

    testWidgets('with reduced motion rows swap at once', (tester) async {
      await tester.pumpWidget(
        harness(Rows(key: key, initial: ['a', 'b']), reduced: true),
      );
      key.currentState!.set(['a', 'c']);
      await tester.pump();
      expect(find.text('b'), findsNothing);
      expect(moving(tester), isFalse);
      expect(order(tester), ['a', 'c']);
    });
  });

  group('Progress', () {
    double fill(WidgetTester tester) =>
        tester.widget<ProgressFill>(find.byType(ProgressFill)).fraction;

    Widget bar(GlobalKey<HolderState<double>> key, {required bool reduced}) =>
        harness(
          SizedBox(
            width: 200,
            child: Holder<double>(
              key: key,
              initial: .25,
              build: (v) => SlimBar(fraction: v),
            ),
          ),
          reduced: reduced,
        );

    testWidgets('a bar starts at its value and lands on the new one', (
      tester,
    ) async {
      final key = GlobalKey<HolderState<double>>();
      await tester.pumpWidget(bar(key, reduced: false));
      expect(fill(tester), .25);
      key.currentState!.set(.75);
      await tester.pump();
      await tester.pump(Motion.long ~/ 2);
      expect(fill(tester), allOf(greaterThan(.25), lessThan(.75)));
      await tester.pump(Motion.long);
      expect(fill(tester), .75);
    });

    testWidgets('with reduced motion it jumps', (tester) async {
      final key = GlobalKey<HolderState<double>>();
      await tester.pumpWidget(bar(key, reduced: true));
      key.currentState!.set(.75);
      await tester.pump();
      expect(fill(tester), .75);
    });

    testWidgets('a step bar fills its new step, then rests as boxes', (
      tester,
    ) async {
      final key = GlobalKey<HolderState<int>>();
      await tester.pumpWidget(
        harness(
          SizedBox(
            width: 200,
            child: Holder<int>(
              key: key,
              initial: 2,
              build: (v) => SegmentBar(done: v, total: 5),
            ),
          ),
        ),
      );
      expect(find.byType(ProgressFill), findsNothing);
      key.currentState!.set(3);
      await tester.pump();
      await tester.pump(Motion.long ~/ 2);
      expect(find.byType(ProgressFill), findsOneWidget);
      await tester.pump(Motion.long);
      expect(find.byType(ProgressFill), findsNothing);
    });
  });

  group('Charts', () {
    final frames = <ChartFrame>[];
    Widget chart({bool reduced = false, int shape = 3, Key? key}) => harness(
      SizedBox(
        width: 300,
        height: 100,
        child: ChartMotion(
          key: key,
          id: 'test-chart',
          shape: shape,
          builder: (context, frame) {
            frames.add(frame);
            return const SizedBox.expand();
          },
        ),
      ),
      reduced: reduced,
    );
    setUp(frames.clear);

    testWidgets('grows once, then not on a rebuild or a revisit', (
      tester,
    ) async {
      await tester.pumpWidget(chart());
      expect(frames.first.grown, isFalse);
      await tester.pump();
      expect(frames.last.grown, isTrue);
      expect(frames.last.duration, Motion.long);
      expect(frames.last.curve, Motion.enter);
      expect(ChartGrowth.seen('test-chart'), isTrue);
      // Gone and back (a tab revisited, a section rebuilt): no growing.
      await tester.pumpWidget(const SizedBox.shrink());
      frames.clear();
      await tester.pumpWidget(chart(key: UniqueKey()));
      expect(frames.every((f) => f.grown), isTrue);
    });

    testWidgets('a data change moves; a change of shape swaps', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pump();
      await tester.pumpWidget(chart());
      expect(frames.last.duration, Motion.long);
      expect(frames.last.curve, Motion.move);
      await tester.pumpWidget(chart(shape: 7));
      expect(frames.last.duration, Duration.zero);
    });

    testWidgets('with reduced motion it never grows or moves', (tester) async {
      await tester.pumpWidget(chart(reduced: true));
      expect(frames.every((f) => f.grown), isTrue);
      await tester.pumpWidget(chart(reduced: true));
      expect(frames.last.duration, Duration.zero);
    });
  });

  group('Hide amounts', () {
    Widget amount(String text, {bool reduced = false}) => harness(
      MoneyAmount(
        text,
        size: MoneySize.card,
        textAlign: TextAlign.start,
        roll: true,
      ),
      reduced: reduced,
    );

    testWidgets('hiding cross-fades and never rolls', (tester) async {
      await tester.pumpWidget(amount('₱1,250.00'));
      MyChange.mark();
      await tester.pumpWidget(amount(HideFade.hidden));
      await tester.pump(Motion.quick);
      expect(
        find.byType(CustomPaint).evaluate().where((e) {
          return e.findAncestorWidgetOfExactType<RollingAmount>() != null;
        }),
        isEmpty,
      );
      expect(opacityOf(tester, find.text(HideFade.hidden)), lessThan(1));
      await tester.pump(Motion.short);
      expect(find.text(HideFade.hidden), findsOneWidget);
      expect(find.text('₱1,250.00'), findsNothing);
      // And back.
      await tester.pumpWidget(amount('₱1,250.00'));
      await tester.pump(Motion.short * 2);
      expect(find.text(HideFade.hidden), findsNothing);
      expect(find.text('₱1,250.00'), findsOneWidget);
    });

    testWidgets('with reduced motion it swaps at once', (tester) async {
      await tester.pumpWidget(amount('₱1,250.00', reduced: true));
      await tester.pumpWidget(amount(HideFade.hidden, reduced: true));
      expect(find.text('₱1,250.00'), findsNothing);
      expect(find.text(HideFade.hidden), findsOneWidget);
    });
  });

  group('Selection tick', () {
    Future<void> flip(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.android,
      bool vibration = true,
    }) async {
      var value = false;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, set) => AppSwitch(
              value: value,
              label: 'A switch',
              onChanged: (v) => set(() => value = v),
            ),
          ),
          platform: platform,
          vibration: vibration,
        ),
      );
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(value, isTrue);
    }

    testWidgets('a toggle ticks on Android, with no sound', (tester) async {
      await flip(tester);
      expect(cues.haptics, [CueHaptic.selection]);
      expect(cues.played, isEmpty);
    });

    testWidgets('Vibration off: no tick', (tester) async {
      await flip(tester, vibration: false);
      expect(cues.haptics, isEmpty);
    });

    testWidgets('Windows: nothing', (tester) async {
      await flip(tester, platform: TargetPlatform.windows);
      expect(cues.haptics, isEmpty);
      expect(cues.played, isEmpty);
    });

    testWidgets('a tab tap ticks only when the tab changes', (tester) async {
      var tab = 0;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, set) => AppTabs<int>(
              tabs: const [(0, 'One'), (1, 'Two')],
              selected: tab,
              onSelected: (v) => set(() => tab = v),
            ),
          ),
        ),
      );
      await tester.tap(find.text('One'));
      await tester.pump();
      expect(cues.haptics, isEmpty);
      await tester.tap(find.text('Two'));
      await tester.pump();
      expect(tab, 1);
      expect(cues.haptics, [CueHaptic.selection]);
    });
  });

  group('Cues with Sounds off', () {
    testWidgets('soft down and paid off play no sound', (tester) async {
      await tester.pumpWidget(
        harness(const Text('Here'), sounds: false, vibration: false),
      );
      final context = tester.element(find.text('Here'));
      Cue.softDown(context);
      Cue.paidOff(context);
      Cue.selection(context);
      await tester.pump(Motion.short);
      expect(cues.played, isEmpty);
      expect(cues.haptics, isEmpty);
    });
  });
}
