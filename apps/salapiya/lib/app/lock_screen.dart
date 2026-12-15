import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/cue.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../design_system/craft.dart' show BrandMark;
import 'app_lock.dart';

/// What Forgot PIN can ask of the profile: a fresh Google sign-in with its
/// own account, or removing it from this device.
abstract interface class LockAccount {
  /// Connected to Google, so Forgot PIN can sign in again.
  bool get connected;

  /// Changes waiting to sync, said before removing.
  int get waiting;

  /// A fresh sign-in with this profile's Google account. Null once it's
  /// checked, otherwise why not.
  Future<String?> signInAgain();
  Future<void> cancelSignIn();

  /// Removes the profile from this device (a backup brings it back).
  Future<void> removeProfile();
}

/// The demo's: nothing to sign in to or remove.
class DemoLockAccount implements LockAccount {
  const DemoLockAccount();
  @override
  bool get connected => false;
  @override
  int get waiting => 0;
  @override
  Future<String?> signInAgain() async => 'The demo can’t sign in.';
  @override
  Future<void> cancelSignIn() async {}
  @override
  Future<void> removeProfile() async {}
}

/// Opens Set up App lock or Change PIN once Forgot PIN has let me in;
/// Settings › Security supplies it.
typedef ChooseNewPin = Future<void> Function(BuildContext context);

/// Opens [profile]'s lock on [AppLock.instance] before [child] is built,
/// and closes it with the profile. Until the lock is read it shows the
/// opening screen's canvas, so the app never paints first.
class ProfileLock extends StatefulWidget {
  const ProfileLock({
    super.key,
    required this.profile,
    required this.account,
    required this.child,
    this.chooseNewPin,
  });
  final String profile;
  final LockAccount account;
  final Widget child;
  final ChooseNewPin? chooseNewPin;
  @override
  State<ProfileLock> createState() => _ProfileLockState();
}

class _ProfileLockState extends State<ProfileLock> {
  late final AppLock lock = AppLock.instance;
  late bool ready = lock.profile == widget.profile && lock.ready;

  @override
  void initState() {
    super.initState();
    if (ready) return;
    unawaited(
      lock.open(widget.profile).whenComplete(() {
        if (mounted) setState(() => ready = true);
      }),
    );
  }

  @override
  void dispose() {
    final profile = widget.profile;
    // After this frame: closing tells the title bar, which can't rebuild
    // while this tree is being taken down.
    scheduleMicrotask(() {
      if (lock.profile == profile) lock.close();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ready
      ? AppLockGate(
          lock: lock,
          account: widget.account,
          chooseNewPin: widget.chooseNewPin,
          child: widget.child,
        )
      : ColoredBox(color: CraftTheme.of(context).canvas);
}

/// The lock in front of the app: at launch it stands in for [child] until
/// unlocked; later locks (time away, Lock now) cover whatever is open with
/// a [LockRoute], so a page and its draft stay underneath.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.lock,
    required this.account,
    required this.child,
    this.chooseNewPin,
  });
  final AppLock lock;
  final LockAccount account;
  final Widget child;
  final ChooseNewPin? chooseNewPin;
  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  /// [child] has been built: later locks use the route.
  late bool started = !widget.lock.locked;

  /// The launch lock fading out over the newly built app.
  bool leaving = false;
  LockRoute? route;
  NavigatorState? navigator;

