import 'dart:async';
import 'dart:io' show Platform, exit;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'app/launch_actions.dart';
import 'app/title_bar.dart';
import 'design_system/kit/component_gallery.dart';
import 'finance/file_access.dart' show clearOpenedCopies;
import 'life/native_notifications.dart' show NativeNotificationDevice;

Future<void> main(List<String> args) async {
  // Debug-only component gallery: kDebugMode is a constant false in release
  // and profile builds, so this branch and the gallery are compiled out.
  if (kDebugMode && const bool.fromEnvironment('SALAPIYA_COMPONENTS')) {
    runApp(const ComponentGalleryApp());
    return;
  }
  // Windows: swap the native caption for the app's title bar before the
  // first frame. Elsewhere this does nothing.
  WidgetsFlutterBinding.ensureInitialized();
  // Windows started Salapiya for a reminder's Snooze 1 hour (0.9): it's
  // done here and Salapiya closes before its window ever shows, so Snooze
  // never opens the app or goes past App lock. Open carries on as usual.
  if (!kIsWeb &&
      Platform.isWindows &&
      args.contains('-ToastActivated') &&
      await NativeNotificationDevice.snoozedBeforeOpening()) {
    exit(0);
  }
  // Launcher shortcuts (0.8): listened for from the start, run once a
  // profile's shell is open.
  LaunchActions.instance.start();
  await WindowFrame.enable();
  runApp(const SalapiyaApp(production: !bool.fromEnvironment('SALAPIYA_DEMO')));
  // Copies opened in another app don't outlive a crash.
  unawaited(clearOpenedCopies());
}
