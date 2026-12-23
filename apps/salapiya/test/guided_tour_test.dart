import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/component_gallery.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/kit/tour_view.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/local/finance_domain.dart' show newLocalId;

import 'local_test_support.dart';

/// The tour kit (1.0 milestone 1): stepping, a missing target, tap-through,
/// nothing saved, the keyboard, Reduce motion and high contrast.

const _read = [
  TourStep(target: 'title', title: 'The title', body: 'Where you are.'),
  TourStep(target: 'list', title: 'The list', body: 'What is here.'),
  TourStep(target: 'outside', title: 'A button', body: 'Something to do.'),
];

class _Sample extends StatefulWidget {
  const _Sample({this.wideOnly = false});
  final bool wideOnly;
  @override
  State<_Sample> createState() => _SampleState();
}

class _SampleState extends State<_Sample> {
  int tab = 0, outside = 0, shortcut = 0;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
          setState(() => shortcut++),
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TourTarget(id: 'title', child: Text('Money')),
              TourTarget(
                id: 'tab',
                onActivate: () => setState(() => tab = 1),
                child: TextButton(
                  onPressed: () => setState(() => tab = 1),
                  child: Text('Activity tab $tab'),
                ),
              ),
              TourTarget(
                id: 'outside',
                child: TextButton(
                  onPressed: () => setState(() => outside++),
                  child: Text('Outside $outside'),
                ),
              ),
              TourTarget(
                id: 'new',
                onActivate: () => _openNew(context),
                child: TextButton(
                  onPressed: () => _openNew(context),
                  child: const Text('New'),
                ),
              ),
              LayoutBuilder(
                builder: (context, c) => c.maxWidth >= 600 || !widget.wideOnly
                    ? const TourTarget(id: 'wide', child: Text('Sidebar'))
                    : const SizedBox.shrink(),
              ),
              const TourTarget(id: 'list', child: Text('The list')),
              TourTarget(
                id: 'page',
                onActivate: () => _openPage(context),
                child: TextButton(
                  onPressed: () => _openPage(context),
                  child: const Text('A page'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// A page with nothing in it a tour points at.
  void _openPage(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const Text('Nothing to show')),
  );

  void _openNew(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (context) => const SizedBox(
      height: Space.xxxl * 3,
      child: Center(
        child: TourTarget(id: 'inside', child: Text('Log expense')),
      ),
    ),
  );
}

Widget _app({
  bool reduced = false,
  bool highContrast = false,
  bool wideOnly = false,
}) => MaterialApp(
  theme: SalapiyaTheme.build(
    Brightness.light,
    highContrast: highContrast,
    platform: TargetPlatform.windows,
  ),
  navigatorObservers: [TourRouteGuard()],
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: TourHost(child: child!),
  ),
  home: _Sample(wideOnly: wideOnly),
);

Future<TourEnd?> Function() _start(
  WidgetTester tester,
  GuidedTour tour, [
  TourMarks? marks,
]) {
  TourEnd? end;
  startTour(
    tester.element(find.text('Money')),
    tour,
    marks: marks,
  ).then((v) => end = v);
  return () async => end;
}

_SampleState _state(WidgetTester tester) =>
    tester.state<_SampleState>(find.byType(_Sample));

TourDimPainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<TourDimPainter>()
    .single;

void main() {
  testWidgets('steps forward and back, counts, and marks the tour seen', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    final marks = MemoryTourMarks();
    final end = _start(
      tester,
      const GuidedTour(id: 'sample', steps: _read),
      marks,
    );
    await tester.pumpAndSettle();
    expect(find.text('1\u00A0OF\u00A03'), findsOneWidget);
    expect(find.text('The title'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('2\u00A0OF\u00A03'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('1\u00A0OF\u00A03'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('3\u00A0OF\u00A03'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.finished);
    expect(marks.tourSeen('sample'), isTrue);
    expect(find.byType(TourCard), findsNothing);
    expect(TourGate.running, isFalse);
  });

  testWidgets('a step whose target isn’t on screen is left out', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    _start(
      tester,
      const GuidedTour(
        id: 'missing',
        steps: [
          TourStep(target: 'title', title: 'First', body: 'One.'),
          TourStep(target: 'nowhere', title: 'Gone', body: 'Not here.'),
          TourStep(target: 'list', title: 'Last', body: 'Two.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1\u00A0OF\u00A02'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('2\u00A0OF\u00A02'), findsOneWidget);
    expect(find.text('Last'), findsOneWidget);
    expect(find.text('Gone'), findsNothing);
  });

  testWidgets('a tour with no target on screen doesn’t start', (tester) async {
    await tester.pumpWidget(_app());
    final marks = MemoryTourMarks();
    final end = _start(
      tester,
      const GuidedTour(
        id: 'none',
        steps: [TourStep(target: 'nowhere', title: 'Gone', body: 'No.')],
      ),
      marks,
    );
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.empty);
    expect(find.byType(TourCard), findsNothing);
    expect(marks.tourSeen('none'), isFalse);
    expect(TourGate.running, isFalse);
  });

  testWidgets('a resize that hides the target moves on', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(wideOnly: true));
    _start(
      tester,
      const GuidedTour(
        id: 'resize',
        steps: [
          TourStep(target: 'wide', title: 'Sidebar step', body: 'Wide only.'),
          TourStep(target: 'list', title: 'List step', body: 'Always.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sidebar step'), findsOneWidget);
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(find.text('List step'), findsOneWidget);
    expect(find.text('1\u00A0OF\u00A01'), findsOneWidget);
  });

  testWidgets('tap-through: only the spotlit part takes taps', (tester) async {
    await tester.pumpWidget(_app());
    final end = _start(
      tester,
      const GuidedTour(
        id: 'tap',
        steps: [
          TourStep.tapThrough(
            target: 'tab',
            title: 'Activity',
            body: 'Tap Activity to open it.',
            action: 'Open Activity',
          ),
          TourStep(target: 'list', title: 'The list', body: 'Here.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open Activity'), findsOneWidget);
    // Outside the cut-out nothing happens.
    await tester.tap(find.text('Outside 0'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_state(tester).outside, 0);
    expect(find.text('1\u00A0OF\u00A02'), findsOneWidget);
    // The real thing takes the tap, and the tour carries on.
    await tester.tap(find.text('Activity tab 0'));
    await tester.pumpAndSettle();
    expect(_state(tester).tab, 1);
    expect(find.text('2\u00A0OF\u00A02'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.skipped);
  });

  testWidgets('a tap-through step’s button does what the tap does', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    _start(
      tester,
      const GuidedTour(
        id: 'button',
        steps: [
          TourStep.tapThrough(
            target: 'tab',
            title: 'Activity',
            body: 'Tap Activity to open it.',
            action: 'Open Activity',
          ),
          TourStep(target: 'list', title: 'The list', body: 'Here.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Activity'));
    await tester.pumpAndSettle();
    expect(_state(tester).tab, 1);
    expect(find.text('The list'), findsWidgets);
    expect(find.text('2\u00A0OF\u00A02'), findsOneWidget);
  });

  testWidgets('nothing is saved and no form opens while a tour runs', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    final end = _start(
      tester,
      const GuidedTour(
        id: 'gate',
        steps: [
          TourStep.tapThrough(
            target: 'new',
            title: 'Create things',
            body: 'Tap New.',
            action: 'Open New',
            opens: true,
          ),
          TourStep(target: 'inside', title: 'Inside New', body: 'Log here.'),
          TourStep(target: 'list', title: 'The list', body: 'Back here.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(TourGate.running, isTrue);
    expect(() => TourGate.check('a test write'), throwsA(isA<TourRefusal>()));

    // A page pushed during the tour is closed at once.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const Text('A form')),
    );
    await tester.pumpAndSettle();
    expect(find.text('A form'), findsNothing);

    // The sheet New opens stays for the step inside it...
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    expect(find.text('Inside New'), findsOneWidget);
    expect(find.text('Log expense'), findsOneWidget);
    // ...and closes when a step points elsewhere.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Log expense'), findsNothing);
    expect(find.text('3\u00A0OF\u00A03'), findsOneWidget);

    // Back to the step that opened it closes nothing new; the end closes all.
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.finished);
    expect(TourGate.running, isFalse);
    expect(() => TourGate.check('after'), returnsNormally);
  });

  // 1.0 milestone 5: a page that opened with none of its steps to show
  // stranded the tour, then ended it.
  testWidgets('a page with no step to show closes, and the tour goes on with '
      'what comes after it, or ends', (tester) async {
    const opening = TourStep.tapThrough(
      target: 'page',
      title: 'A page',
      body: 'Open it.',
      action: 'Open the page',
      opens: true,
    );
    const inside = TourStep(target: 'nowhere', title: 'Gone', body: 'No.');
    await tester.pumpWidget(_app());
    for (final after in [true, false]) {
      final marks = MemoryTourMarks();
      final end = _start(
        tester,
        GuidedTour(
          id: 'empty-page',
          steps: [
            opening,
            inside,
            if (after)
              const TourStep(target: 'list', title: 'After it', body: 'On.'),
          ],
        ),
        marks,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open the page'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Nothing to show'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Nothing to show'), findsNothing);
      if (after) {
        expect(find.text('After it'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
      }
      expect(await end(), TourEnd.finished);
      expect(marks.tourSeen('empty-page'), isTrue);
      expect(TourGate.running, isFalse);
    }
  });

  testWidgets('a popup opened by a step closes when the tour ends', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    final end = _start(
      tester,
      const GuidedTour(
        id: 'popup',
        steps: [
          TourStep.tapThrough(
            target: 'new',
            title: 'New',
            body: 'Tap New.',
            action: 'Open New',
            opens: true,
          ),
          TourStep(target: 'inside', title: 'Inside New', body: 'Log here.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open New'));
    await tester.pumpAndSettle();
    expect(find.text('Log expense'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.skipped);
    expect(find.text('Log expense'), findsNothing);
  });

  testWidgets('Esc skips, the arrow keys step, and shortcuts wait', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    final end = _start(tester, const GuidedTour(id: 'keys', steps: _read));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('2\u00A0OF\u00A03'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('1\u00A0OF\u00A03'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_state(tester).shortcut, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.skipped);
    expect(find.byType(TourCard), findsNothing);
  });

  testWidgets('system Back skips the tour', (tester) async {
    await tester.pumpWidget(_app());
    final end = _start(tester, const GuidedTour(id: 'back', steps: _read));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await end(), TourEnd.skipped);
    expect(find.text('Money'), findsOneWidget);
  });

  testWidgets('Back with a step’s sheet open goes back to its opener', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    _start(
      tester,
      const GuidedTour(
        id: 'back-sheet',
        steps: [
          TourStep.tapThrough(
            target: 'new',
            title: 'Create things',
            body: 'Tap New.',
            action: 'Open New',
            opens: true,
          ),
          TourStep(target: 'inside', title: 'Inside New', body: 'Log here.'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open New'));
    await tester.pumpAndSettle();
    expect(find.text('Inside New'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Log expense'), findsNothing);
    expect(find.text('Create things'), findsOneWidget);
    expect(find.text('1\u00A0OF\u00A02'), findsOneWidget);
  });

  testWidgets('chapters count on their own, and the tag shows and is read', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    _start(
      tester,
      const GuidedTour(
        id: 'chapters',
        label: 'Sample data',
        steps: [
          TourStep(
            target: 'title',
            title: 'The title',
            body: 'Where you are.',
            chapter: 'Top',
          ),
          TourStep(
            target: 'list',
            title: 'The list',
            body: 'What is here.',
            chapter: 'Top',
          ),
          TourStep(
            target: 'outside',
            title: 'A button',
            body: 'Something to do.',
            chapter: 'Bottom',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TOP · 1\u00A0OF\u00A02'), findsOneWidget);
    expect(find.text('Sample data'), findsOneWidget);
    expect(
      find.semantics.byLabel('Sample data. Top. Step 1 of 2: The title'),
      findsOne,
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('TOP · 2\u00A0OF\u00A02'), findsOneWidget);
    // A chapter's last step isn't the tour's.
    expect(find.text('Done'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('BOTTOM · 1\u00A0OF\u00A01'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('TOP · 2\u00A0OF\u00A02'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('screen readers get each step and nothing behind it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    _start(tester, const GuidedTour(id: 'reader', steps: _read));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Step 1 of 3: The title'), findsOne);
    expect(find.semantics.byLabel('Outside 0'), findsNothing);
    semantics.dispose();
  });

  testWidgets('with Reduce motion the cut-out moves at once', (tester) async {
    await tester.pumpWidget(_app(reduced: true));
    _start(tester, const GuidedTour(id: 'still', steps: _read));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    final list = tester.getRect(find.text('The list').first);
    final hole = _painter(tester).hole!.outerRect;
    expect(hole.contains(list.center), isTrue);
    expect(hole.top, lessThan(list.top));
    expect(hole.bottom, greaterThan(list.bottom));
  });

  testWidgets('without Reduce motion the cut-out glides', (tester) async {
    await tester.pumpWidget(_app());
    _start(tester, const GuidedTour(id: 'glide', steps: _read));
    await tester.pumpAndSettle();
    final before = _painter(tester).hole!.outerRect;
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(Motion.medium ~/ 3);
    final mid = _painter(tester).hole!.outerRect;
    await tester.pumpAndSettle();
    final after = _painter(tester).hole!.outerRect;
    expect(mid, isNot(before));
    expect(mid, isNot(after));
  });

  // 1.0 milestone 5, from the manual check.
  Widget scrolled({
    required TargetPlatform on,
    required ScrollController page,
    double dock = 0,
    double height = 200,
    double header = 0,
  }) => MaterialApp(
    theme: SalapiyaTheme.build(Brightness.light, platform: on),
    navigatorObservers: [TourRouteGuard()],
    builder: (context, child) => TourHost(child: child!),
    home: Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(header),
        child: SizedBox(height: header),
      ),
      body: TourCover(
        bottom: dock,
        child: SingleChildScrollView(
          controller: page,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 80, child: Text('Money')),
              PinnedTabs(
                gap: 0,
                tabs: const SizedBox(
                  height: 48,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        TourTarget(
                          id: 'tab',
                          child: SizedBox(height: 48, child: Text('A tab')),
                        ),
                      ],
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 700),
                    TourTarget(
                      id: 'card',
                      child: SizedBox(
                        height: height,
                        child: const Text('Card'),
                      ),
                    ),
                    const SizedBox(height: 900),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<Rect> light(WidgetTester tester, String target) async {
    startTour(
      tester.element(find.text('Money')),
      GuidedTour(
        id: 'cover',
        steps: [TourStep(target: target, title: 'It', body: 'What it is.')],
      ),
    ).ignore();
    await tester.pumpAndSettle();
    return _painter(tester).hole!.outerRect;
  }

  testWidgets('a tab scrolled half out of view with its row comes back', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      scrolled(on: TargetPlatform.windows, page: page, header: 100),
    );
    page.jumpTo(110);
    await tester.pump();
    final lit = await light(tester, 'tab');
    expect(tester.getRect(find.text('A tab')).top, greaterThanOrEqualTo(100));
    expect(lit.height, 48 + Space.sm * 2);
  });

  testWidgets('a card under a phone’s pinned tabs, or behind its dock, is '
      'scrolled clear of them', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    const size = 600.0;
    for (final at in [80.0 + 48 + 700 - 20, 80.0 + 48 + 700 + 200 - size]) {
      await tester.pumpWidget(
        scrolled(on: TargetPlatform.android, page: page, dock: 100),
      );
      page.jumpTo(at);
      await tester.pump();
      final lit = await light(tester, 'card');
      expect(lit.top, greaterThanOrEqualTo(48));
      expect(lit.bottom, lessThanOrEqualTo(size - 100));
      expect(lit.height, 200 + Space.sm * 2);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a card with no room for the step beside it goes to the top, '
      'and the step covers its end, not its title', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    for (final (on, top) in [
      (TargetPlatform.android, 48.0),
      (TargetPlatform.windows, 0.0),
    ]) {
      // All of it shows, but in the middle neither side has room.
      for (final at in [800.0, 0.0]) {
        await tester.pumpWidget(
          scrolled(on: on, page: page, dock: 100 * top / 48, height: 430),
        );
        page.jumpTo(at);
        await tester.pump();
        final lit = await light(tester, 'card');
        final step = tester.getRect(find.byType(TourCard));
        expect(lit.top, closeTo(top, 1), reason: '$on from $at');
        expect(step.top, greaterThan(lit.top + Space.xxxl));
        expect(step.overlaps(lit), isTrue);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('a card too tall for the page is lit only where it shows', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      scrolled(on: TargetPlatform.android, page: page, dock: 100, height: 800),
    );
    final lit = await light(tester, 'card');
    expect(lit.top, 48);
    expect(lit.bottom, 600 - 100);
  });

  testWidgets('the count stays whole: a tag that doesn’t fit beside it goes '
      'under it', (tester) async {
    for (final (chapter, scale, under) in [
      ('Files', 1.0, false),
      ('Accounts & Activity', 1.0, true),
      ('Files', 2.0, true),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: SalapiyaTheme.build(
            Brightness.light,
            platform: TargetPlatform.windows,
          ),
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Center(
              child: SizedBox(
                // Wide enough for the test font's square letters.
                width: 460 * scale,
                child: TourCard(
                  step: TourStep(
                    target: 'x',
                    title: 'It',
                    body: 'What it is.',
                    chapter: chapter,
                  ),
                  label: scale == 1 ? 'Sample' : 'Sample data from me',
                  position: 1,
                  count: 10,
                  canGoBack: true,
                  onNext: () {},
                  onBack: () {},
                  onSkip: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final count = find.textContaining(chapter.toUpperCase());
      final text = tester.widget<Text>(count).data!;
      final lines = {
        for (final box
            in tester
                .renderObject<RenderParagraph>(
                  find.descendant(of: count, matching: find.byType(RichText)),
                )
                .getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: text.length),
                ))
          box.top.round(),
      };
      expect(lines, hasLength(1), reason: '$chapter at $scale');
      final at = tester.getRect(count);
      final tag = tester.getRect(find.byType(StatusPill));
      expect(tag.top >= at.bottom, under, reason: '$chapter at $scale');
      // Beside it, the tag stays at the end, by Skip.
      final skip = tester.getRect(find.text('Skip'));
      if (!under) expect(skip.left - tag.right, lessThan(Space.lg));
    }
  });

  testWidgets('high contrast rings the cut-out and edges the card in text', (
    tester,
  ) async {
    await tester.pumpWidget(_app(highContrast: true));
    _start(tester, const GuidedTour(id: 'hc', steps: _read));
    await tester.pumpAndSettle();
    final c = CraftTheme(dark: false, highContrast: true);
    expect(_painter(tester).ring, c.text);
    final box =
        tester
                .widgetList<DecoratedBox>(
                  find.descendant(
                    of: find.byType(TourCard),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .first
                .decoration
            as BoxDecoration;
    expect(box.border, isNotNull);
  });

  for (final (size, steps, windows) in const [
    (Size(1400, 900), 6, false),
    (Size(1400, 900), 6, true),
    (Size(400, 800), 5, false),
  ]) {
    final on = windows ? 'Windows' : 'Android';
    testWidgets('the gallery’s sample tour on $on at ${size.width.toInt()}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ComponentGalleryApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text(on).first);
      await tester.pumpAndSettle();
      final start = find.descendant(
        of: find.byType(ListView).first,
        matching: find.text('Start the sample tour'),
      );
      await tester.scrollUntilVisible(
        start,
        Space.xxxl * 4,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(start);
      await tester.pumpAndSettle();
      // The last two steps are New's chapter, counted on their own.
      expect(find.text('1\u00A0OF\u00A0${steps - 2}'), findsOneWidget);
      expect(find.text('Sample data'), findsOneWidget);
      // On through the read-only steps to Tabs, which taps through.
      while (find.text('Open Activity').evaluate().isEmpty) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Open Activity'));
      await tester.pumpAndSettle();
      expect(find.text('What the tab shows'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open New'));
      await tester.pumpAndSettle();
      expect(find.text('Everything you can log'), findsOneWidget);
      expect(find.text('NEW · 2\u00A0OF\u00A02'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(TourCard), findsNothing);
      expect(find.text('Log income'), findsNothing);
      expect(find.textContaining('Last: finished · Seen: yes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('the stores refuse a record or a draft while a tour runs', () async {
    final f = await LocalFixture.open();
    addTearDown(f.close);
    final before = (await f.store.snapshot()).version;
    final command = await f.command('account', {
      'name': 'Wallet',
      'kind': 'Cash',
      'amount': '100.00',
      'cutoff': '2026-10-14',
    });
    TourGate.set(true);
    try {
      await expectLater(f.store.commit(command), throwsA(isA<TourRefusal>()));
      await expectLater(
        f.store.saveDraft('files:attach', newLocalId(), {'name': 'a.pdf'}),
        throwsA(isA<TourRefusal>()),
      );
    } finally {
      TourGate.set(false);
    }
    expect((await f.store.snapshot()).version, before);
    expect(await f.store.drafts(), isEmpty);
    await f.store.commit(command);
    expect((await f.store.snapshot()).version, greaterThan(before));
  });
}