  @override
  void initState() {
    super.initState();
    widget.lock.addListener(changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    navigator = Navigator.maybeOf(context);
  }

  void changed() {
    if (!mounted) return;
    final lock = widget.lock;
    if (!started) {
      if (!lock.locked) {
        setState(() {
          started = true;
          leaving = true;
        });
      }
      return;
    }
    if (lock.locked && route == null) {
      final nav = navigator;
      if (nav == null) return;
      // Lock now fades in; a lock set while away is already there when I
      // come back.
      final next = LockRoute(
        fadeIn: !lock.lockedAway,
        builder: (_) => LockScreen(lock: lock, account: widget.account),
      );
      route = next;
      lock.covered(true);
      nav.push(next);
    } else if (!lock.locked && route != null) {
      final done = route!;
      route = null;
      done.dismiss().then((_) {
        // Gone: held shortcuts and links run with nothing over them.
        widget.lock.covered(false);
        afterUnlock();
      });
    }
  }

  /// Forgot PIN let me in: choose a new PIN.
  void afterUnlock() {
    if (!mounted || !widget.lock.newPinWanted) return;
    widget.lock.newPinWanted = false;
    final choose = widget.chooseNewPin;
    final at = navigator?.context;
    if (choose != null && at != null && at.mounted) unawaited(choose(at));
  }

  @override
  void dispose() {
    widget.lock.removeListener(changed);
    widget.lock.covered(false, release: false);
    final open = route, nav = navigator;
    if (open != null && nav != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (open.isActive) nav.removeRoute(open);
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = LockScreen(lock: widget.lock, account: widget.account);
    if (!started) return screen;
    if (!leaving) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        _LockFade(
          shown: false,
          onGone: () {
            if (!mounted) return;
            setState(() => leaving = false);
            afterUnlock();
          },
          child: screen,
        ),
      ],
    );
  }
}

/// Fades the lock in or out over [Motion.short], timed from the frame after
/// it's built (`afterThisFrame`). Instant with reduced motion.
class _LockFade extends StatefulWidget {
  const _LockFade({
    required this.shown,
    required this.child,
    this.onShown,
    this.onGone,
    this.startShown = false,
  });
  final bool shown;

  /// Fully there from the first frame (a lock set while away).
  final bool startShown;
  final Widget child;
  final VoidCallback? onShown, onGone;
  @override
  State<_LockFade> createState() => _LockFadeState();
}

class _LockFadeState extends State<_LockFade>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    value: widget.shown && !widget.startShown ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    afterThisFrame(() {
      if (!mounted) return;
      if (widget.startShown && widget.shown) {
        widget.onShown?.call();
      } else {
        run(widget.shown);
      }
    });
  }

  @override
  void didUpdateWidget(_LockFade old) {
    super.didUpdateWidget(old);
    if (old.shown != widget.shown) afterThisFrame(() => run(widget.shown));
  }

  Future<void> run(bool shown) async {
    if (!mounted) return;
    final d = Motion.of(
      context,
      shown ? Motion.short : Motion.exitOf(Motion.short),
    );
    controller.duration = d;
    final target = shown ? 1.0 : 0.0;
    if (d == Duration.zero) {
      controller.value = target;
    } else {
      await controller
          .animateTo(target, curve: shown ? Motion.enter : Motion.exit)
          .orCancel
          .catchError((Object _) {});
    }
    if (!mounted) return;
    (shown ? widget.onShown : widget.onGone)?.call();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !widget.shown,
    child: FadeTransition(opacity: controller, child: widget.child),
  );
}

/// A later lock over whatever is open. It isn't opaque while it fades in or
/// out, then it is, so nothing under it paints. Back and Esc never reach the
/// pages under it; Back on Android leaves the app.
class LockRoute extends PageRoute<void> {
  LockRoute({required this.builder, required this.fadeIn})
    : super(settings: const RouteSettings(name: 'lock'));
  final WidgetBuilder builder;
  final bool fadeIn;
  final _shown = ValueNotifier(true);
  Completer<void>? _gone;

  @override
  bool get opaque => false;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Duration get reverseTransitionDuration => Duration.zero;

  void _cover(bool on) {
    if (overlayEntries.isNotEmpty) overlayEntries.first.opaque = on;
  }

  /// Fades out, then leaves the navigator.
  Future<void> dismiss() {
    final gone = _gone ??= Completer<void>();
    _cover(false);
    _shown.value = false;
    return gone.future;
  }

  void _removed() {
    if (isActive) navigator?.removeRoute(this);
    if (!(_gone?.isCompleted ?? true)) _gone!.complete();
  }

  @override
  void dispose() {
    _shown.dispose();
    if (!(_gone?.isCompleted ?? true)) _gone!.complete();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !kIsWeb && Platform.isAndroid) SystemNavigator.pop();
    },
    child: BlockSemantics(
      child: ValueListenableBuilder<bool>(
        valueListenable: _shown,
        builder: (context, shown, child) => _LockFade(
          shown: shown,
          startShown: !fadeIn,
          onShown: () => _cover(true),
          onGone: _removed,
          child: child!,
        ),
        child: Builder(builder: builder),
      ),
    ),
  );
}

