import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/app_lock.dart';
import '../app/lock_screen.dart' show PinEntry, pinMessage;
import '../design_system/kit/kit.dart';
import '../design_system/kit/review.dart' show FormStatus;
import '../design_system/theme.dart';

/// Settings › Security (0.9, rule R10): "Who can open Salapiya on this
/// device?" App lock (8, accent) beside How it works (4); on a phone, App
/// lock first.
class SecurityTab extends StatefulWidget {
  const SecurityTab({
    super.key,
    required this.connected,
    required this.onSaveBackup,
    this.lock,
  });

  /// A connected profile can sign in again if the PIN is forgotten.
  final bool connected;

  /// Opens Settings › Backup & Recovery.
  final VoidCallback onSaveBackup;

  /// Stands in for [AppLock.instance] in tests.
  final AppLock? lock;
  @override
  State<SecurityTab> createState() => _SecurityTabState();
}

class _SecurityTabState extends State<SecurityTab> {
  AppLock get lock => widget.lock ?? AppLock.instance;

  @override
  void initState() {
    super.initState();
    // After the first frame: it asks the device what it has set up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(lock.refreshKind());
    });
  }

  Future<void> setUp(PinSetupMode mode) => showPinSetup(
    context,
    lock,
    mode: mode,
    connected: widget.connected,
    onSaveBackup: widget.onSaveBackup,
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lock,
    builder: (context, _) {
      final c = CraftTheme.of(context);
      final text = Theme.of(context).textTheme;
      final on = lock.enabled;
      final kind = lock.kind;
      final bioName = kind?.name ?? platformBiometric;
      final yours = kind?.yours ?? platformYours;
      final appLock = OverviewCard(
        key: const ValueKey('security-app-lock'),
        title: 'App lock',
        caption: on ? 'On for this profile on this device' : 'Off',
        accent: true,
        toggle: AppSwitch(
          key: const ValueKey('security-switch'),
          label: 'App lock',
          value: on,
          onChanged: lock.checking
              ? null
              : (turnOn) => unawaited(
                  setUp(turnOn ? PinSetupMode.turnOn : PinSetupMode.turnOff),
                ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: on
              ? [
                  // Options that differ in effect are a radio list with
                  // what each does (§5 option picker).
                  OptionPicker<Duration>(
                    key: const ValueKey('security-after'),
                    label: 'Lock after',
                    helper: 'It always locks when Salapiya opens.',
                    style: PickerStyle.radio,
                    options: const [
                      PickerOption(
                        value: Duration.zero,
                        label: 'Immediately',
                        description: 'Locks as soon as you leave Salapiya.',
                      ),
                      PickerOption(
                        value: Duration(minutes: 1),
                        label: '1 minute',
                        description: 'A quick look at another app is fine.',
                      ),
                      PickerOption(
                        value: Duration(minutes: 5),
                        label: '5 minutes',
                        description: 'Locks after 5 minutes away.',
                      ),
                      PickerOption(
                        value: Duration(minutes: 15),
                        label: '15 minutes',
                        description: 'Locks after 15 minutes away.',
                      ),
                    ],
                    value: lock.after,
                    onChanged: (d) => unawaited(lock.setAfter(d)),
                  ),
                  const SizedBox(height: Space.md),
                  SwitchRow(
                    label: 'Unlock with $bioName',
                    switchKey: const ValueKey('security-biometrics'),
                    note: kind == null
                        ? !kIsWeb && Platform.isWindows
                              ? 'Set up Windows Hello in Windows Settings to '
                                    'use it here.'
                              : 'Add a fingerprint in your phone’s settings '
                                    'to use it here.'
                        : kind == BiometricKind.windowsHello
                        ? 'Windows Hello may also take your Windows PIN.'
                        : 'Only a fingerprint: your phone’s own PIN doesn’t '
                              'open Salapiya.',
                    value: lock.biometricsOn && kind != null,
                    onChanged: kind == null
                        ? null
                        : (v) => unawaited(lock.setBiometrics(v)),
                  ),
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      AppButton.secondary(
                        'Change PIN',
                        key: const ValueKey('security-change'),
                        icon: Icons.pin_outlined,
                        onPressed: () => unawaited(setUp(PinSetupMode.change)),
                      ),
                      AppButton.secondary(
                        'Lock now',
                        key: const ValueKey('security-lock-now'),
                        icon: Icons.lock_outline,
                        onPressed: lock.lockNow,
                      ),
                    ],
                  ),
                ]
              : [
                  Text(
                    'A 6-digit PIN, with $yours if you like, keeps people '
                    'out of Salapiya on this device.',
                    style: text.bodyMedium?.copyWith(color: c.secondary),
                  ),
                ],
        ),
      );
      final how = OverviewCard(
        key: const ValueKey('security-how'),
        title: 'How it works',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FactRow(
              'Locks',
              'Every time Salapiya opens, after the time away you chose, and '
                  'with Lock now',
            ),
            const FactRow(
              'While locked',
              'Sync, reminders and downloads keep going. Links and '
                  'notifications you tap open after you unlock',
            ),
            const FactRow(
              'Doesn’t change',
              'How your records are encrypted. App lock only keeps people '
                  'out of the app',
            ),
            const FactRow(
              'Kept',
              'On this device only. Never in a backup or synced: set it on '
                  'each device',
            ),
            FactRow(
              'If you forget',
              widget.connected
                  ? 'Use $yours, or sign in with Google again'
                  : 'Use $yours. Without it, remove this profile here and '
                        'restore a backup',
            ),
          ],
        ),
      );
      return DashboardGrid(
        key: const ValueKey('security-grid'),
        cards: isDesktop(context) ? [(appLock, 8, 12), (how, 4, 12)] : null,
        stacked: [appLock, how],
      );
    },
  );
}

