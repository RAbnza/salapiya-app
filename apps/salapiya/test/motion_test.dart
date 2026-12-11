import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/cue.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/kit/review.dart' show FormStatus;
import 'package:salapiya/design_system/theme.dart';

// The motion and sound system's first patterns (0.9 plan §10, milestone 4):
// each is instant or still with reduced motion; a rolling amount ends on the
// exact figure and reads only that; hidden amounts never roll; cues respect
// Sounds and Vibration.

Widget harness(
  Widget child, {
  bool reduced = false,
  TargetPlatform platform = TargetPlatform.android,
  bool sounds = true,
  bool vibration = true,
}) => MaterialApp(
  theme: SalapiyaTheme.build(Brightness.light, platform: platform),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: CraftPreferences(
      effects: true,
      sounds: sounds,
      vibration: vibration,
      child: child!,
    ),
  ),
  home: Scaffold(
    body: Align(
      alignment: Alignment.topLeft,
      child: Padding(padding: const EdgeInsets.all(Space.lg), child: child),
    ),
  ),
);

/// What a test's cues asked for.
class RecordedCues implements CueOutput {
  final played = <CueSound>[];
  final haptics = <CueHaptic>[];
  @override
  Future<void> play(CueSound sound) async => played.add(sound);
  @override
  Future<void> haptic(CueHaptic haptic) async => haptics.add(haptic);
}

double scaleOf(WidgetTester tester, Finder of) => tester
    .widget<Transform>(
      find
          .descendant(
            of: find
                .descendant(of: of, matching: find.byType(PressScale))
                .first,
            matching: find.byType(Transform),
          )
          .first,
    )
    .transform
    .entry(0, 0);

/// A total that changes when [step] is tapped, as a save would change it.
class Total extends StatefulWidget {
  const Total({super.key, required this.texts, this.mine = true});
  final List<String> texts;
  final bool mine;
  @override
  State<Total> createState() => TotalState();
}

class TotalState extends State<Total> {
  int i = 0;
  void step() {
    if (widget.mine) MyChange.mark();
    setState(() => i++);
  }

  @override
  Widget build(BuildContext context) => MoneyAmount(
    widget.texts[i],
    size: MoneySize.card,
    textAlign: TextAlign.start,
    roll: true,
  );
}