/// "Salapiya is locked": the mark, the PIN pad (and fingerprint or Windows
/// Hello) and Forgot PIN. No name, picture, amount or record.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.lock, required this.account});
  final AppLock lock;
  final LockAccount account;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  AppLock get lock => widget.lock;
  Timer? ticker;
  bool prompted = false;
  late final AppLifecycleListener returns = AppLifecycleListener(
    onResume: promptOnce,
  );

  @override
  void initState() {
    super.initState();
    lock.addListener(changed);
    returns;
    tick();
    // The fingerprint or Windows Hello prompt opens by itself once, when
    // the lock is on screen.
    afterThisFrame(() {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) promptOnce();
    });
  }

  void changed() {
    if (mounted) setState(() {});
  }

  void promptOnce() {
    if (prompted || !mounted || !lock.locked) return;
    if (!lock.biometricsOn) return;
    prompted = true;
    unawaited(lock.tryBiometrics());
  }

  /// Keeps "Try again in 0:28" counting while a wait runs.
  void tick() {
    ticker?.cancel();
    if (lock.waitLeft() == Duration.zero) return;
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (lock.waitLeft() == Duration.zero) ticker?.cancel();
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    returns.dispose();
    lock.removeListener(changed);
    super.dispose();
  }

  Future<String?> submit(String pin) async {
    final outcome = await lock.tryPin(pin);
    if (outcome.right) return null;
    tick();
    return pinMessage(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final kind = lock.biometricsOn ? lock.kind : null;
    final wait = lock.waitLeft();
    final entry = PinEntry(
      key: const ValueKey('lock-pin'),
      onComplete: submit,
      enabled: wait == Duration.zero && !lock.checking,
      note: wait == Duration.zero ? null : waitLine(wait),
      // Read out when the wait starts and every 10 seconds, not each tick.
      noteSpoken: wait == Duration.zero
          ? null
          : waitLine(
              Duration(seconds: (wait.inMilliseconds / 10000).ceil() * 10),
            ),
      biometric: kind,
      onBiometric: kind == null ? null : () => unawaited(lock.tryBiometrics()),
    );
    final forgot = AppButton.tertiary(
      'Forgot PIN?',
      key: const ValueKey('lock-forgot'),
      onPressed: () => unawaited(showForgotPin(context, lock, widget.account)),
    );
    final subtitle = kind == null
        ? 'Enter your PIN'
        : 'Enter your PIN, or use ${kind.yours}';
    final heading = [
      Semantics(
        header: true,
        child: Text(
          'Salapiya is locked',
          key: const ValueKey('lock-title'),
          textAlign: TextAlign.center,
          style: text.headlineSmall,
        ),
      ),
      const SizedBox(height: Space.xs),
      Text(
        subtitle,
        textAlign: TextAlign.center,
        style: text.bodyMedium?.copyWith(color: c.secondary),
      ),
    ];
    final split =
        isDesktop(context) && WidthClass.of(context) != WidthClass.compact;
    Widget scroll(Widget child) => LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(Space.xl),
              child: child,
            ),
          ),
        ),
      ),
    );
    final Widget body;
    if (split) {
      // Windows (picked 13 Dec): the mark and the words on a brand panel,
      // the PIN on the right.
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              key: const ValueKey('lock-brand-panel'),
              decoration: BoxDecoration(
                color: c.surface,
                border: BorderDirectional(end: BorderSide(color: c.divider)),
              ),
              child: scroll(
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: Space.xxxl + Space.lg),
                    const SizedBox(height: Space.lg),
                    ...heading,
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: scroll(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  entry,
                  const SizedBox(height: Space.md),
                  forgot,
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      body = scroll(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: Space.xxxl),
            const SizedBox(height: Space.md),
            ...heading,
            const SizedBox(height: Space.xl),
            entry,
            const SizedBox(height: Space.md),
            forgot,
          ],
        ),
      );
    }
    return Material(
      key: const ValueKey('lock-screen'),
      color: c.canvas,
      child: SafeArea(child: body),
    );
  }
}