/// What this platform calls it before the device says.
/// "your fingerprint" or "Windows Hello", before the device says.
String get platformYours =>
    !kIsWeb && Platform.isWindows ? 'Windows Hello' : 'your fingerprint';

String get platformBiometric =>
    !kIsWeb && Platform.isWindows ? 'Windows Hello' : 'fingerprint';

enum PinSetupMode { turnOn, change, newPin, turnOff }

enum _Step { current, choose, confirm, biometrics, saved }

/// After Forgot PIN let me in: choose a new PIN. Leaving keeps the old one.
Future<void> chooseNewPin(BuildContext context) =>
    showPinSetup(context, AppLock.instance, mode: PinSetupMode.newPin);

/// Set up App lock (picked 13 Dec): one modal, a dialog on Windows and a
/// sheet on a phone, in steps. Also Change PIN, Choose a new PIN and
/// turning the lock off, which ask for the current PIN first.
Future<void> showPinSetup(
  BuildContext context,
  AppLock lock, {
  required PinSetupMode mode,
  bool connected = true,
  VoidCallback? onSaveBackup,
}) => showAdaptiveModal<void>(
  context,
  title: switch (mode) {
    PinSetupMode.turnOn => 'Set up App lock',
    PinSetupMode.change => 'Change PIN',
    PinSetupMode.newPin => 'Choose a new PIN',
    PinSetupMode.turnOff => 'Turn off App lock',
  },
  purpose: ModalPurpose.choice,
  body: _PinSetupBody(
    lock: lock,
    mode: mode,
    connected: connected,
    onSaveBackup: onSaveBackup,
  ),
  primary: null,
  secondary: const ModalAction.cancel(label: 'Close'),
);

class _PinSetupBody extends StatefulWidget {
  const _PinSetupBody({
    required this.lock,
    required this.mode,
    required this.connected,
    required this.onSaveBackup,
  });
  final AppLock lock;
  final PinSetupMode mode;
  final bool connected;
  final VoidCallback? onSaveBackup;
  @override
  State<_PinSetupBody> createState() => _PinSetupBodyState();
}