bool rolling(WidgetTester tester) => find
    .descendant(
      of: find.byType(RollingAmount),
      matching: find.byType(CustomPaint),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  late RecordedCues cues;
  setUp(() {
    cues = RecordedCues();
    Cue.output = cues;
    MyChange.reset();
  });
  tearDown(() => Cue.output = SystemCueOutput());

  group('Press', () {
    final card = SurfaceCard(
      onTap: () {},
      title: 'A card',
      child: const SizedBox(height: Space.xxxl),
    );

    testWidgets('a card sinks to 98% and springs back', (tester) async {
      await tester.pumpWidget(harness(SizedBox(width: 400, child: card)));
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('A card')),
      );
      await tester.pump();
      await tester.pump(Motion.quick);
      expect(scaleOf(tester, find.byType(SurfaceCard)), closeTo(.98, .001));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(scaleOf(tester, find.byType(SurfaceCard)), 1);
    });

    testWidgets('a button sinks to 96%, half that on Windows', (tester) async {
      final button = AppButton('Log payment', onPressed: () {});
      await tester.pumpWidget(harness(button));
      var gesture = await tester.startGesture(
        tester.getCenter(find.text('Log payment')),
      );
      await tester.pump();
      await tester.pump(Motion.quick);
      expect(scaleOf(tester, find.byType(AppButton)), closeTo(.96, .001));
      await gesture.up();
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        harness(button, platform: TargetPlatform.windows),
      );
      await tester.pumpAndSettle();
      gesture = await tester.startGesture(
        tester.getCenter(find.text('Log payment')),
      );
      await tester.pump();
      await tester.pump(Motion.quick);
      expect(scaleOf(tester, find.byType(AppButton)), closeTo(.98, .001));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a scrolling finger lets go at once', (tester) async {
      await tester.pumpWidget(harness(SizedBox(width: 400, child: card)));
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('A card')),
      );
      await tester.pump();
      await tester.pump(Motion.quick);
      await gesture.moveBy(const Offset(0, Space.xl));
      await tester.pumpAndSettle();
      expect(scaleOf(tester, find.byType(SurfaceCard)), 1);
      await gesture.up();
    });

    testWidgets('nothing moves with reduced motion', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        harness(
          AppButton('Log payment', onPressed: () => taps++),
          reduced: true,
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Log payment')),
      );
      await tester.pump();
      await tester.pump(Motion.quick);
      expect(scaleOf(tester, find.byType(AppButton)), 1);
      await gesture.up();
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('Saved', () {
    const saved = FormStatus(
      title: 'Payment logged',
      message: '₱2,500.00 to GLoan · today',
      tone: NoticeTone.success,
    );

    testWidgets('the tick draws, and the success cue plays as it lands', (
      tester,
    ) async {
      await tester.pumpWidget(harness(saved));
      expect(find.byType(SuccessTick), findsOneWidget);
      await tester.pump();
      await tester.pump(Motion.tick * .5);
      expect(cues.played, isEmpty);
      await tester.pumpAndSettle();
      expect(cues.played, [CueSound.success]);
      expect(cues.haptics, [CueHaptic.success]);
    });

    testWidgets('with reduced motion the tick is still and the cue plays at '
        'once', (tester) async {
      await tester.pumpWidget(harness(saved, reduced: true));
      await tester.pump();
      expect(cues.played, [CueSound.success]);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('other tones keep their icon', (tester) async {
      await tester.pumpWidget(
        harness(
          const FormStatus(
            title: 'Could not save',
            message: 'Try again.',
            tone: NoticeTone.error,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SuccessTick), findsNothing);
      expect(cues.played, isEmpty);
    });
  });

  group('Error shake', () {
    Widget field(int trigger, {bool reduced = false}) => harness(
      ErrorShake(
        trigger: trigger,
        child: const HelpTextField(label: 'Amount', helper: 'What you paid.'),
      ),
      reduced: reduced,
    );
    double dx(WidgetTester tester) => tester
        .widget<Transform>(
          find
              .descendant(
                of: find.byType(ErrorShake),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform
        .getTranslation()
        .x;

    testWidgets('shakes each time it is refused, then rests', (tester) async {
      await tester.pumpWidget(field(0));
      await tester.pumpWidget(field(1));
      await tester.pump(Motion.shake * .1);
      expect(dx(tester), isNot(0));
      expect(dx(tester).abs(), lessThanOrEqualTo(Motion.shakeDistance));
      await tester.pumpAndSettle();
      expect(dx(tester), 0);
    });

    testWidgets('stays still with reduced motion', (tester) async {
      await tester.pumpWidget(field(0, reduced: true));
      await tester.pumpWidget(field(1, reduced: true));
      await tester.pump(Motion.shake * .1);
      expect(dx(tester), 0);
    });
  });

  group('Rolling amount', () {
    const before = '₱29,166.65', after = '₱26,666.65';

    testWidgets('my change rolls and ends on the exact figure', (tester) async {
      await tester.pumpWidget(harness(const Total(texts: [before, after])));
      expect(rolling(tester), isFalse);
      tester.state<TotalState>(find.byType(Total)).step();
      await tester.pump();
      await tester.pump(Motion.long * .5);
      expect(rolling(tester), isTrue);
      await tester.pumpAndSettle();
      expect(rolling(tester), isFalse);
      expect(find.text(after), findsOneWidget);
      expect(find.text(before), findsNothing);
    });

    testWidgets('a screen reader hears only the final figure, mid-roll too', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(harness(const Total(texts: [before, after])));
      tester.state<TotalState>(find.byType(Total)).step();
      await tester.pump();
      await tester.pump(Motion.long * .5);
      expect(rolling(tester), isTrue);
      // The figure is one node with the final value; the old one is
      // nowhere, though it's still drawn sliding out.
      expect(
        tester.getSemantics(find.byType(MoneyAmount)).label,
        'Philippine pesos 26,666.65',
      );
      expect(find.bySemanticsLabel(RegExp('29,166')), findsNothing);
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('a change that isn’t mine swaps without rolling', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(const Total(texts: [before, after], mine: false)),
      );
      tester.state<TotalState>(find.byType(Total)).step();
      await tester.pump();
      expect(rolling(tester), isFalse);
      expect(find.text(after), findsOneWidget);
    });

    testWidgets('reduced motion swaps without rolling', (tester) async {
      await tester.pumpWidget(
        harness(const Total(texts: [before, after]), reduced: true),
      );
      tester.state<TotalState>(find.byType(Total)).step();
      await tester.pump();
      expect(rolling(tester), isFalse);
      expect(find.text(after), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('hidden amounts never roll', (tester) async {
      await tester.pumpWidget(
        harness(
          const Total(
            texts: [before, 'Amount hidden', 'Amount hidden', before],
          ),
        ),
      );
      final total = tester.state<TotalState>(find.byType(Total));
      for (var i = 0; i < 3; i++) {
        total.step();
        await tester.pump();
        expect(rolling(tester), isFalse);
      }
      expect(find.text(before), findsOneWidget);
    });

    testWidgets('a total under a form rolls once the form closes', (
      tester,
    ) async {
      await tester.pumpWidget(harness(const Total(texts: [before, after])));
      final total = tester.state<TotalState>(find.byType(Total));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('A form')),
      );
      await tester.pumpAndSettle();
      total.step();
      await tester.pump();
      navigator.pop();
      await tester.pump();
      await tester.pump(Motion.short);
      expect(rolling(tester), isTrue);
      await tester.pumpAndSettle();
      expect(find.text(after), findsOneWidget);
    });
  });

  group('Cue', () {
    testWidgets('Sounds off plays nothing; Vibration off gives no haptic', (
      tester,
    ) async {
      late BuildContext context;
      Future<void> pumpWith({required bool sounds, required bool vibration}) =>
          tester.pumpWidget(
            harness(
              Builder(
                builder: (c) {
                  context = c;
                  return const SizedBox();
                },
              ),
              sounds: sounds,
              vibration: vibration,
            ),
          );

      await pumpWith(sounds: false, vibration: true);
      Cue.saved(context);
      await tester.pump();
      expect(cues.played, isEmpty);
      expect(cues.haptics, [CueHaptic.success]);

      cues.haptics.clear();
      await pumpWith(sounds: true, vibration: false);
      Cue.error(context);
      await tester.pump();
      expect(cues.played, [CueSound.error]);
      expect(cues.haptics, isEmpty);
    });

    testWidgets('Windows has no haptics', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
          platform: TargetPlatform.windows,
        ),
      );
      Cue.saved(context);
      await tester.pump();
      expect(cues.played, [CueSound.success]);
      expect(cues.haptics, isEmpty);
    });

    testWidgets('the real output vibrates only with Vibration on', (
      tester,
    ) async {
      Cue.output = SystemCueOutput(silent: true);
      final calls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          calls.add('${call.arguments}');
        }
        return null;
      });
      messenger.setMockMethodCallHandler(
        const MethodChannel('salapiya/sound'),
        (call) async => call.method == 'sdk' ? 34 : false,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        messenger.setMockMethodCallHandler(
          const MethodChannel('salapiya/sound'),
          null,
        );
      });
      late BuildContext context;
      Widget probe() => Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      );

      await tester.pumpWidget(harness(probe(), vibration: false));
      Cue.saved(context);
      await tester.pump();
      expect(calls, isEmpty);

      await tester.pumpWidget(harness(probe()));
      Cue.saved(context);
      await tester.pump();
      expect(calls, ['HapticFeedbackType.successNotification']);
    });
  });
}