/// What a wrong PIN says.
String pinMessage(PinOutcome outcome) {
  if (outcome.wait > Duration.zero) {
    return outcome.checked
        ? 'Wrong PIN. ${waitLine(outcome.wait)}'
        : waitLine(outcome.wait);
  }
  final left = outcome.triesLeft;
  return left == 1
      ? 'Wrong PIN. 1 try left before a wait.'
      : 'Wrong PIN. $left tries left before a wait.';
}

/// "Try again in 0:28" (or "in 1:04:00" past an hour, which a wait never
/// reaches).
String waitLine(Duration wait) {
  final s = wait.inSeconds + (wait.inMilliseconds % 1000 > 0 ? 1 : 0);
  final m = s ~/ 60, rest = s % 60;
  return 'Try again in $m:${rest.toString().padLeft(2, '0')}.';
}

/// Six dots, a message line and the pad. Typing digits and Backspace work
/// too. A full PIN goes to [onComplete]; words back mean refused: the dots
/// shake with the error cue, clear, and the words fade in.
class PinEntry extends StatefulWidget {
  const PinEntry({
    super.key,
    required this.onComplete,
    this.enabled = true,
    this.note,
    this.noteSpoken,
    this.biometric,
    this.onBiometric,
    this.autofocus = true,
  });

  /// Null when the PIN is taken; otherwise what to say.
  final Future<String?> Function(String pin) onComplete;
  final bool enabled;

  /// A wait counting down, in place of the words a refusal gave.
  final String? note;

  /// What a screen reader hears of [note], which changes less often.
  final String? noteSpoken;
  final BiometricKind? biometric;
  final VoidCallback? onBiometric;
  final bool autofocus;
  @override
  State<PinEntry> createState() => PinEntryState();
}

class PinEntryState extends State<PinEntry> {
  String pin = '';
  String? error;
  int shakes = 0;
  bool busy = false;

  /// Starts over (Set up's next step).
  void reset() => setState(() {
    pin = '';
    error = null;
  });

  bool get open => widget.enabled && !busy;

  @override
  void didUpdateWidget(PinEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The wait is over: its words go with it.
    if (oldWidget.note != null && widget.note == null) error = null;
  }

  void add(String digit) {
    if (!open || pin.length >= AppLock.pinLength) return;
    setState(() {
      pin += digit;
      error = null;
    });
    if (pin.length == AppLock.pinLength) unawaited(submit());
  }

  void back() {
    if (!open || pin.isEmpty) return;
    setState(() => pin = pin.substring(0, pin.length - 1));
  }

  Future<void> submit() async {
    setState(() => busy = true);
    final said = await widget.onComplete(pin);
    if (!mounted) return;
    setState(() {
      busy = false;
      pin = '';
      if (said != null) {
        error = said;
        shakes++;
      }
    });
    if (said != null) Cue.error(context);
  }