class _PinSetupBodyState extends State<_PinSetupBody> {
  AppLock get lock => widget.lock;
  PinSetupMode get mode => widget.mode;
  late _Step step = switch (mode) {
    PinSetupMode.change || PinSetupMode.turnOff => _Step.current,
    _ => _Step.choose,
  };
  String? first;
  String? problem;
  bool working = false;

  /// Fingerprint or Windows Hello, read when Set up opens.
  BiometricKind? kind;

  @override
  void initState() {
    super.initState();
    kind = lock.kind;
    if (mode == PinSetupMode.turnOn) {
      unawaited(
        lock.refreshKind().then((k) {
          if (mounted) setState(() => kind = k);
        }),
      );
    }
  }

  List<_Step> get steps => switch (mode) {
    PinSetupMode.turnOn => [
      _Step.choose,
      _Step.confirm,
      if (kind != null) _Step.biometrics,
    ],
    PinSetupMode.change => [_Step.current, _Step.choose, _Step.confirm],
    PinSetupMode.newPin => [_Step.choose, _Step.confirm],
    PinSetupMode.turnOff => [_Step.current],
  };

  void go(_Step next) => setState(() {
    step = next;
    problem = null;
  });

  Future<String?> current(String pin) async {
    final outcome = await lock.tryPin(pin);
    if (!outcome.right) return pinMessage(outcome);
    await passed();
    return null;
  }

  /// The current PIN (or fingerprint, or Windows Hello) checked.
  Future<void> passed() async {
    if (mode == PinSetupMode.turnOff) {
      setState(() => working = true);
      await lock.turnOff();
      if (mounted) setState(() => working = false);
      go(_Step.saved);
    } else {
      go(_Step.choose);
    }
  }

  Future<void> biometricCurrent() async {
    if (await lock.biometrics.check()) await passed();
  }

  Future<String?> chosen(String pin) async {
    first = pin;
    go(_Step.confirm);
    return null;
  }

  Future<String?> confirmed(String pin) async {
    if (pin != first) {
      return 'The PINs don’t match. Enter it again, or choose another.';
    }
    setState(() => working = true);
    try {
      await lock.setPin(pin);
    } catch (_) {
      if (mounted) setState(() => working = false);
      return 'That didn’t save. Your PIN hasn’t changed. Try again.';
    }
    if (!mounted) return null;
    setState(() => working = false);
    go(
      mode == PinSetupMode.turnOn && kind != null
          ? _Step.biometrics
          : _Step.saved,
    );
    return null;
  }

  Future<void> useBiometrics() async {
    setState(() => working = true);
    final ok = await lock.setBiometrics(true);
    if (!mounted) return;
    setState(() => working = false);
    if (ok) {
      go(_Step.saved);
    } else {
      setState(
        () => problem =
            'That didn’t work. You can turn it on later in Settings › '
            'Security.',
      );
    }
  }

