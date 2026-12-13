import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../design_system/welcome_frame.dart';
import '../features/finance/presentation/money_screen.dart' show groupsShown;
import '../gallery/settings.dart';
import '../local/local_runtime.dart';
import '../profile/connection_tab.dart';
import '../profile/profile_actions.dart';
import '../profile/profile_data.dart';
import '../profile/profile_demo.dart';
import '../profile/profile_source.dart';
import '../prototype/scenarios.dart';
import 'start_page.dart' show setupStep;

/// How many steps Create profile has when it ends on Connect to Google.
const connectSteps = 4;

/// Create profile's last step on a build that can connect (0.9, 9.5): the
/// profile is made and open under it, and this offers to connect it to
/// Google now or leave it for Profile › Connection. It's Connection's own
/// card, so every step and fact of connecting is the same as there. The
/// profile holds nothing yet, so if the account already has a profile,
/// Use that profile needs no backup first.
class ConnectStepPage extends StatefulWidget {
  const ConnectStepPage({
    super.key,
    required this.session,
    required this.settings,
    this.actions,
    this.onDone,
  });
  final PrototypeSession session;
  final GallerySettings settings;

  /// Stands in for the real ones, for tests.
  final ProfileActions? actions;

  /// Instead of closing the page: the demo goes back to its start.
  final VoidCallback? onDone;
  @override
  State<ConnectStepPage> createState() => _ConnectStepPageState();
}

class _ConnectStepPageState extends State<ConnectStepPage> {
  late final session = widget.session;
  late final DemoProfile? demo = session is LocalSession
      ? null
      : widget.actions is DemoProfile
      ? widget.actions as DemoProfile
      : DemoProfile(session);
  late final ProfileActions actions =
      widget.actions ?? demo ?? LocalProfileActions(session as LocalSession);
  late final Listenable changes = Listenable.merge([
    widget.settings,
    session,
    if (session case final LocalSession local) local.runtime,
    ?demo,
  ]);

  /// Set once leaving is under way, so Back goes through [finish] once.
  bool leaving = false;

  @override
  void dispose() {
    if (widget.actions == null) demo?.dispose();
    super.dispose();
  }

  /// Not now, Done or Back. A sign-in that hasn't connected is left the way
  /// Connection's own buttons leave it: nothing is uploaded.
  Future<void> finish() async {
    if (leaving) return;
    setState(() => leaving = true);
    try {
      switch (phaseOf(actions.facts())) {
        case ConnectionPhase.signingIn:
          await actions.cancelSignIn();
        case ConnectionPhase.chosen:
          await actions.signOut();
        case ConnectionPhase.otherProfile:
          await actions.keepProfile();
        default:
      }
    } catch (_) {
      // Leaving still works; Profile › Connection shows what's left.
    }
    if (!mounted) return;
    final done = widget.onDone;
    if (done != null) {
      done();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final source = profileSource(
        context,
        session,
        widget.settings,
        actions: actions,
        listenable: changes,
      );
      final f = source.connection;
      // Done once connecting has finished; a connection still to review or
      // finish leaves with Not now, and Profile › Connection carries on.
      final connected = canManageSync(f);
      return PopScope(
        canPop: leaving,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) finish();
        },
        child: WelcomeFrame(
          // The profile is made, so there's no step to go back to.
          back: false,
          step: setupStep(connectSteps, connectSteps),
          title: 'Connect to Google?',
          caption:
              'Your profile is ready. Connect a Google account to keep it in '
              'sync across your devices, or do it any time in Profile › '
              'Connection.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (groupsShown(session) && !connected) ...[
                const InlineNotice(
                  'You turned on Bills shared with others. Sharing a bill '
                  'needs a Google sign-in: sign in here, or any time later '
                  'in Profile › Connection.',
                  key: ValueKey('connect-groups-note'),
                ),
                SizedBox(height: CompactForm.fieldGap(context)),
              ],
              // The demo can't sign in: it says what would have happened.
              if (demo?.note case final note?) ...[
                InlineNotice(note, live: true),
                SizedBox(height: CompactForm.fieldGap(context)),
              ],
              ConnectionTab(
                key: const ValueKey('connect-step'),
                source: source,
                fresh: true,
                backupSaved: false,
                onSaveBackup: () {},
                current: () => source,
              ),
              SizedBox(height: CompactForm.groupGap(context)),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  if (connected)
                    AppButton(
                      'Done',
                      key: const ValueKey('connect-done'),
                      icon: Icons.arrow_forward,
                      onPressed: leaving ? null : finish,
                    )
                  else
                    AppButton.secondary(
                      'Not now',
                      key: const ValueKey('connect-later'),
                      onPressed: leaving ? null : finish,
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