  KeyEventResult key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      back();
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null && RegExp(r'^\d$').hasMatch(ch)) {
      add(ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    // A running wait counts down in place of what the refusal said.
    final line = widget.note ?? error;
    final (errorInk, _) = c.tone(NoticeTone.error);
    return Focus(
      autofocus: widget.autofocus,
      onKeyEvent: key,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ErrorShake(
            trigger: shakes,
            child: PinDots(filled: busy ? AppLock.pinLength : pin.length),
          ),
          const SizedBox(height: Space.md),
          // Two lines kept, so the pad never jumps.
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (text.bodyMedium?.fontSize ?? Space.lg) * 2.8,
            ),
            child: AnimatedOpacity(
              opacity: line == null ? 0 : 1,
              duration: Motion.of(context, Motion.short),
              curve: Motion.enter,
              child: Semantics(
                liveRegion: true,
                child: Text(
                  line ?? '',
                  semanticsLabel: widget.note == null
                      ? null
                      : widget.noteSpoken ?? widget.note,
                  key: const ValueKey('pin-message'),
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(
                    color: error != null ? errorInk : c.secondary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
          PinPad(
            enabled: open,
            onDigit: add,
            onBack: back,
            biometric: widget.biometric,
            onBiometric: widget.onBiometric,
          ),
        ],
      ),
    );
  }
}

/// Filled for each digit entered.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.filled});
  final int filled;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return Semantics(
      label: '$filled of ${AppLock.pinLength} digits entered',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < AppLock.pinLength; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              child: Container(
                key: ValueKey('pin-dot-$i'),
                width: Space.md,
                height: Space.md,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < filled ? c.text : null,
                  border: Border.all(color: i < filled ? c.text : c.border),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 1–9, then fingerprint or Windows Hello (or nothing), 0 and Delete.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBack,
    this.enabled = true,
    this.biometric,
    this.onBiometric,
  });
  final ValueChanged<String> onDigit;
  final VoidCallback onBack;
  final bool enabled;
  final BiometricKind? biometric;
  final VoidCallback? onBiometric;

  @override
  Widget build(BuildContext context) {
    final size = Density.of(context)
        ? Space.xxxl + Space.sm
        : Space.xxxl + Space.lg;
    Widget digit(String d) => _PadKey(
      key: ValueKey('pin-key-$d'),
      size: size,
      label: d,
      onTap: enabled ? () => onDigit(d) : null,
      child: Text(
        d,
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
    final bio = biometric;
    Widget row(List<Widget> keys) => Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, k) in keys.indexed) ...[
            if (i > 0) const SizedBox(width: Space.lg),
            k,
          ],
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([digit('1'), digit('2'), digit('3')]),
        row([digit('4'), digit('5'), digit('6')]),
        row([digit('7'), digit('8'), digit('9')]),
        row([
          bio == null || onBiometric == null
              ? SizedBox(width: size, height: size)
              : _PadKey(
                  key: const ValueKey('pin-key-biometric'),
                  size: size,
                  label: 'Unlock with ${bio.name}',
                  onTap: onBiometric,
                  child: Icon(
                    bio == BiometricKind.fingerprint
                        ? Icons.fingerprint
                        : Icons.face_outlined,
                  ),
                ),
          digit('0'),
          _PadKey(
            key: const ValueKey('pin-key-back'),
            size: size,
            label: 'Delete digit',
            onTap: enabled ? onBack : null,
            plain: true,
            child: const Icon(Icons.backspace_outlined),
          ),
        ]),
      ],
    );
  }
}

class _MaybeTooltip extends StatelessWidget {
  const _MaybeTooltip({required this.message, required this.child});
  final String? message;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      message == null ? child : Tooltip(message: message, child: child);
}