  String get heading => switch (step) {
    _Step.current => 'Enter your current PIN',
    _Step.choose => 'Choose a 6-digit PIN',
    _Step.confirm => 'Enter it again',
    _Step.biometrics => 'Unlock with ${kind?.name ?? platformBiometric} too?',
    _Step.saved => '',
  };

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final all = steps;
    final at = all.indexOf(step);
    final children = <Widget>[];
    if (step == _Step.saved) {
      final (title, message) = switch (mode) {
        PinSetupMode.turnOn => (
          'App lock is on',
          'Salapiya locks every time it opens, and after 1 minute away. '
              'Change that in Settings › Security.',
        ),
        PinSetupMode.change || PinSetupMode.newPin => (
          'PIN changed',
          'Use the new PIN from now on, on this device.',
        ),
        PinSetupMode.turnOff => (
          'App lock is off',
          'Salapiya opens without a PIN on this device.',
        ),
      };
      children.add(
        FormStatus(
          key: const ValueKey('pin-setup-saved'),
          title: title,
          message: message,
          tone: NoticeTone.success,
        ),
      );
    } else {
      if (all.length > 1) {
        children.add(
          Text(
            'Step ${at + 1} of ${all.length}',
            key: const ValueKey('pin-setup-step'),
            style: text.labelMedium?.copyWith(color: c.secondary),
          ),
        );
        children.add(const SizedBox(height: Space.xs));
      }
      children.add(
        Semantics(header: true, child: Text(heading, style: text.titleMedium)),
      );
      children.add(const SizedBox(height: Space.md));
      if (mode == PinSetupMode.turnOn && step == _Step.choose) {
        children.add(
          InlineNotice(
            widget.connected
                ? 'If you forget it, use ${kind?.yours ?? platformYours} '
                      'or sign in with Google again. App lock keeps people '
                      'out of Salapiya on this device; it doesn’t change how '
                      'your records are encrypted.'
                : 'This profile is only on this device. If you forget the '
                      'PIN without ${kind?.yours ?? platformYours} on, the '
                      'only way back in is to remove the profile here and '
                      'restore a backup. Save one first.',
            tone: widget.connected
                ? NoticeTone.information
                : NoticeTone.warning,
            action: widget.connected || widget.onSaveBackup == null
                ? null
                : CardLink(
                    'Save a backup',
                    key: const ValueKey('pin-setup-backup'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onSaveBackup!();
                    },
                  ),
          ),
        );
        children.add(const SizedBox(height: Space.lg));
      }
      if (step == _Step.biometrics) {
        children.add(
          Text(
            kind == BiometricKind.windowsHello
                ? 'Windows Hello opens it with your face, fingerprint or '
                      'Windows PIN, whichever Windows has set up.'
                : 'Your fingerprint opens it. Your phone’s own PIN doesn’t.',
            style: text.bodyMedium?.copyWith(color: c.secondary),
          ),
        );
        if (problem != null) {
          children.add(const SizedBox(height: Space.sm));
          children.add(
            InlineNotice(problem!, tone: NoticeTone.warning, live: true),
          );
        }
        children.add(const SizedBox(height: Space.lg));
        children.add(
          ButtonPair(
            first: AppButton(
              'Use ${kind?.name ?? platformBiometric}',
              key: const ValueKey('pin-setup-biometric'),
              icon: kind == BiometricKind.windowsHello
                  ? Icons.face_outlined
                  : Icons.fingerprint,
              busy: working,
              onPressed: working ? null : useBiometrics,
            ),
            second: AppButton.secondary(
              'Not now',
              key: const ValueKey('pin-setup-skip'),
              onPressed: working ? null : () => go(_Step.saved),
            ),
          ),
        );
      } else {
        children.add(
          Center(
            child: PinEntry(
              key: ValueKey('pin-setup-${step.name}'),
              enabled: !working,
              onComplete: switch (step) {
                _Step.current => current,
                _Step.choose => chosen,
                _ => confirmed,
              },
              biometric: step == _Step.current && lock.biometricsOn
                  ? lock.kind
                  : null,
              onBiometric: step == _Step.current && lock.biometricsOn
                  ? () => unawaited(biometricCurrent())
                  : null,
            ),
          ),
        );
        if (step == _Step.confirm) {
          children.add(
            Center(
              child: AppButton.tertiary(
                'Choose another PIN',
                key: const ValueKey('pin-setup-again'),
                onPressed: working ? null : () => go(_Step.choose),
              ),
            ),
          );
        }
      }
    }
    // Each step is a different height; the dialog eases to the next one
    // rather than jumping and centring again (0.9, 9.7).
    return AnimatedSize(
      duration: Motion.of(context, Motion.short),
      curve: Motion.enter,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}
