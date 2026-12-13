import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../design_system/welcome_frame.dart';
import '../local/finance_domain.dart' show LocalRuleException;
import 'connect_step.dart' show connectSteps;
import 'onboarding_actions.dart';
import 'onboarding_data.dart';
import 'records_map.dart';
import 'start_page.dart';

/// Refusals that belong on Display name. Anything else isn't about the name.
const setupNameErrors = ['Enter a display name'];

/// What the profile rule says to a name it won't take. Continue says it too,
/// so a missing name is caught on its own step.
const setupNameNeeded = 'Enter a display name (1–200 characters).';

/// "What do you need from me, and what can wait?" Three steps (0.9, 9.5): a
/// name and a theme, a few questions ([StartQuestions]), then the switches
/// they set ([StartSetup]), where the profile is created.
class ProfileSetupPage extends StatefulWidget {
  const ProfileSetupPage({
    super.key,
    required this.actions,
    this.onDone,
    this.firstStep = 1,
  });
  final OnboardingActions actions;

  /// The step it opens on: 2 for the questions, 3 for Your setup. The
  /// demo's preview and the tests open later steps this way.
  final int firstStep;

  /// Finished. By default every first-run page closes.
  final VoidCallback? onDone;
  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends State<ProfileSetupPage> {
  OnboardingActions get a => widget.actions;
  final name = TextEditingController();
  final nameFocus = FocusNode();

  /// What was showing when this page opened, to go back to on leaving. A
  /// profile that was just removed may have left its own theme on.
  late final ThemeMode started = a.theme;
  late ThemeMode theme = started;
  bool busy = false, allowPop = false;

  /// 1 the name, 2 the questions, 3 Your setup.
  late int step = widget.firstStep;

  /// A build that can connect ends on Connect to Google, a fourth step that
  /// opens with the profile (`ConnectStepPage`).
  int get steps => a.facts().configured ? connectSteps : setupSteps;
  bool get asking => step > 1;
  final answers = <StartAsk, bool>{};
  StartChoices choices = const StartChoices();

  /// On the buttons, to bring them above the keyboard.
  final buttonsKey = GlobalKey();

  /// A first try got part-way, so the name is saved and the next try carries
  /// on from there. It can't change now, and creating again would be refused.
  bool resuming = false;
  String? nameError, error;
  @override
  void initState() {
    super.initState();
    nameFocus.addListener(clearKeyboard);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !asking) nameFocus.requestFocus();
      recheck();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    clearKeyboard();
  }

