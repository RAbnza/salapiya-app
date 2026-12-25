import 'dart:async';
import 'dart:ui' as ui;
import 'dart:ui' show SemanticsAction;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/component_gallery.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';

const info = 'Each payment you log is matched to the earliest unpaid due date.';

Widget harness(
  Widget child, {
  TargetPlatform platform = TargetPlatform.windows,
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  theme: SalapiyaTheme.build(brightness, platform: platform),
  home: Scaffold(
    body: Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: SizedBox(width: Space.formMaxWidth / 2, child: child),
      ),
    ),
  ),
);

const field = HelpTextField(
  label: 'Statement date',
  helper: "The date on your lender's statement.",
  info: info,
);

Finder get infoControl => find.byType(InfoControl);

bool ringShown(WidgetTester tester) => tester
    .widget<FocusRing>(
      find.descendant(of: infoControl, matching: find.byType(FocusRing)),
    )
    .visible;

bool infoFocused() =>
    FocusManager.instance.primaryFocus?.debugLabel == 'InfoControl';

void main() {
  group('SwipeTabs', () {
    const tabs = ['One', 'Two', 'Three'];
    const bodyKey = ValueKey('swipe-body');
    Finder body() => find.byKey(bodyKey);

    Future<ValueNotifier<String>> pumpSwipe(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.android,
      bool reduced = false,
      Widget Function(String tab)? content,
    }) async {
      final selected = ValueNotifier(tabs.first);
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: ValueListenableBuilder<String>(
                valueListenable: selected,
                builder: (context, tab, _) => SwipeTabs<String>(
                  tabs: tabs,
                  selected: tab,
                  onSelected: (t) => selected.value = t,
                  child: SizedBox(
                    key: bodyKey,
                    height: Space.xxxl * 4,
                    child: content?.call(tab) ?? Text(tab),
                  ),
                ),
              ),
            ),
          ),
          platform: platform,
        ),
      );
      return selected;
    }

    Future<void> fling(WidgetTester tester, Finder at, double dx) async {
      await tester.fling(at, Offset(dx, 0), SwipeTabs.flingVelocity * 2);
      await tester.pumpAndSettle();
    }

    testWidgets('a fling moves one tab either way and stops at the ends', (
      tester,
    ) async {
      final selected = await pumpSwipe(tester);
      final home = tester.getTopLeft(body());
      await fling(tester, body(), -Space.xxxl * 2);
      expect(selected.value, 'Two');
      await fling(tester, body(), -Space.xxxl * 2);
      expect(selected.value, 'Three');
      await fling(tester, body(), -Space.xxxl * 2);
      expect(selected.value, 'Three');
      // Back where it was after giving a little at the end.
      expect(tester.getTopLeft(body()), home);
      for (final expected in ['Two', 'One', 'One']) {
        await fling(tester, body(), Space.xxxl * 2);
        expect(selected.value, expected);
      }
      expect(tester.getTopLeft(body()), home);
    });

    testWidgets('a tap on the row slides the new view in from its side', (
      tester,
    ) async {
      final selected = await pumpSwipe(tester);
      final home = tester.getTopLeft(body()).dx;
      double x(String tab) => tester.getTopLeft(find.text(tab)).dx;
      // Forward: in from the right, and the view I left goes out left,
      // the two moving together.
      selected.value = 'Three';
      // It starts after the frame that builds it.
      await tester.pump();
      await tester.pump();
      await tester.pump(Motion.long ~/ 4);
      expect(x('Three'), greaterThan(home));
      expect(x('One'), lessThan(home));
      final gap = x('Three') - x('One');
      await tester.pump(Motion.long ~/ 4);
      expect(x('Three') - x('One'), moreOrLessEquals(gap));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(body()).dx, home);
      expect(find.text('One'), findsNothing);
      // Back: in from the left, the view I left going out right.
      selected.value = 'One';
      // It starts after the frame that builds it.
      await tester.pump();
      await tester.pump();
      await tester.pump(Motion.long ~/ 4);
      expect(x('One'), lessThan(home));
      expect(x('Three'), greaterThan(home));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(body()).dx, home);
      expect(find.text('Three'), findsNothing);
    });

    testWidgets('the view sliding out keeps its state and takes no taps', (
      tester,
    ) async {
      var made = 0, taps = 0;
      final selected = await pumpSwipe(
        tester,
        content: (tab) => GestureDetector(
          onTap: () => taps++,
          child: _Counted(tab, onMade: () => made++),
        ),
      );
      expect(made, 1);
      selected.value = 'Two';
      await tester.pump();
      // Before the slide starts, the view leaving is still where it was.
      await tester.tapAt(tester.getCenter(find.text('One')));
      expect(taps, 0);
      await tester.pump(Motion.long ~/ 4);
      // One was moved out, not built again; Two was built once.
      expect(made, 2);
      await tester.pumpAndSettle();
      expect(made, 2);
    });

    testWidgets('a scroll during the slide still lets the view leaving go', (
      tester,
    ) async {
      // As a section: the page scrolls, the tabs inside it; One is taller.
      final selected = ValueNotifier(tabs.first);
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        harness(
          SizedBox(
            height: Space.xxxl * 6,
            child: SingleChildScrollView(
              child: ValueListenableBuilder<String>(
                valueListenable: selected,
                builder: (context, tab, _) => SwipeTabs<String>(
                  tabs: tabs,
                  selected: tab,
                  onSelected: (t) => selected.value = t,
                  child: SizedBox(
                    key: ValueKey('tab-$tab'),
                    height: Space.xxxl * (tab == 'One' ? 12 : 2),
                    child: Text(tab),
                  ),
                ),
              ),
            ),
          ),
          platform: TargetPlatform.android,
        ),
      );
      selected.value = 'Two';
      await tester.pump();
      await tester.pump();
      await tester.pump(Motion.long ~/ 4);
      expect(find.text('One'), findsOneWidget);
      // A scroll that starts mid-slide wins over the swipe, which springs
      // the view back; the one leaving goes with it, or it kept the page at
      // its height (Releasing 0.9: empty space under a shorter tab).
      await tester.dragFrom(
        tester.getTopLeft(find.byType(SwipeTabs<String>)) +
            const Offset(Space.md, Space.md),
        const Offset(0, -Space.xxxl),
      );
      await tester.pumpAndSettle();
      expect(find.text('One'), findsNothing);
      expect(
        tester.getSize(find.byType(SwipeTabs<String>)).height,
        Space.xxxl * 2,
      );
    });

    testWidgets('a slow frame building the tab doesn’t use up the slide', (
      tester,
    ) async {
      final selected = await pumpSwipe(tester);
      final home = tester.getTopLeft(body()).dx;
      selected.value = 'Two';
      await tester.pump();
      // The next frame comes late, as after a heavy build: the slide is
      // still to come, then plays.
      await tester.pump(Motion.long * 2);
      expect(tester.getTopLeft(find.text('Two')).dx, greaterThan(home));
      expect(tester.getTopLeft(find.text('One')).dx, home);
      await tester.pump(Motion.long ~/ 4);
      final mid = tester.getTopLeft(find.text('Two')).dx;
      expect(mid, greaterThan(home));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(body()).dx, home);
    });

    for (final (name, platform, reduced) in [
      ('with reduced motion', TargetPlatform.android, true),
      ('on Windows', TargetPlatform.windows, false),
    ]) {
      testWidgets('a tap on the row just changes $name', (tester) async {
        final selected = await pumpSwipe(
          tester,
          platform: platform,
          reduced: reduced,
        );
        final home = tester.getTopLeft(body()).dx;
        selected.value = 'Two';
        await tester.pump();
        expect(tester.getTopLeft(body()).dx, home);
        expect(tester.binding.hasScheduledFrame, isFalse);
      });
    }

    testWidgets('a slow drag counts only past a third of the width', (
      tester,
    ) async {
      final selected = await pumpSwipe(tester);
      final home = tester.getTopLeft(body());
      final third = tester.getSize(body()).width / 3;
      await tester.timedDrag(
        body(),
        Offset(-third + Space.lg, 0),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(selected.value, 'One');
      expect(tester.getTopLeft(body()), home);
      await tester.timedDrag(
        body(),
        Offset(-third - Space.xxl, 0),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(selected.value, 'Two');
      expect(tester.getTopLeft(body()), home);
    });

    testWidgets('the content follows the finger and gives little at an end', (
      tester,
    ) async {
      await pumpSwipe(tester);
      final home = tester.getTopLeft(body()).dx;
      final gesture = await tester.startGesture(tester.getCenter(body()));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-Space.md, 0));
        await tester.pump();
      }
      expect(tester.getTopLeft(body()).dx, lessThan(home - Space.xxxl));
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(Space.md, 0));
        await tester.pump();
      }
      // Past the first tab: resisted, and never more than edgeTravel.
      final past = tester.getTopLeft(body()).dx - home;
      expect(past, greaterThan(0));
      expect(past, lessThanOrEqualTo(SwipeTabs.edgeTravel));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(body()).dx, home);
    });

    testWidgets(
      'an inner sideways scroller and a NoTabSwipe keep their drags',
      (tester) async {
        var panned = 0;
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        final selected = await pumpSwipe(
          tester,
          content: (_) => Column(
            children: [
              SizedBox(
                key: const ValueKey('swipe-scroller'),
                height: Space.xxxl,
                child: SingleChildScrollView(
                  controller: scroll,
                  scrollDirection: Axis.horizontal,
                  child: const SizedBox(width: Space.formMaxWidth * 2),
                ),
              ),
              // fl_chart's pan needs a longer drag than the swipe does.
              NoTabSwipe(
                child: GestureDetector(
                  key: const ValueKey('swipe-chart'),
                  // Hit like fl_chart's render box, which hits itself.
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (_) => panned++,
                  child: const SizedBox(height: Space.xxxl, width: 1e6),
                ),
              ),
              SizedBox(
                key: const ValueKey('swipe-open'),
                height: Space.xxxl,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (_) {},
                ),
              ),
            ],
          ),
        );
        await fling(tester, find.byKey(const ValueKey('swipe-scroller')), -100);
        expect(selected.value, 'One');
        expect(scroll.offset, greaterThan(0));
        await fling(tester, find.byKey(const ValueKey('swipe-chart')), -100);
        expect(selected.value, 'One');
        expect(panned, greaterThan(0));
        // The same pan without NoTabSwipe loses to the swipe.
        await fling(tester, find.byKey(const ValueKey('swipe-open')), -100);
        expect(selected.value, 'Two');
      },
    );

    testWidgets('reduced motion changes the tab without moving anything', (
      tester,
    ) async {
      final selected = await pumpSwipe(tester, reduced: true);
      final home = tester.getTopLeft(body());
      final gesture = await tester.startGesture(tester.getCenter(body()));
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(-Space.md, 0));
        await tester.pump();
      }
      expect(tester.getTopLeft(body()), home);
      await gesture.up();
      await tester.pump();
      await fling(tester, body(), -Space.xxxl * 2);
      expect(selected.value, 'Two');
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.getTopLeft(body()), home);
    });

    testWidgets('under a SwipeArea, the empty space below swipes too', (
      tester,
    ) async {
      final selected = ValueNotifier(tabs.first);
      addTearDown(selected.dispose);
      var panned = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: SalapiyaTheme.build(
            Brightness.light,
            platform: TargetPlatform.android,
          ),
          home: Scaffold(
            // Filled, as the shell's sections are.
            body: SizedBox.expand(
              child: SwipeArea(
                child: SingleChildScrollView(
                  child: ValueListenableBuilder<String>(
                    valueListenable: selected,
                    builder: (context, tab, _) => SwipeTabs<String>(
                      tabs: tabs,
                      selected: tab,
                      onSelected: (t) => selected.value = t,
                      child: Column(
                        children: [
                          SizedBox(height: Space.xxxl, child: Text(tab)),
                          NoTabSwipe(
                            child: GestureDetector(
                              key: const ValueKey('swipe-chart'),
                              behavior: HitTestBehavior.opaque,
                              onPanUpdate: (_) => panned++,
                              child: const SizedBox(
                                height: Space.xxxl,
                                width: double.infinity,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // Well below the content, which is two rows tall.
      final empty =
          tester.getCenter(find.byType(Scaffold)) +
          const Offset(0, Space.xxxl * 2);
      await tester.flingFrom(empty, const Offset(-100, 0), 1200);
      await tester.pumpAndSettle();
      expect(selected.value, 'Two');
      await tester.flingFrom(empty, const Offset(100, 0), 1200);
      await tester.pumpAndSettle();
      expect(selected.value, 'One');
      // A NoTabSwipe still keeps its drags under an area.
      await fling(tester, find.byKey(const ValueKey('swipe-chart')), -100);
      expect(selected.value, 'One');
      expect(panned, greaterThan(0));
    });

    testWidgets('a filter swipes over its own area; the rest of the tab '
        'still changes tab', (tester) async {
      final tab = ValueNotifier('One');
      final filter = ValueNotifier('All');
      addTearDown(tab.dispose);
      addTearDown(filter.dispose);
      await tester.pumpWidget(
        harness(
          SwipeArea(
            child: AnimatedBuilder(
              animation: Listenable.merge([tab, filter]),
              builder: (context, _) => SwipeTabs<String>(
                tabs: tabs,
                selected: tab.value,
                onSelected: (t) => tab.value = t,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(
                      key: ValueKey('outside'),
                      height: Space.xxxl * 3,
                    ),
                    SwipeChoices<String>(
                      choices: const ['All', 'In', 'Out'],
                      selected: filter.value,
                      onSelected: (f) => filter.value = f,
                      child: const SizedBox(
                        key: ValueKey('filtered'),
                        height: Space.xxxl * 3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          platform: TargetPlatform.android,
        ),
      );
      await fling(
        tester,
        find.byKey(const ValueKey('filtered')),
        -Space.xxxl * 2,
      );
      expect((tab.value, filter.value), ('One', 'In'));
      await fling(
        tester,
        find.byKey(const ValueKey('outside')),
        -Space.xxxl * 2,
      );
      expect((tab.value, filter.value), ('Two', 'In'));
      await fling(
        tester,
        find.byKey(const ValueKey('filtered')),
        Space.xxxl * 2,
      );
      expect((tab.value, filter.value), ('Two', 'All'));
    });

    testWidgets('Windows keeps the tab row for choosing', (tester) async {
      final selected = await pumpSwipe(
        tester,
        platform: TargetPlatform.windows,
      );
      await fling(tester, body(), -Space.xxxl * 2);
      expect(selected.value, 'One');
    });
  });

  group('Tabs', () {
    const five = ['One', 'Two', 'Three', 'Four', 'Five'];

    Future<ValueNotifier<String>> pumpTabs(
      WidgetTester tester, {
      List<String> tabs = five,
      TargetPlatform platform = TargetPlatform.android,
    }) async {
      final selected = ValueNotifier(tabs.first);
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(Brightness.light, platform: platform),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ValueListenableBuilder<String>(
                valueListenable: selected,
                builder: (context, tab, _) => AppTabs<String>(
                  tabs: [for (final t in tabs) (t, t)],
                  selected: tab,
                  onSelected: (t) => selected.value = t,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return selected;
    }

    // A phone's tabs are pills in one scrolling line (24 November); there's
    // no More.
    testWidgets('a phone shows every tab as a pill, 48 tall to touch', (
      tester,
    ) async {
      await pumpTabs(tester);
      for (final tab in five) {
        expect(find.byKey(ValueKey(tab)), findsOneWidget);
      }
      expect(find.text('More'), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('One'))).height,
        greaterThanOrEqualTo(Space.target),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('One'))),
        isSemantics(label: 'One', isSelected: true, isButton: true),
      );
    });

    testWidgets('a tab out of view is reached by scrolling, and the open '
        'one is brought into view', (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const many = [...five, 'Six', 'Seven', 'Eight'];
      final selected = await pumpTabs(tester, tabs: many);
      final last = find.byKey(const ValueKey('Eight'));
      expect(tester.getTopLeft(last).dx, greaterThan(320));
      selected.value = 'Eight';
      await tester.pumpAndSettle();
      expect(tester.getTopRight(last).dx, lessThanOrEqualTo(320));
      await tester.tap(find.byKey(const ValueKey('Eight')));
      expect(selected.value, 'Eight');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Windows shows every tab', (tester) async {
      await pumpTabs(tester, platform: TargetPlatform.windows);
      for (final tab in five) {
        expect(find.byKey(ValueKey(tab)), findsOneWidget);
      }
      expect(find.text('More'), findsNothing);
    });

    /// A date row, then the tab row over content taller than the screen.
    Future<(ValueNotifier<String>, ScrollController)> pumpPinned(
      WidgetTester tester,
      TargetPlatform platform,
    ) async {
      final selected = ValueNotifier('One');
      final scroll = ScrollController();
      addTearDown(selected.dispose);
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(Brightness.light, platform: platform),
          home: Scaffold(
            body: SingleChildScrollView(
              key: const ValueKey('page'),
              controller: scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: Space.xxxl, child: Text('Date row')),
                  ValueListenableBuilder<String>(
                    valueListenable: selected,
                    builder: (context, tab, _) => PinnedTabs(
                      tabs: AppTabs<String>(
                        key: const ValueKey('row'),
                        tabs: const [('One', 'One'), ('Two', 'Two')],
                        selected: tab,
                        onSelected: (t) => selected.value = t,
                      ),
                      gap: Space.lg,
                      child: const Column(
                        key: ValueKey('content'),
                        children: [
                          SizedBox(height: Space.xxxl * 20),
                          SizedBox(
                            key: ValueKey('far'),
                            height: Space.xxxl,
                            width: Space.xxxl,
                          ),
                          SizedBox(height: Space.xxxl * 9),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return (selected, scroll);
    }

    testWidgets('on a phone the row stays at the top once scrolled past, '
        'and still takes taps', (tester) async {
      final (selected, scroll) = await pumpPinned(
        tester,
        TargetPlatform.android,
      );
      final page = tester.getRect(find.byKey(const ValueKey('page')));
      final row = find.byKey(const ValueKey('row'));
      // Under the date row to begin with, the content a gap below it.
      expect(tester.getRect(row).top, page.top + Space.xxxl);
      expect(
        tester.getRect(find.byKey(const ValueKey('content'))).top,
        tester.getRect(row).bottom + Space.lg,
      );

      // Not past it yet: it moves with the page.
      scroll.jumpTo(Space.xxl);
      await tester.pump();
      expect(tester.getRect(row).top, page.top + Space.xxxl - Space.xxl);

      scroll.jumpTo(Space.xxxl * 6);
      await tester.pump();
      expect(tester.getRect(row).top, page.top);
      // The content went on under it.
      expect(
        tester.getRect(find.byKey(const ValueKey('content'))).top,
        lessThan(page.top),
      );
      await tester.tap(find.byKey(const ValueKey('Two')));
      await tester.pump();
      expect(selected.value, 'Two');

      // Back at the top it's where it was laid out.
      scroll.jumpTo(0);
      await tester.pump();
      expect(tester.getRect(row).top, page.top + Space.xxxl);
    });

    testWidgets('what’s brought into view stops under the pinned row', (
      tester,
    ) async {
      final (_, scroll) = await pumpPinned(tester, TargetPlatform.android);
      final row = find.byKey(const ValueKey('row'));
      final far = find.byKey(const ValueKey('far'));
      // From above it and from below it, as focus moving either way does.
      for (final from in [0.0, scroll.position.maxScrollExtent]) {
        scroll.jumpTo(from);
        await tester.pump();
        tester.renderObject(far).showOnScreen();
        await tester.pump();
        expect(
          tester.getRect(far).top,
          greaterThanOrEqualTo(tester.getRect(row).bottom),
          reason: 'from $from',
        );
        expect(
          tester.getRect(far).bottom,
          lessThanOrEqualTo(
            tester.getRect(find.byKey(const ValueKey('page'))).bottom,
          ),
        );
      }
    });

    testWidgets('on Windows the row scrolls with the page', (tester) async {
      final (_, scroll) = await pumpPinned(tester, TargetPlatform.windows);
      final page = tester.getRect(find.byKey(const ValueKey('page')));
      scroll.jumpTo(Space.xxxl * 6);
      await tester.pump();
      expect(
        tester.getRect(find.byKey(const ValueKey('row'))).top,
        page.top + Space.xxxl - Space.xxxl * 6,
      );
    });
  });

  group('a narrow row', () {
    Future<void> show(
      WidgetTester tester,
      Widget? trailing, {
      Widget? pill,
      double width = 300,
      double scale = 1,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(
            Brightness.light,
            platform: TargetPlatform.android,
          ),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  // As in a list: the row takes the height it needs.
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdaptiveRow(
                        title: 'Rent',
                        subtitle: 'Due Fri, 30 Oct',
                        trailing: trailing,
                        pill: pill,
                        onTap: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a pill with no amount sits in the row’s middle, beside '
        'the text', (tester) async {
      // Picked 24 November: level with the chevron, not on the title's line.
      await show(tester, const StatusPill.overdue());
      final title = tester.getRect(find.text('Rent'));
      final details = tester.getRect(find.text('Due Fri, 30 Oct'));
      final pill = tester.getRect(find.byType(StatusPill));
      expect(pill.left, greaterThan(title.right - Space.xxs));
      expect(
        pill.center.dy,
        moreOrLessEquals((title.top + details.bottom) / 2, epsilon: Space.xs),
      );
      expect(
        tester.getRect(find.byType(Row).first).right,
        greaterThanOrEqualTo(pill.right),
      );
    });

    testWidgets('large text moves the pill under, so the title stays whole', (
      tester,
    ) async {
      await show(tester, const StatusPill.overdue(), scale: 2);
      expect(
        tester.getTopLeft(find.byType(StatusPill)).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.text('Due Fri, 30 Oct')).dy,
        ),
      );
    });

    testWidgets('an amount stays under the text, whole', (tester) async {
      await show(tester, const Text('₱1,234,567.89'));
      expect(
        tester.getTopLeft(find.text('₱1,234,567.89')).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.text('Due Fri, 30 Oct')).dy,
        ),
      );
    });

    testWidgets('with an amount, only the amount moves under', (tester) async {
      const amount = '₱1,000.00';
      await show(tester, const Text(amount), pill: const StatusPill.overdue());
      final details = tester.getRect(find.text('Due Fri, 30 Oct'));
      expect(
        tester.getRect(find.byType(StatusPill)).bottom,
        lessThanOrEqualTo(details.top),
      );
      expect(
        tester.getTopLeft(find.text(amount)).dy,
        greaterThanOrEqualTo(details.bottom),
      );
    });

    testWidgets('a wide row keeps an amount above its pill', (tester) async {
      const amount = '₱1,000.00';
      await show(
        tester,
        const Text(amount),
        pill: const StatusPill.overdue(),
        width: 500,
      );
      final pill = tester.getRect(find.byType(StatusPill));
      final figure = tester.getRect(find.text(amount));
      expect(figure.bottom, lessThanOrEqualTo(pill.top));
      expect(figure.right, moreOrLessEquals(pill.right, epsilon: 0.5));
    });

    testWidgets('a wide row keeps it beside the text, centered', (
      tester,
    ) async {
      await show(tester, const StatusPill.overdue(), width: 500);
      expect(
        tester.getCenter(find.byType(StatusPill)).dy,
        tester.getCenter(find.byType(AdaptiveRow)).dy,
      );
    });
  });

  group('switches', () {
    Future<void> show(
      WidgetTester tester,
      TargetPlatform platform,
      Widget child,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(Brightness.light, platform: platform),
          home: Scaffold(body: Center(child: child)),
        ),
      );
      await tester.pump();
    }

    testWidgets('it sits at the compact scale on both platforms', (
      tester,
    ) async {
      for (final (platform, tall) in const [
        (TargetPlatform.windows, 20.0),
        (TargetPlatform.android, 24.0),
      ]) {
        await show(
          tester,
          platform,
          AppSwitch(key: UniqueKey(), value: true, onChanged: (_) {}),
        );
        // The rect, because a size ignores the scale it's drawn at.
        expect(tester.getRect(find.byType(Switch)).height, tall);
      }
    });

    testWidgets('Android keeps a 48 hit area around it', (tester) async {
      var on = false;
      await show(
        tester,
        TargetPlatform.android,
        AppSwitch(
          key: const ValueKey('s'),
          value: false,
          onChanged: (v) => on = v,
        ),
      );
      final area = tester.getRect(find.byKey(const ValueKey('s')));
      expect(area.height, greaterThanOrEqualTo(Space.target));
      expect(area.width, greaterThanOrEqualTo(Space.target));
      // Just inside the top edge: clear of the switch, inside its target.
      await tester.tapAt(area.topCenter + const Offset(0, 2));
      expect(on, isTrue);
    });

    testWidgets('off when it has nothing to do', (tester) async {
      await show(
        tester,
        TargetPlatform.windows,
        const AppSwitch(value: false, onChanged: null),
      );
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    });

    testWidgets('a row reads as one toggle, for screen readers too', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final platform in const [
        TargetPlatform.windows,
        TargetPlatform.android,
      ]) {
        var taps = 0;
        await show(
          tester,
          platform,
          SizedBox(
            key: UniqueKey(),
            width: 300,
            child: SwitchRow(
              label: 'All day',
              value: false,
              onChanged: (_) => taps++,
            ),
          ),
        );
        final node = tester.getSemantics(find.text('All day'));
        expect(node.flagsCollection.isToggled.toBoolOrNull(), isFalse);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        await tester.tap(find.byType(Switch));
        expect(taps, 1);
      }
      semantics.dispose();
    });

    testWidgets('a card\'s switch doesn\'t push its content down', (
      tester,
    ) async {
      var taps = 0;
      Widget card({Widget? toggle}) => SizedBox(
        width: 360,
        child: OverviewCard(
          title: 'This device',
          toggle: toggle,
          child: const Text('Below'),
        ),
      );
      await show(tester, TargetPlatform.android, card());
      final plain =
          tester.getTopLeft(find.text('Below')).dy -
          tester.getTopLeft(find.text('This device')).dy;

      await show(
        tester,
        TargetPlatform.android,
        card(
          toggle: AppSwitch(
            key: const ValueKey('s'),
            label: 'Reminders',
            value: false,
            onChanged: (_) => taps++,
          ),
        ),
      );
      final title = find.text('This device');
      expect(
        tester.getTopLeft(find.text('Below')).dy - tester.getTopLeft(title).dy,
        plain,
      );
      expect(
        tester.getCenter(find.byType(Switch)).dy,
        moreOrLessEquals(tester.getCenter(title).dy, epsilon: 0.5),
      );

      // The target stays 48 and stays inside the card, so the top of it works.
      final area = tester.getRect(find.byKey(const ValueKey('s')));
      expect(area.height, greaterThanOrEqualTo(Space.target));
      expect(
        tester.getRect(find.byType(OverviewCard)).contains(area.topCenter),
        isTrue,
      );
      await tester.tapAt(area.topCenter + const Offset(0, 1));
      await tester.tapAt(area.bottomCenter - const Offset(0, 1));
      await tester.pump(kDoubleTapTimeout);
      expect(taps, 2);
    });

    testWidgets('on Windows it stays in the header', (tester) async {
      await show(
        tester,
        TargetPlatform.windows,
        SizedBox(
          width: 360,
          child: OverviewCard(
            title: 'This device',
            toggle: AppSwitch(value: false, onChanged: (_) {}),
            child: const Text('Below'),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(OverviewCard),
          matching: find.byType(Stack),
        ),
        findsNothing,
      );
    });

    testWidgets('a switch alone says what it does', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(
        tester,
        TargetPlatform.android,
        AppSwitch(label: 'Quiet hours', value: true, onChanged: (_) {}),
      );
      expect(find.bySemanticsLabel('Quiet hours'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Info control', () {
    // Windows starts in traditional (pointer and keyboard) highlight mode;
    // the test binding starts in touch mode.
    void desktopHighlights() {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
    }

    testWidgets('Windows: hover shows the help and leaving hides it', (
      tester,
    ) async {
      desktopHighlights();
      await tester.pumpWidget(harness(field));
      expect(find.text(info), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(infoControl));
      await tester.pumpAndSettle();
      expect(find.text(info), findsOneWidget);
      await mouse.moveTo(const Offset(1, 1));
      await tester.pumpAndSettle();
      expect(find.text(info), findsNothing);
    });

    testWidgets('Windows: keyboard focus shows the help', (tester) async {
      desktopHighlights();
      await tester.pumpWidget(harness(field));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.text(info), findsOneWidget);
      expect(ringShown(tester), isTrue, reason: 'keyboard focus shows a ring');
    });

    testWidgets('Windows: a click pins it; Esc and a click outside close it', (
      tester,
    ) async {
      desktopHighlights();
      await tester.pumpWidget(harness(field));
      Future<void> click(Finder f) async {
        await tester.tap(f, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
      }

      await click(infoControl);
      expect(find.text(info), findsOneWidget);
      expect(ringShown(tester), isFalse, reason: 'no ring after a click');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(info), findsNothing);
      expect(infoFocused(), isFalse);
      // A second click closes it and leaves no ring or focus behind.
      await click(infoControl);
      expect(find.text(info), findsOneWidget);
      await click(infoControl);
      expect(find.text(info), findsNothing);
      expect(ringShown(tester), isFalse);
      expect(infoFocused(), isFalse);
      await click(infoControl);
      await tester.tapAt(const Offset(780, 580), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text(info), findsNothing);
      expect(ringShown(tester), isFalse);
      expect(infoFocused(), isFalse);
    });

    testWidgets('Android: a tap opens the popover; outside and Back close it', (
      tester,
    ) async {
      await tester.pumpWidget(harness(field, platform: TargetPlatform.android));
      await tester.tap(infoControl);
      await tester.pumpAndSettle();
      expect(find.text(info), findsOneWidget);
      expect(ringShown(tester), isFalse, reason: 'no ring after a tap');
      await tester.tapAt(const Offset(780, 580));
      await tester.pumpAndSettle();
      expect(find.text(info), findsNothing);
      expect(ringShown(tester), isFalse);
      expect(infoFocused(), isFalse);
      await tester.tap(infoControl);
      await tester.pumpAndSettle();
      expect(find.text(info), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(info), findsNothing);
      expect(find.text('Statement date'), findsOneWidget);
    });

    testWidgets('Android: a 48×48 target named "About ‹label›"', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(harness(field, platform: TargetPlatform.android));
      final size = tester.getSize(infoControl);
      expect(size.width, greaterThanOrEqualTo(Space.target));
      expect(size.height, greaterThanOrEqualTo(Space.target));
      expect(find.bySemanticsLabel('About Statement date'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Option picker', () {
    const options = [
      PickerOption(
        value: 'same',
        label: 'Same each time',
        description: 'Splits the total evenly across all payments.',
      ),
      PickerOption(
        value: 'different',
        label: 'Different each time',
        description:
            'Use when your lender gave you a payment-by-payment schedule.',
      ),
    ];
    final many = [
      for (var i = 1; i <= 6; i++)
        PickerOption(
          value: i,
          label: 'Option $i',
          description: 'Does thing $i.',
        ),
    ];

    test('auto picks segmented, radio or dropdown by the §5 rule', () {
      expect(
        OptionPicker.resolve(const [
          PickerOption(value: 'w', label: 'Week'),
          PickerOption(value: 'm', label: 'Month'),
          PickerOption(value: 'y', label: 'Year'),
        ]),
        PickerStyle.segmented,
      );
      expect(OptionPicker.resolve(options), PickerStyle.radio);
      expect(OptionPicker.resolve(many), PickerStyle.dropdown);
      expect(
        OptionPicker.resolve(const [
          PickerOption(value: 1, label: 'A label that is too long'),
          PickerOption(value: 2, label: 'Short'),
        ]),
        PickerStyle.dropdown,
      );
    });

    testWidgets('radio shows every description before a choice', (
      tester,
    ) async {
      String? chosen;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, set) => OptionPicker<String>(
              label: 'Payment amounts',
              value: chosen,
              onChanged: (v) => set(() => chosen = v),
              options: options,
            ),
          ),
        ),
      );
      for (final o in options) {
        expect(find.text(o.description!), findsOneWidget);
      }
      await tester.tap(find.text('Different each time'));
      await tester.pump();
      expect(chosen, 'different');
    });

    testWidgets('dropdown shows descriptions in the open menu', (tester) async {
      int? chosen = 2;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, set) => OptionPicker<int>(
              label: 'Repeats',
              value: chosen,
              onChanged: (v) => set(() => chosen = v),
              options: many,
            ),
          ),
        ),
      );
      // Closed: only the selected option's description, as the helper.
      expect(find.text('Does thing 2.'), findsOneWidget);
      expect(find.text('Does thing 5.'), findsNothing);
      await tester.tap(find.text('Option 2'));
      await tester.pumpAndSettle();
      for (final o in many) {
        expect(find.text(o.description!), findsWidgets);
      }
      await tester.tap(find.text('Option 5').last);
      await tester.pumpAndSettle();
      expect(chosen, 5);
      expect(find.text('Does thing 5.'), findsOneWidget);
      expect(find.text('Does thing 2.'), findsNothing);
    });
  });

  group('Validation states', () {
    testWidgets('an error replaces the helper and is announced', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(harness(field));
      expect(find.text("The date on your lender's statement."), findsOneWidget);
      await tester.pumpWidget(
        harness(
          const HelpTextField(
            label: 'Statement date',
            helper: "The date on your lender's statement.",
            errorText: 'Enter a date as YYYY-MM-DD.',
          ),
        ),
      );
      expect(find.text("The date on your lender's statement."), findsNothing);
      expect(find.text('Enter a date as YYYY-MM-DD.'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Enter a date as YYYY-MM-DD.')),
        isSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('required fields are announced as required', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        harness(const HelpTextField(label: 'Debt name', required: true)),
      );
      expect(find.text('Debt name *', findRichText: true), findsOneWidget);
      expect(find.bySemanticsLabel('Debt name, required'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a disabled field shows why', (tester) async {
      await tester.pumpWidget(
        harness(
          const HelpTextField(
            label: 'Paid from',
            helper: 'The account the money left.',
            enabled: false,
            disabledReason: 'Add an account first.',
          ),
        ),
      );
      expect(find.text('Add an account first.'), findsOneWidget);
      expect(find.text('The account the money left.'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    });

    testWidgets('a summary entry moves focus to its field', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        harness(
          Column(
            children: [
              FormErrorSummary(
                errors: [
                  FieldError(
                    'Installments',
                    'Enter a whole number.',
                    focusNode: node,
                  ),
                  const FieldError('Name', 'Enter a name.'),
                ],
              ),
              HelpTextField(
                label: 'Installments',
                focusNode: node,
                errorText: 'Enter a whole number.',
              ),
            ],
          ),
        ),
      );
      expect(find.text('2 fields need changes'), findsOneWidget);
      await tester.tap(find.text('Installments: Enter a whole number.'));
      await tester.pump();
      expect(node.hasFocus, isTrue);
    });
  });

  group('Date field', () {
    testWidgets('opens a calendar, not a typed input, and shows the choice', (
      tester,
    ) async {
      DateTime? chosen;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, set) => DateField(
              label: 'Statement date',
              value: chosen,
              firstDate: DateTime(2026, 10),
              lastDate: DateTime(2026, 10, 31),
              onChanged: (v) => set(() => chosen = v),
            ),
          ),
        ),
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Choose a date'), findsOneWidget);
      await tester.tap(find.text('Choose a date'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      // Calendar only: no switch to a typed entry and no text input.
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('15'));
      await tester.tap(find.text('Choose date'));
      await tester.pumpAndSettle();
      expect(chosen, DateTime(2026, 10, 15));
      expect(find.text('15 Oct 2026'), findsOneWidget);
    });

    testWidgets('an optional date can be cleared; a required one cannot', (
      tester,
    ) async {
      DateTime? chosen = DateTime(2026, 10, 15);
      Widget build({required bool required}) => harness(
        StatefulBuilder(
          builder: (context, set) => DateField(
            label: 'Statement date',
            required: required,
            value: chosen,
            onChanged: (v) => set(() => chosen = v),
          ),
        ),
      );
      await tester.pumpWidget(build(required: true));
      expect(find.byTooltip('Clear Statement date'), findsNothing);
      await tester.pumpWidget(build(required: false));
      await tester.tap(find.byTooltip('Clear Statement date'));
      await tester.pump();
      expect(chosen, isNull);
      expect(find.text('Choose a date'), findsOneWidget);
    });
  });

  group('List row', () {
    testWidgets('trailing content is centered on a two-line row', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(
          ListRow(
            leading: Icons.directions_car_outlined,
            title: 'Car loan',
            subtitle: 'Next due 5 Nov',
            trailing: const StatusPill.dueSoon(),
            onTap: () {},
          ),
        ),
      );
      final row = tester.getCenter(find.byType(ListRow)).dy;
      expect(tester.getCenter(find.byType(StatusPill)).dy, closeTo(row, 1));
      expect(
        tester.getCenter(find.byIcon(Icons.chevron_right)).dy,
        closeTo(row, 1),
      );
    });
  });

  group('Buttons', () {
    // 1.0 milestone 5: a wrapped label's lines read left-aligned.
    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      testWidgets('a label that wraps is centred, with or without an icon '
          '(${platform.name})', (tester) async {
        const words = 'Open the House renovation';
        for (final variant in AppButtonVariant.values) {
          for (final icon in [null, Icons.explore_outlined]) {
            await tester.pumpWidget(
              harness(
                SizedBox(
                  width: 150,
                  child: AppButton(
                    words,
                    onPressed: () {},
                    variant: variant,
                    icon: icon,
                    expand: true,
                  ),
                ),
                platform: platform,
              ),
            );
            await tester.pumpAndSettle();
            final label = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(words),
                matching: find.byType(RichText),
              ),
            );
            final boxes = label.getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: words.length),
            );
            // More than one line, the last as far from the left as from the
            // right.
            final last = [
              for (final b in boxes)
                if (b.top == boxes.last.top) b,
            ];
            final reason = '$variant, $icon';
            expect(
              boxes.last.top,
              greaterThan(boxes.first.top),
              reason: reason,
            );
            expect(
              last.first.left,
              moreOrLessEquals(label.size.width - last.last.right, epsilon: 1),
              reason: reason,
            );
            expect(last.first.left, greaterThan(1), reason: reason);
          }
        }
      });
    }
  });

  group('Google sign-in', () {
    testWidgets('shows the official artwork for the theme and shape', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        harness(
          GoogleSignInButton(
            shape: ProviderButtonShape.pill,
            onPressed: () => taps++,
          ),
          brightness: Brightness.dark,
        ),
      );
      final image = tester.widget<Image>(find.byType(Image));
      expect(
        (image.image as AssetImage).assetName,
        'assets/branding/providers/google/buttons/dark_pill.png',
      );
      expect(image.width, 180);
      expect(image.height, 40);
      expect(find.bySemanticsLabel('Sign in with Google'), findsOneWidget);
      await tester.tap(find.byType(GoogleSignInButton));
      expect(taps, 1);
      semantics.dispose();
    });
  });

  group('Modals', () {
    testWidgets('destructive: Cancel has focus; Esc closes and focus returns', (
      tester,
    ) async {
      final trigger = FocusNode();
      addTearDown(trigger.dispose);
      String? result = 'unset';
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => AppButton(
              'Delete',
              focusNode: trigger,
              onPressed: () async => result = await showAdaptiveModal<String>(
                context,
                title: 'Delete this debt?',
                body: const Text('Its schedule is removed from this device.'),
                primary: const ModalAction(
                  'Delete debt',
                  value: 'deleted',
                  destructive: true,
                ),
              ),
            ),
          ),
        ),
      );
      trigger.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Delete this debt?'), findsOneWidget);
      final cancel = find.ancestor(
        of: find.text('Cancel'),
        matching: find.byType(TextButton),
      );
      expect(
        Focus.of(tester.element(find.text('Cancel'))).hasFocus,
        isTrue,
        reason: 'a destructive modal starts on Cancel',
      );
      expect(cancel, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Delete this debt?'), findsNothing);
      expect(result, isNull);
      expect(trigger.hasFocus, isTrue);
    });
  });

  group('Charts', () {
    testWidgets('axis labels never overlap or leave the chart at 200% text', (
      tester,
    ) async {
      const months = ['Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Today'];
      for (final scale in [1.0, 2.0]) {
        tester.view.physicalSize = const Size(360, 400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: SalapiyaTheme.build(
              Brightness.light,
              platform: TargetPlatform.android,
            ),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 400),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: OverviewLineChart(
                    key: const ValueKey('chart'),
                    lines: [
                      (
                        values: [
                          for (var i = 0; i < months.length; i++)
                            BigInt.from(i * 100),
                        ],
                        color: Colors.teal,
                        dashed: false,
                        fill: false,
                      ),
                    ],
                    label: (i) => months[i],
                    tooltip: (_, i) => months[i],
                    semanticsLabel: 'Chart',
                  ),
                ),
              ),
            ),
          ),
        );
        // fl_chart fits the edge labels after measuring them, a frame later.
        await tester.pumpAndSettle();
        final chart = tester.getRect(find.byKey(const ValueKey('chart')));
        final shown = [
          for (final m in months)
            if (find.text(m).evaluate().isNotEmpty)
              tester.getRect(find.text(m)),
        ]..sort((a, b) => a.left.compareTo(b.left));
        // The latest point always keeps its label.
        expect(find.text('Today'), findsOneWidget, reason: '${scale}x');
        // A label keeps its full line height (bodySmall, 16 at 100%), so
        // large text isn't cut at the bottom.
        for (final r in shown) {
          expect(r.left, greaterThanOrEqualTo(chart.left - 0.5));
          expect(r.right, lessThanOrEqualTo(chart.right + 0.5));
          expect(r.height, greaterThanOrEqualTo(Space.lg * scale - 0.5));
          expect(r.bottom, lessThanOrEqualTo(chart.bottom + 0.5));
        }
        for (var i = 1; i < shown.length; i++) {
          expect(shown[i].left, greaterThan(shown[i - 1].right));
        }
      }
    });
  });

  group('Component gallery', () {
    for (final size in const [Size(1400, 900), Size(400, 800)]) {
      testWidgets('builds every section at ${size.width.toInt()} wide', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const ComponentGalleryApp());
        await tester.pumpAndSettle();
        // The first (light) pane's section list.
        final pane = find.byType(ListView).first;
        final list = find
            .descendant(of: pane, matching: find.byType(Scrollable))
            .first;
        for (final title in const [
          'Buttons',
          'Form fields',
          'Option picker',
          'Dialogs and sheets',
          'Cards and section headers',
          'List rows',
          'Image cropper',
          'Status',
          'Amounts',
          'Google sign-in',
          'Empty, loading and error',
        ]) {
          // Drags start in the list's left gutter: a drag that starts on
          // the image cropper moves its picture, not the page.
          final header = find.descendant(
            of: pane,
            matching: find.widgetWithText(SectionHeader, title),
          );
          for (var i = 0; i < 60 && header.evaluate().isEmpty; i++) {
            await tester.dragFrom(
              tester.getTopLeft(list) + const Offset(Space.xs, 200),
              const Offset(0, -300),
            );
            await tester.pump();
          }
          await tester.ensureVisible(header);
          // Busy spinners never settle; give images and fades time instead.
          await tester.pump(Motion.medium);
          expect(tester.takeException(), isNull, reason: title);
        }
      });
    }
  });

  group('ImageCropper', () {
    const area = ValueKey('image-cropper-area');
    Future<(ui.Image, List<Rect>)> pumpCropper(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.windows,
    }) async {
      final image = (await tester.runAsync(() {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(
          const Rect.fromLTWH(0, 0, 400, 200),
          Paint()..color = const Color(0xff6546a3),
        );
        return recorder.endRecording().toImage(400, 200);
      }))!;
      addTearDown(image.dispose);
      final crops = <Rect>[];
      await tester.pumpWidget(
        harness(
          ImageCropper(image: image, onChanged: crops.add),
          platform: platform,
        ),
      );
      await tester.pump();
      return (image, crops);
    }

    // The area is 320 across here (the harness is 320 wide), showing a
    // 200-pixel square at first, so 1 of the area is 0.625 of the picture.
    testWidgets('starts on the middle square, the whole short side', (
      tester,
    ) async {
      final (_, crops) = await pumpCropper(tester);
      expect(crops.last, const Rect.fromLTWH(100, 0, 200, 200));
      expect(tester.getSize(find.byKey(area)), const Size(320, 320));
    });

    testWidgets('a touch drag moves the picture and never past its edge', (
      tester,
    ) async {
      final (_, crops) = await pumpCropper(
        tester,
        platform: TargetPlatform.android,
      );
      await tester.drag(find.byKey(area), const Offset(-48, 30));
      await tester.pump();
      expect(crops.last.left, closeTo(130, .5));
      // Only sideways: the short side already fills the area.
      expect(crops.last.top, 0);
      await tester.drag(find.byKey(area), const Offset(-2000, 0));
      await tester.pump();
      expect(crops.last, const Rect.fromLTWH(200, 0, 200, 200));
    });

    testWidgets('pinching and the scroll wheel zoom in', (tester) async {
      final (_, crops) = await pumpCropper(
        tester,
        platform: TargetPlatform.android,
      );
      final centre = tester.getCenter(find.byKey(area));
      final a = await tester.startGesture(centre - const Offset(40, 0));
      final b = await tester.startGesture(centre + const Offset(40, 0));
      await a.moveBy(const Offset(-40, 0));
      await b.moveBy(const Offset(40, 0));
      await a.up();
      await b.up();
      await tester.pump();
      expect(crops.last.width, closeTo(100, 1));
      final wheel = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(wheel.hover(centre));
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 40)));
      await tester.pump();
      expect(crops.last.width, closeTo(110, 1));
    });

    testWidgets('the keyboard moves and zooms, and 0 starts over', (
      tester,
    ) async {
      final (_, crops) = await pumpCropper(tester);
      Focus.of(tester.element(find.byKey(area))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pump();
      expect(crops.last.width, closeTo(160, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      // Like a drag to the right: the kept square moves left by 8 of 320.
      expect(crops.last.left, closeTo(120 - 4, .01));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(crops.last.top, closeTo(20 - 16, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.pump();
      expect(crops.last, const Rect.fromLTWH(100, 0, 200, 200));
    });

    testWidgets('the slider and its buttons zoom', (tester) async {
      final (_, crops) = await pumpCropper(tester);
      expect(
        tester
            .widget<AppIconButton>(
              find.byKey(const ValueKey('image-cropper-out')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('image-cropper-in')));
      await tester.pump();
      expect(crops.last.width, closeTo(160, .01));
      final slider = find.byKey(const ValueKey('image-cropper-zoom'));
      await tester.tapAt(tester.getTopRight(slider) + const Offset(-4, 10));
      await tester.pump();
      // Up to 200 / 96 here: never closer than 96 of the picture's pixels.
      expect(crops.last.width, closeTo(96, 2));
    });
  });

  // Review 6 of Simpler groups.
  testWidgets('ListEnd paints no patch behind its words, so a tinted card '
      'shows none', (tester) async {
    await tester.pumpWidget(
      harness(
        const SurfaceCard(accent: true, child: ListEnd()),
        platform: TargetPlatform.android,
      ),
    );
    expect(
      find.descendant(
        of: find.byType(ListEnd),
        matching: find.byType(ColoredBox),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(ListEnd), matching: find.byType(Divider)),
      findsNWidgets(2),
    );
  });

  testWidgets('an info button beside a card title leaves the header as tall '
      'as without it, and still takes a tap', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      harness(
        Column(
          children: [
            const OverviewCard(
              key: ValueKey('plain'),
              title: 'Progress',
              caption: 'A caption',
              child: SizedBox(height: Space.md),
            ),
            OverviewCard(
              key: const ValueKey('with-info'),
              title: 'Progress',
              caption: 'A caption',
              info: () => opened++,
              child: const SizedBox(height: Space.md),
            ),
          ],
        ),
        platform: TargetPlatform.android,
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('with-info'))).height,
      tester.getSize(find.byKey(const ValueKey('plain'))).height,
    );
    await tester.tap(find.byKey(const ValueKey('formula-info-Progress')));
    expect(opened, 1);
  });

  testWidgets('hovering and clicking a card title info button on Windows '
      'throws nothing', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      harness(
        OverviewCard(
          title: 'Progress',
          caption: 'A caption',
          info: () => opened++,
          child: const SizedBox(height: Space.md),
        ),
      ),
    );
    final button = find.byKey(const ValueKey('formula-info-Progress'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    await tester.tap(button, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(opened, 1);
  });

  testWidgets('a KPI tile with its info button is as tall as without it, '
      'on a phone and on Windows, and hovers and taps cleanly', (tester) async {
    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      var opened = 0;
      await tester.pumpWidget(
        harness(
          Row(
            children: [
              const Expanded(
                child: KpiTile(
                  key: ValueKey('plain'),
                  icon: Icons.savings_outlined,
                  label: 'Set aside',
                  labels: ['Set aside'],
                  value: Text('₱9,000.00'),
                  caption: 'Still part of your balance',
                ),
              ),
              Expanded(
                child: KpiTile(
                  key: const ValueKey('with-info'),
                  icon: Icons.savings_outlined,
                  label: 'Set aside',
                  labels: const ['Set aside'],
                  value: const Text('₱9,000.00'),
                  caption: 'Still part of your balance',
                  formulas: () => opened++,
                ),
              ),
            ],
          ),
          platform: platform,
        ),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('with-info'))).height,
        tester.getSize(find.byKey(const ValueKey('plain'))).height,
        reason: '$platform',
      );
      final button = find.byKey(const ValueKey('formula-info-Set aside'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(button));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      await mouse.removePointer();
      await tester.tap(button);
      await tester.pump();
      expect(opened, 1, reason: '$platform');
    }
  });

  testWidgets('a places card’s dividers start at the text, not the icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        PlacesCard(
          places: [
            for (final t in ['Categories', 'Drafts'])
              (
                key: null,
                icon: Icons.folder_outlined,
                title: t,
                line: 'Where it is',
                onTap: () {},
              ),
          ],
        ),
        platform: TargetPlatform.android,
      ),
    );
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(
      divider.indent,
      ListRow.textInset(tester.element(find.byType(PlacesCard))),
    );
  });

  testWidgets('a set of KPI tiles reserves the label height its labels need '
      'with the marks their tiles show, no more', (tester) async {
    // "Still due later" fits one line beside its ⓘ at this width, and
    // wouldn't with a chevron too; no tile in the set has one (Releasing
    // 0.9's spacing pass: Credit's tiles had a blank line's worth around
    // their labels).
    const labels = ['Due next', 'Still due later'];
    KpiTile tile(String label, {Key? key, List<String> set = labels}) =>
        KpiTile(
          key: key,
          icon: Icons.event_outlined,
          label: label,
          labels: set,
          value: Text('₱1.00', key: ValueKey('value-$label-${set.length}')),
          formulas: label == 'Due next' ? null : () {},
        );
    await tester.pumpWidget(
      harness(
        Column(
          children: [
            DashboardGrid(
              cards: null,
              stacked: [
                tile('Due next', key: const ValueKey('in-set')),
                tile('Still due later'),
              ],
            ),
            tile('Due next', key: const ValueKey('alone'), set: ['Due next']),
          ],
        ),
        platform: TargetPlatform.android,
      ),
    );
    final long = find.text('Still due later');
    final short = find.descendant(
      of: find.byKey(const ValueKey('alone')),
      matching: find.text('Due next'),
    );
    expect(tester.getSize(long).height, tester.getSize(short).height);
    double offset(String key, int set) =>
        tester.getTopLeft(find.byKey(ValueKey('value-Due next-$set'))).dy -
        tester.getTopLeft(find.byKey(ValueKey(key))).dy;
    expect(offset('in-set', 2), offset('alone', 1));
  });

  testWidgets('a tile a guided tour points at still pairs on a phone and '
      'still measures its set\'s labels; a KeyedSubtree keeps one alone', (
    tester,
  ) async {
    // 1.0: section tours wrap tiles in a TourTarget, which the grid looks
    // through.
    const labels = ['Due next', 'Still due later', 'Paid'];
    Widget tile(String label) => TourTarget(
      id: 'tile-$label',
      child: KpiTile(
        key: ValueKey(label),
        icon: Icons.event_outlined,
        label: label,
        labels: labels,
        value: Text('₱1.00', key: ValueKey('value-$label')),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: SalapiyaTheme.build(
          Brightness.light,
          platform: TargetPlatform.android,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              child: DashboardGrid(
                cards: null,
                stacked: [
                  KeyedSubtree(child: tile('Paid')),
                  tile('Due next'),
                  tile('Still due later'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Rect at(String label) => tester.getRect(find.byKey(ValueKey(label)));
    expect(at('Paid').width, 400);
    expect(at('Due next').top, at('Still due later').top);
    expect(at('Due next').width, lessThan(200));
    expect(at('Due next').top, greaterThan(at('Paid').bottom));
    // The pair's labels share one height, the longest's: the values line up.
    double offset(String label) =>
        tester.getTopLeft(find.byKey(ValueKey('value-$label'))).dy -
        at(label).top;
    expect(offset('Due next'), offset('Still due later'));
  });

  testWidgets('a two-line row centres its amount on the row, beside the '
      'chevron, and its text wraps in its own column', (tester) async {
    await tester.pumpWidget(
      harness(
        AdaptiveRow(
          key: const ValueKey('row'),
          title: 'Car repair',
          subtitle: '23 Nov 2026\nNico paid, your part 2,000.00',
          amountUp: true,
          trailing: const MoneyAmount('6,000.00'),
          onTap: () {},
        ),
        platform: TargetPlatform.android,
      ),
    );
    final row = tester.getRect(find.byKey(const ValueKey('row')));
    final amount = tester.getRect(find.byType(MoneyAmount));
    final chevron = tester.getRect(find.byIcon(Icons.chevron_right));
    expect((amount.center.dy - row.center.dy).abs(), lessThan(1));
    expect((amount.center.dy - chevron.center.dy).abs(), lessThan(1));
    final words = tester.getRect(find.text('Car repair'));
    expect(words.right, lessThanOrEqualTo(amount.left));
  });

  testWidgets('the info button keeps a gap from its title', (tester) async {
    await tester.pumpWidget(
      harness(
        OverviewCard(
          title: 'Progress',
          info: () {},
          child: const SizedBox(height: Space.md),
        ),
        platform: TargetPlatform.android,
      ),
    );
    final title = tester.getRect(find.text('Progress'));
    final icon = tester.getRect(find.byIcon(Icons.info_outline));
    expect(icon.left - title.right, greaterThanOrEqualTo(Space.sm));
    expect((icon.center.dy - title.center.dy).abs(), lessThan(1));
  });

  group('Form alignment (0.9, §7)', () {
    Widget form(
      List<Widget> fields, {
      required TargetPlatform platform,
      double width = 400,
    }) => MaterialApp(
      theme: SalapiyaTheme.build(Brightness.light, platform: platform),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: fields,
            ),
          ),
        ),
      ),
    );

    for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
      testWidgets('a segmented control is as wide as its field on '
          '${platform.name}', (tester) async {
        await tester.pumpWidget(
          form([
            OptionPicker<String>(
              key: const ValueKey('two'),
              label: 'One payment or several?',
              style: PickerStyle.segmented,
              value: 'once',
              options: const [
                PickerOption(value: 'once', label: 'One payment'),
                PickerOption(value: 'several', label: 'Several'),
              ],
              onChanged: (_) {},
            ),
            const HelpTextField(key: ValueKey('text'), label: 'Debt name'),
          ], platform: platform),
        );
        final segmented = tester.getRect(find.byType(SegmentedButton<String>));
        final field = tester.getRect(
          find.descendant(
            of: find.byKey(const ValueKey('text')),
            matching: find.byType(TextField),
          ),
        );
        expect(segmented.left, field.left);
        expect(segmented.width, field.width);
        // Equal segments.
        final one = tester.getRect(find.text('One payment'));
        final several = tester.getRect(find.text('Several'));
        expect(
          (one.center.dx - segmented.left - segmented.width / 4).abs(),
          lessThan(1),
        );
        expect(
          (several.center.dx - segmented.left - segmented.width * 3 / 4).abs(),
          lessThan(1),
        );
      });

      testWidgets('trailing icons line up on ${platform.name}', (tester) async {
        await tester.pumpWidget(
          form([
            DateField(
              label: 'When is your next payment due?',
              value: DateTime(2026, 12, 14),
              required: true,
              onChanged: (_) {},
            ),
            AmountField(label: 'Amount', controller: TextEditingController()),
            OptionPicker<String>(
              label: 'How often do you pay?',
              style: PickerStyle.dropdown,
              value: 'monthly',
              options: const [
                PickerOption(value: 'weekly', label: 'Weekly'),
                PickerOption(value: 'monthly', label: 'Monthly'),
              ],
              onChanged: (_) {},
            ),
            DateField(
              label: 'Optional date',
              value: DateTime(2026, 12, 14),
              onChanged: (_) {},
            ),
          ], platform: platform),
        );
        final calendar = find.byIcon(Icons.calendar_today_outlined);
        final x = [
          tester.getCenter(calendar.first).dx,
          tester.getCenter(find.byIcon(Icons.calculate_outlined)).dx,
          tester.getCenter(find.byIcon(Icons.expand_more)).dx,
          // With a Clear button before it, the calendar keeps its place.
          tester.getCenter(calendar.last).dx,
        ];
        for (final dx in x) {
          expect((dx - x.first).abs(), lessThan(0.5), reason: '$x');
        }
      });

      testWidgets('a dropdown menu is as wide as its field on '
          '${platform.name}', (tester) async {
        await tester.pumpWidget(
          form([
            OptionPicker<String>(
              key: const ValueKey('often'),
              label: 'How often do you pay?',
              style: PickerStyle.dropdown,
              value: 'monthly',
              options: const [
                PickerOption(value: 'weekly', label: 'Weekly'),
                PickerOption(value: 'monthly', label: 'Monthly'),
              ],
              onChanged: (_) {},
            ),
          ], platform: platform),
        );
        final field = tester.getRect(find.byType(InputDecorator));
        await tester.tap(find.byType(InputDecorator));
        await tester.pumpAndSettle();
        final item = tester.getRect(
          find.widgetWithText(MenuItemButton, 'Weekly'),
        );
        expect(item.width, closeTo(field.width, 0.5));
        // The text starts where the field's does: no empty slot before it.
        final label = tester.getRect(find.text('Weekly'));
        final shown = tester.getRect(
          find.descendant(
            of: find.byType(InputDecorator),
            matching: find.text('Monthly'),
          ),
        );
        expect((label.left - shown.left).abs(), lessThan(1));
        // Only the chosen one has a check, at its end.
        final check = tester.getRect(find.byIcon(Icons.check));
        expect(check.center.dx, greaterThan(item.center.dx));
      });
    }

    testWidgets('the date picker writes dates as the field does and hands '
        'focus back to the field', (tester) async {
      final notes = FocusNode();
      addTearDown(notes.dispose);
      await tester.pumpWidget(
        form([
          HelpTextField(label: 'Notes', focusNode: notes),
          DateField(
            key: const ValueKey('due'),
            label: 'When is your next payment due?',
            value: DateTime(2026, 12, 11),
            required: true,
            onChanged: (_) {},
          ),
        ], platform: TargetPlatform.android),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(notes.hasFocus, isTrue);
      await tester.tap(find.byKey(const ValueKey('due')));
      await tester.pumpAndSettle();
      expect(find.text('11 Dec 2026'), findsWidgets);
      expect(find.text('Fri, Dec 11'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      // Back on the date field, so a phone's keyboard stays closed.
      expect(notes.hasFocus, isFalse);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'PickField');
    });
  });

  testWidgets('Esc closes a menu the mouse opened, then goes back', (
    tester,
  ) async {
    // Found on Windows (0.9, 9.7): Esc went back a page behind the menu.
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: SalapiyaTheme.build(Brightness.light),
        home: const Scaffold(body: Text('Home')),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => RouteEscape(
            child: Scaffold(
              body: Center(
                child: AppMenuAnchor(
                  menuChildren: [
                    MenuItemButton(onPressed: () {}, child: const Text('Item')),
                  ],
                  builder: (context, controller, _) => TextButton(
                    onPressed: controller.open,
                    child: const Text('More'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Item'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Item'), findsNothing);
    expect(find.text('More'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('More'), findsNothing);
  });

  testWidgets('a menu by the right edge keeps the page gutter on Windows', (
    tester,
  ) async {
    // Found on Windows (0.9, 9.7): New's menu sat flush at the window edge.
    final gutter = Space.pageGutter(WidthClass.expanded);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: SalapiyaTheme.build(Brightness.light)
            .copyWith(platform: TargetPlatform.windows),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: EdgeInsets.only(right: gutter),
              child: AppMenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    onPressed: () {},
                    child: const Text('A longer menu item'),
                  ),
                ],
                builder: (context, controller, _) => TextButton(
                  onPressed: controller.open,
                  child: const Text('New'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    final menu = tester.getRect(
      find.ancestor(
        of: find.text('A longer menu item'),
        matching: find.byType(MenuItemButton),
      ),
    );
    // Under its button, right edges lined up, inside the gutter.
    final button = tester.getRect(find.text('New'));
    expect(menu.right, lessThanOrEqualTo(1200 - gutter));
    expect(menu.right, greaterThan(button.right));
    expect(menu.left, lessThan(button.left));
    expect(
      tester.getRect(find.text('A longer menu item')).left,
      greaterThan(menu.left),
    );
  });
}

/// Counts how often its state is made: a view moved out keeps its state.
class _Counted extends StatefulWidget {
  const _Counted(this.label, {required this.onMade});
  final String label;
  final VoidCallback onMade;
  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onMade();
  }

  @override
  Widget build(BuildContext context) => Text(widget.label);
}