class _PadKey extends StatelessWidget {
  const _PadKey({
    super.key,
    required this.size,
    required this.label,
    required this.onTap,
    required this.child,
    this.plain = false,
  });
  final double size;
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  /// Delete has no fill, as the digits' pad on a phone.
  final bool plain;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: _MaybeTooltip(
        message: label.length > 1 ? label : null,
        child: Opacity(
          opacity: onTap == null ? .5 : 1,
          child: Pressable(
            onTap: onTap,
            radius: Radii.pill,
            color: plain ? null : c.subtle,
            border: c.highContrast && !plain ? Border.all(color: c.text) : null,
            child: SizedBox(
              width: size,
              height: size,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(color: c.text),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Forgot PIN: fingerprint or Windows Hello when it's on, a fresh Google
/// sign-in on a connected profile, otherwise removing the profile here and
/// restoring a backup.
Future<void> showForgotPin(
  BuildContext context,
  AppLock lock,
  LockAccount account,
) => showAdaptiveModal<void>(
  context,
  title: 'Forgot your PIN?',
  purpose: ModalPurpose.choice,
  body: _ForgotBody(lock: lock, account: account),
  primary: null,
  secondary: const ModalAction.cancel(label: 'Close'),
);

class _ForgotBody extends StatefulWidget {
  const _ForgotBody({required this.lock, required this.account});
  final AppLock lock;
  final LockAccount account;
  @override
  State<_ForgotBody> createState() => _ForgotBodyState();
}

class _ForgotBodyState extends State<_ForgotBody> {
  bool signingIn = false;
  String? problem;

  @override
  void dispose() {
    if (signingIn) unawaited(widget.account.cancelSignIn());
    super.dispose();
  }

  void done() {
    widget.lock.newPinWanted = true;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> biometric() async {
    setState(() => problem = null);
    if (await widget.lock.tryBiometrics()) {
      done();
    } else if (mounted) {
      setState(() => problem = 'That didn’t unlock it. Try again.');
    }
  }

  Future<void> google() async {
    setState(() {
      signingIn = true;
      problem = null;
    });
    widget.lock.forgotSignIn = true;
    String? why;
    try {
      why = await widget.account.signInAgain();
    } catch (_) {
      why = 'Sign-in didn’t finish. Check your connection and try again.';
    }
    if (!mounted) return;
    if (why == null) {
      signingIn = false;
      await widget.lock.unlockedBySignIn();
      done();
      return;
    }
    widget.lock.forgotSignIn = false;
    setState(() {
      signingIn = false;
      problem = why;
    });
  }

  Future<void> remove() async {
    final waiting = widget.account.waiting;
    final yes = await showTypedConfirmation(
      context,
      title: 'Remove this profile from this device?',
      body: [
        'This profile is on this device only, so there’s no other copy to '
            'get back from Salapiya.',
        if (waiting > 0)
          waiting == 1
              ? '1 waiting change will be lost.'
              : '$waiting waiting changes will be lost.',
        'All records, drafts and encrypted file copies on this device go. '
            'Then choose Restore from backup, with the backup and its '
            'recovery secret.',
      ].join('\n\n'),
      phrase: 'REMOVE LOCAL',
      action: 'Remove profile',
    );
    if (!yes || !mounted) return;
    final nav = Navigator.of(context);
    try {
      await widget.account.removeProfile();
      if (nav.mounted) nav.pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => problem =
              'Removal didn’t finish. Open Salapiya again to carry on.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final lock = widget.lock, account = widget.account;
    final kind = lock.biometricsOn ? lock.kind : null;
    final paragraphs = <Widget>[];
    final buttons = <Widget>[];
    if (kind != null) {
      paragraphs.add(Text('Unlock with ${kind.name}, then choose a new PIN.'));
      buttons.add(
        AppButton(
          'Unlock with ${kind.name}',
          key: const ValueKey('forgot-biometric'),
          icon: kind == BiometricKind.fingerprint
              ? Icons.fingerprint
              : Icons.face_outlined,
          onPressed: signingIn ? null : biometric,
          expand: !isDesktop(context),
        ),
      );
    }
    if (account.connected) {
      paragraphs.add(
        Text(
          'Sign in with Google again, with the account this profile uses. '
          'Then choose a new PIN. This needs a connection.',
        ),
      );
      buttons.add(
        AppButton(
          kind == null ? 'Sign in with Google' : 'Sign in with Google instead',
          key: const ValueKey('forgot-google'),
          variant: kind == null
              ? AppButtonVariant.primary
              : AppButtonVariant.secondary,
          icon: Icons.login,
          busy: signingIn,
          onPressed: signingIn ? null : google,
          expand: !isDesktop(context),
        ),
      );
    }
    if (kind == null && !account.connected) {
      paragraphs.add(
        const Text(
          'This profile is only on this device, so there’s no other way to '
          'check it’s you. To get back in, remove it from this device and '
          'restore it from a backup. Anything since that backup is lost.',
        ),
      );
      buttons.add(
        AppButton.destructive(
          'Remove this profile',
          key: const ValueKey('forgot-remove'),
          onPressed: remove,
          expand: !isDesktop(context),
        ),
      );
    }
    return DefaultTextStyle.merge(
      style: text.bodyMedium?.copyWith(color: c.text),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in paragraphs) ...[p, const SizedBox(height: Space.sm)],
          if (problem != null) ...[
            InlineNotice(problem!, tone: NoticeTone.error, live: true),
            const SizedBox(height: Space.sm),
          ],
          const SizedBox(height: Space.xs),
          if (buttons.length == 2)
            ButtonPair(first: buttons.first, second: buttons.last)
          else
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: buttons),
        ],
      ),
    );
  }
}