  /// With the keyboard up for the name, Continue comes up above it, so the
  /// way on is never under the keys.
  void clearKeyboard() {
    if (!nameFocus.hasFocus || MediaQuery.viewInsetsOf(context).bottom == 0) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final buttons = buttonsKey.currentContext;
      if (!mounted || buttons == null) return;
      Scrollable.ensureVisible(
        buttons,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void dispose() {
    name.dispose();
    nameFocus.dispose();
    super.dispose();
  }

  /// Picks up a first run that stopped part-way earlier in this session.
  Future<void> recheck() async {
    final DeviceStart start;
    try {
      start = await a.deviceStart();
    } catch (_) {
      return;
    }
    if (!mounted || !start.unfinished) return;
    setState(() {
      resuming = true;
      // What it chose was saved with the name, so there's nothing to ask.
      step = 1;
      name.text = start.pendingName ?? name.text;
    });
  }

  /// On to the questions. A name the rule would refuse stays here.
  void next() {
    if (busy) return;
    final given = name.text.trim();
    if (given.isEmpty || given.length > 200) {
      setState(() => nameError = setupNameNeeded);
      return;
    }
    nameFocus.unfocus();
    setState(() {
      nameError = null;
      error = null;
      step = 2;
    });
  }

  /// A step back, with nothing lost: the answers and switches stay.
  void back() {
    if (busy) return;
    setState(() {
      error = null;
      step = step > 1 ? step - 1 : 1;
    });
  }

  /// An answer sets its own switch, and only that one.
  void answer(StartAsk ask, bool yes) => setState(() {
    answers[ask] = yes;
    choices = choices.answer(ask, yes);
  });

  Future<void> leave() async {
    if (busy) return;
    // Part-way through, nothing is lost by leaving: it's saved, and Start
    // carries on from it.
    if (!resuming && (name.text.isNotEmpty || theme != started)) {
      final yes = await showAdaptiveModal<bool>(
        context,
        title: 'Discard your changes?',
        body: const Text('Your profile hasn’t been created yet.'),
        primary: const ModalAction(
          'Discard changes',
          value: true,
          destructive: true,
        ),
        secondary: const ModalAction.cancel(label: 'Keep editing'),
      );
      if (yes != true) return;
    }
    if (!mounted) return;
    if (a.theme != started) a.showTheme(started);
    setState(() => allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.maybePop(context);
    });
  }

  Future<void> create() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      nameError = null;
    });
    try {
      if (resuming) {
        await a.resume();
      } else {
        await a.create(name.text, theme, choices);
      }
      if (!mounted) return;
      setState(() {
        allowPop = true;
        busy = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final close = widget.onDone;
        if (close != null) {
          close();
        } else {
          Navigator.of(context).popUntil((r) => r.isFirst);
        }
      });
    } catch (e) {
      final why = e is LocalRuleException
          ? e.message
          : 'Your profile isn’t set up yet. Nothing was lost. Try again.';
      await recheck();
      if (!mounted) return;
      setState(() {
        busy = false;
        if (setupNameErrors.any(why.contains)) {
          // The name is on the first step, so that's where it says so.
          nameError = why;
          step = 1;
        } else {
          error = why;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fields = <Widget>[
      HelpTextField(
        key: const ValueKey('setup-name'),
        label: 'Display name',
        helper: resuming
            ? 'Saved already. You can change it later in Profile.'
            : 'What should Salapiya call you?',
        controller: name,
        focusNode: nameFocus,
        readOnly: resuming,
        enabled: !busy,
        errorText: nameError,
        keyboardType: TextInputType.name,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() => nameError = null),
        onSubmitted: (_) => resuming ? create() : next(),
      ),
      // Once a first try has saved it, the theme can't change here either.
      if (!resuming) ...[
        SizedBox(height: CompactForm.fieldGap(context)),
        Text('Theme', style: text.labelMedium),
        SizedBox(height: CompactForm.innerGap(context) + Space.xs),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: MiniSegmented<ThemeMode>(
            key: const ValueKey('setup-theme'),
            label: 'Theme',
            options: const [
              (ThemeMode.system, 'System'),
              (ThemeMode.light, 'Light'),
              (ThemeMode.dark, 'Dark'),
            ],
            selected: theme,
            onSelected: (mode) {
              if (busy) return;
              setState(() => theme = mode);
              a.showTheme(mode);
            },
          ),
        ),
      ],
      SizedBox(height: CompactForm.groupGap(context)),
      const InlineNotice(
        'Amounts are in pesos and dates follow Manila time. Your '
        'profile is encrypted on this device and works offline. No '
        'accounts are added yet.',
        tone: NoticeTone.neutral,
      ),
      if (error != null) ...[
        SizedBox(height: CompactForm.fieldGap(context)),
        InlineNotice(error!, tone: NoticeTone.error, live: true),
      ],
    ];
    final buttons = Wrap(
      key: buttonsKey,
      alignment: WrapAlignment.end,
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        AppButton.tertiary(
          'Cancel',
          key: const ValueKey('setup-cancel'),
          onPressed: busy ? null : leave,
        ),
        // A first try that stopped part-way already has its answers, so it
        // carries on from here. Otherwise the profile is created on the
        // question.
        if (resuming)
          AppButton(
            'Try again',
            key: const ValueKey('setup-create'),
            icon: Icons.arrow_forward,
            busy: busy,
            onPressed: busy ? null : create,
          )
        else
          AppButton(
            'Continue',
            key: const ValueKey('setup-continue'),
            icon: Icons.arrow_forward,
            onPressed: next,
          ),
      ],
    );
    final form = OverviewCard(
      key: const ValueKey('setup-form'),
      title: 'Your profile',
      fill: true,
      child: CompactForm(
        // Beside a taller map the card's height arrives only as a minimum;
        // the buttons take the bottom of it.
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: fields,
            ),
            Padding(
              padding: EdgeInsets.only(top: CompactForm.groupGap(context)),
              child: buttons,
            ),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Back from a later step is the one before, with nothing lost.
        asking ? back() : leave();
      },
      child: switch (step) {
        2 => StartQuestions(
          key: const ValueKey('setup-step-questions'),
          answers: answers,
          onAnswer: answer,
          onBack: back,
          onContinue: () => setState(() => step = 3),
          steps: steps,
        ),
        3 => StartSetup(
          key: const ValueKey('setup-step-setup'),
          choices: choices,
          answered: StartChoices.fromAnswers(answers),
          onChanged: (next) => setState(() => choices = next),
          onBack: back,
          onCreate: create,
          busy: busy,
          error: error,
          steps: steps,
        ),
        _ => WelcomeFrame(
          key: const ValueKey('setup-step-name'),
          // Part-way, the answers were saved with the name: one step left.
          step: resuming ? null : setupStep(1, steps),
          title: 'Create your profile',
          caption: resuming
              ? 'A name and a theme.'
              : 'A name and a theme. Next, a few questions about what you '
                    'want to keep track of.',
          // One column on both platforms (9.5): the form, then the map
          // folded under it.
          stacked: [
            form,
            const RecordsFold(view: RecordsView.local),
          ],
          child: form,
        ),
      },
    );
  }
}
