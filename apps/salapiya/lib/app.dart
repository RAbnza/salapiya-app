import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design_system/cue.dart';
import 'design_system/kit/menus.dart' show AppMenuAnchor;
import 'design_system/kit/motion_patterns.dart' show MyChange;
import 'design_system/kit/tour.dart' show TourHost, TourRouteGuard;
import 'design_system/kit/tour_gate.dart' show TourGate;
import 'design_system/theme.dart';
import 'gallery/gallery.dart';
import 'gallery/settings.dart';
import 'app/app_lock.dart';
import 'app/lock_screen.dart';
import 'app/shell.dart';
import 'app/title_bar.dart';
import 'app/window_chrome.dart';
import 'prototype/scenarios.dart';
import 'local/local_profile_view.dart';
import 'local/local_runtime.dart';
import 'local/local_store.dart' show LocalStore;
import 'profile/security_tab.dart' show chooseNewPin;
import 'features/finance/presentation/financial_widgets.dart';

class SalapiyaApp extends StatefulWidget {
  const SalapiyaApp({
    super.key,
    this.settings,
    this.gallery = false,
    this.session,
    this.production = false,
    this.localRuntime,
  });
  final GallerySettings? settings;
  final bool gallery;
  final PrototypeSession? session;
  final bool production;
  final LocalRuntime? localRuntime;
  @override
  State<SalapiyaApp> createState() => _SalapiyaAppState();
}

class _SalapiyaAppState extends State<SalapiyaApp>
    with WidgetsBindingObserver {
  final navigator = GlobalKey<NavigatorState>();
  final popups = PopupRouteTracker();
  final tourGuard = TourRouteGuard();
  late final AppLock lock;
  static bool licensesRegistered = false;
  late final GallerySettings settings = widget.settings ?? GallerySettings();
  @override
  void initState() {
    super.initState();
    // Before MaterialApp's own, so it hears Android's Back first.
    WidgetsBinding.instance.addObserver(this);
    // 0.9: my own saves roll the totals they change, and the sounds load
    // before the first one plays.
    LocalStore.onCommitted = MyChange.mark;
    Cue.warmUp();
    // The demo's App lock lives in memory until the demo closes (0.9).
    if (!widget.production && !widget.gallery) {
      AppLock.instance = AppLock(vault: MemoryLockVault())..openDemo('demo');
    }
    // A guided tour never shows over the lock screen (1.0).
    lock = AppLock.instance..addListener(_locked);
    if (licensesRegistered) return;
    licensesRegistered = true;
    for (final family in ['nunitosans', 'geist', 'sourcesans3']) {
      LicenseRegistry.addLicense(() async* {
        yield LicenseEntryWithLineBreaks([
          'Salapiya font: $family',
        ], await rootBundle.loadString('assets/fonts/$family/OFL.txt'));
      });
    }
  }

  void _locked() {
    if (lock.locked) TourHost.interrupt();
  }

  /// Android's Back closes an open menu and nothing else, as Esc does (1.0,
  /// picked 24 Dec). A tour's step may have opened its menu, so there Back
  /// stays the tour's.
  @override
  Future<bool> didPopRoute() async =>
      !TourGate.running && AppMenuAnchor.closeNewest();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lock.removeListener(_locked);
    if (widget.settings == null) settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      navigatorKey: navigator,
      navigatorObservers: [popups, tourGuard],
      title: widget.production ? 'Salapiya' : 'Salapiya · Demo',
      debugShowCheckedModeBanner: false,
      theme: SalapiyaTheme.build(Brightness.light),
      darkTheme: SalapiyaTheme.build(Brightness.dark),
      highContrastTheme: SalapiyaTheme.build(
        Brightness.light,
        highContrast: true,
      ),
      highContrastDarkTheme: SalapiyaTheme.build(
        Brightness.dark,
        highContrast: true,
      ),
      themeMode: settings.themeMode,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            disableAnimations: media.disableAnimations || settings.reduceMotion,
            textScaler: settings.textScale == null
                ? media.textScaler
                : TextScaler.linear(settings.textScale!),
          ),
          child: CraftPreferences(
            effects: settings.effects && !media.highContrast,
            sounds: settings.sounds,
            vibration: settings.vibration,
            child: Theme(
              data: Theme.of(context).copyWith(
                filledButtonTheme: FilledButtonThemeData(
                  style: Theme.of(context).filledButtonTheme.style?.copyWith(
                    animationDuration:
                        settings.reduceMotion || media.disableAnimations
                        ? Duration.zero
                        : Motion.quick,
                  ),
                ),
                outlinedButtonTheme: OutlinedButtonThemeData(
                  style: Theme.of(context).outlinedButtonTheme.style?.copyWith(
                    animationDuration:
                        settings.reduceMotion || media.disableAnimations
                        ? Duration.zero
                        : Motion.quick,
                  ),
                ),
                textButtonTheme: TextButtonThemeData(
                  style: Theme.of(context).textButtonTheme.style?.copyWith(
                    animationDuration:
                        settings.reduceMotion || media.disableAnimations
                        ? Duration.zero
                        : Motion.quick,
                  ),
                ),
              ),
              child: CallbackShortcuts(
                bindings: {
                  // An open menu closes first, however it was opened
                  // (0.9, 9.7); then Esc goes back.
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    if (!AppMenuAnchor.closeNewest()) {
                      navigator.currentState?.maybePop();
                    }
                  },
                  const SingleActivator(
                    LogicalKeyboardKey.arrowLeft,
                    alt: true,
                  ): () =>
                      navigator.currentState?.maybePop(),
                },
                child: FinancialEnvironment(
                  production:
                      widget.production ||
                      (widget.session?.production ?? false),
                  // Guided tours sit above the navigator and the title
                  // bar, so what a step opens stays under the dim (1.0).
                  child: TourHost(
                    child: WindowChrome(popups: popups, child: child!),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      home: widget.gallery
          ? GalleryHome(settings: settings)
          : widget.production
          ? LocalBootstrap(settings: settings, runtime: widget.localRuntime)
          : ProfileLock(
              profile: 'demo',
              account: const DemoLockAccount(),
              chooseNewPin: chooseNewPin,
              child: SalapiyaShell(settings: settings, session: widget.session),
            ),
    ),
  );
}
