import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app/demo_routes.dart';
import '../app/lock_screen.dart';
import '../app/shell.dart';
import '../connected/connected_runtime.dart';
import '../gallery/settings.dart';
import '../onboarding/connect_step.dart';
import '../onboarding/google_page.dart';
import '../onboarding/greeting_page.dart';
import '../onboarding/onboarding_actions.dart';
import '../onboarding/onboarding_data.dart';
import '../onboarding/restore_page.dart';
import '../onboarding/setup_page.dart';
import '../onboarding/startup_pages.dart';
import '../onboarding/welcome_page.dart';
import '../profile/profile_actions.dart' show LocalProfileActions;
import '../profile/security_tab.dart' show chooseNewPin;
import 'finance_domain.dart';
import 'local_profiles.dart';
import 'local_runtime.dart';

/// Opens a real runtime. Tests pass their own, so a failed start can be shown.
typedef RuntimeOpener = Future<LocalRuntime> Function(GallerySettings settings);

/// What can be read about the installation after a failed start.
typedef StartupReader = Future<StartupFacts> Function();

Future<StartupFacts> _readStartup() async {
  final support = await getApplicationSupportDirectory();
  return readStartupFacts(
    LocalProfiles(
      Directory(p.join(support.path, 'local-v1')),
      const OsProfileVault(),
    ),
  );
}

class LocalBootstrap extends StatefulWidget {
  const LocalBootstrap({
    super.key,
    required this.settings,
    this.runtime,
    this.opener = LocalRuntime.open,
    this.reader = _readStartup,
  });
  final GallerySettings settings;
  final LocalRuntime? runtime;
  final RuntimeOpener opener;
  final StartupReader reader;
  @override
  State<LocalBootstrap> createState() => _LocalBootstrapState();
}

class _LocalBootstrapState extends State<LocalBootstrap>
    with WidgetsBindingObserver {
  LocalRuntime? runtime;
  bool loading = true;
  bool failed = false;

  /// Past the greeting, or a profile has been open since the app started, so
  /// someone who has just removed one goes straight to Welcome.
  bool greeted = false;
  String? failure;
  StartupFacts facts = const StartupFacts();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(start());
  }

  Future<void> start() async {
    setState(() {
      loading = true;
      failed = false;
      failure = null;
    });
    try {
      final next = widget.runtime ?? await widget.opener(widget.settings);
      if (!mounted) {
        if (widget.runtime == null) {
          await next.close();
          next.dispose();
        }
        return;
      }
      setState(() {
        runtime = next;
        loading = false;
      });
    } catch (e) {
      // Only the rules' own words: an exception's text could quote a key.
      final why = e is LocalRuleException ? e.message : null;
      StartupFacts found;
      try {
        found = await widget.reader();
      } catch (_) {
        found = const StartupFacts();
      }
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
          failure = why;
          facts = found;
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        runtime?.connected.connected == true) {
      unawaited(runtime!.connected.syncNow());
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(runtime?.flushPreferences());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final r = runtime;
    if (r != null && widget.runtime == null) {
      unawaited(r.close().whenComplete(r.dispose));
    }
    super.dispose();
  }

  /// Create profile has made the profile: its pages close and, on a build
  /// that can connect, its last step opens over the new profile (0.9, 9.5).
  /// Then the new profile is asked "Want a quick look around?" (1.0), unless
  /// Connect to Google swapped it for the account's own profile.
  Future<void> connectNext() async {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    final r = runtime;
    final session = r?.session;
    if (r == null || session == null) return;
    if (r.connected.configured) {
      await openDemoPage<void>(
        context,
        ConnectStepPage(session: session, settings: widget.settings),
        'profile/connect',
      );
    }
    if (r.session == session) session.askAboutTour();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const OpeningScreen();
    if (failed) {
      return StartupFailurePage(
        problem: startupProblemOf(failure, phase: facts.phase),
        message: failure,
        folder: facts.folder,
        onRetry: start,
      );
    }
    final actions = LocalOnboardingActions(runtime!);
    return ListenableBuilder(
      listenable: runtime!,
      builder: (context, _) {
        final session = runtime!.session;
        if (session != null) {
          greeted = true;
          // App lock (0.9): a profile with it on opens locked, and the shell
          // is built once it's unlocked.
          return ProfileLock(
            key: ValueKey(session),
            profile: session.localFinance.store.owner,
            account: SessionLockAccount(session),
            chooseNewPin: chooseNewPin,
            child: SalapiyaShell(settings: widget.settings, session: session),
          );
        }
        if (!greeted) {
          return GreetingPage(
            actions: actions,
            onStart: () => setState(() => greeted = true),
          );
        }
        return WelcomePage(
          actions: actions,
          onStart: () => openDemoPage<void>(
            context,
            ProfileSetupPage(
              actions: actions,
              onDone: () => unawaited(connectNext()),
            ),
            'profile/create',
          ),
          onGoogle: () => openDemoPage<void>(
            context,
            GooglePage(actions: actions),
            'profile/connection',
          ),
          onRestore: () => openDemoPage<void>(
            context,
            RestorePage(actions: actions),
            'profile/recovery',
          ),
        );
      },
    );
  }
}

/// Forgot PIN for a real profile (0.9): a fresh Google sign-in with the
/// profile's own account, the same one Devices' Delete asks for, or removing
/// it from this device.
class SessionLockAccount implements LockAccount {
  SessionLockAccount(this.session);
  final LocalSession session;
  ConnectedRuntime get c => session.runtime.connected;

  @override
  bool get connected => c.connected;
  @override
  int get waiting => session.pendingCount + c.sharedPendingCount;

  static const _starting = {
    'choosing_google_account',
    'waiting_for_google',
    'picker_unavailable_browser_opened',
  };

  @override
  Future<String?> signInAgain() async {
    // Only an attempt seen starting here counts, so an earlier sign-in's
    // outcome never opens the lock.
    var started = false;
    final done = Completer<String?>();
    void seen() {
      final flow = c.flow;
      if (flow == null || done.isCompleted) return;
      final outcome = flow.outcome;
      if (_starting.contains(outcome)) {
        started = true;
        return;
      }
      if (!started) return;
      if (outcome == 'google_code_exchange_verified') {
        done.complete(null);
      } else if (outcome == 'wrong_account_local_data_preserved') {
        done.complete(
          'That’s a different Google account. Sign in with the one this '
          'profile uses.',
        );
      } else if (!flow.pending && !flow.choosing) {
        done.complete(
          outcome == 'provider_cancelled' ||
                  outcome == 'cancelled_local_data_preserved'
              ? 'Sign-in cancelled.'
              : c.error ?? 'Sign-in didn’t finish. Try again.',
        );
      }
    }

    c.addListener(seen);
    try {
      await c.signIn();
      seen();
      if (!started && !done.isCompleted) {
        return c.error ?? 'Salapiya is busy syncing. Try again in a moment.';
      }
      return await done.future;
    } finally {
      c.removeListener(seen);
    }
  }

  @override
  Future<void> cancelSignIn() async {
    final flow = c.flow;
    if (flow != null && (flow.pending || flow.choosing)) await flow.cancel();
  }

  @override
  Future<void> removeProfile() => LocalProfileActions(session).removeProfile();
}
