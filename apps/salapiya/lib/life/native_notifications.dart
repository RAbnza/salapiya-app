import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show DartPluginRegistrant, IsolateNameServer;

import 'package:flutter/services.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/timezone.dart' as tz;

import 'life_domain.dart';
import 'notification_text.dart';

const reminderTitle = 'Salapiya reminder';

/// What a Private notification says. It never holds a title, amount, company
/// or name, so a locked screen shows nothing private.
String reminderBody({bool showDate = false, String? date}) => showDate
    ? 'You have something on ${_plainDate(date!)}. Open Salapiya to see it.'
    : 'You have something coming up. Open Salapiya to see it.';

/// "2 Nov 2026".
String _plainDate(String date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final d = DateTime.parse(date);
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

abstract interface class NotificationDevice {
  /// [onTap] gets the payload, and on Android the button's id.
  Future<void> initialize(void Function(String, String?) onTap);
  Future<bool?> permission({bool request = false});
  Future<String> timezone();
  Future<Set<int>> pending();

  /// One path for both platforms: [text]'s two lines, Open and Snooze 1
  /// hour (and Dismiss on Windows), with a sound only when [sound].
  Future<void> schedule(
    int id,
    DateTime at,
    String payload, {
    required NotificationText text,
    bool sound = true,
  });
  Future<void> cancel(int id);
  String get capability;
}

/// Snooze 1 hour, pressed while Salapiya couldn't record it.
class QueuedSnooze {
  const QueuedSnooze(this.key, this.until);
  final String key;
  final DateTime until;
}

/// Snoozes pressed on a notification while Salapiya wasn't running (Android's
/// background handler, or Windows before the window opened), until a
/// profile's reminders record them. A file beside the profiles, since the
/// press can't open a profile's database.
abstract class SnoozeQueue {
  factory SnoozeQueue.device() =>
      Platform.environment.containsKey('FLUTTER_TEST')
      ? MemorySnoozeQueue()
      : _FileSnoozeQueue();
  Future<List<QueuedSnooze>> read();
  Future<void> write(List<QueuedSnooze> snoozes);
  Future<void> add(QueuedSnooze snooze) async =>
      write([...await read(), snooze]);
}

class MemorySnoozeQueue implements SnoozeQueue {
  List<QueuedSnooze> items = [];
  @override
  Future<List<QueuedSnooze>> read() async => [...items];
  @override
  Future<void> write(List<QueuedSnooze> snoozes) async => items = [...snoozes];
  @override
  Future<void> add(QueuedSnooze snooze) async => items = [...items, snooze];
}

class _FileSnoozeQueue implements SnoozeQueue {
  Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}'
    '${Platform.pathSeparator}reminder_snoozes.json',
  );

  @override
  Future<List<QueuedSnooze>> read() async {
    final file = await _file();
    if (!await file.exists()) return const [];
    try {
      return [
        for (final v in jsonDecode(await file.readAsString()) as List)
          QueuedSnooze(
            (v as Map)['k'] as String,
            DateTime.parse(v['u'] as String),
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> write(List<QueuedSnooze> snoozes) async {
    final file = await _file();
    if (snoozes.isEmpty) {
      if (await file.exists()) await file.delete();
      return;
    }
    final next = File('${file.path}.next');
    await next.writeAsString(
      jsonEncode([
        for (final s in snoozes)
          {'k': s.key, 'u': s.until.toUtc().toIso8601String()},
      ]),
    );
    await next.rename(file.path);
  }

  @override
  Future<void> add(QueuedSnooze snooze) async =>
      write([...await read(), snooze]);
}

/// Android runs Snooze here, in its own isolate, whether or not Salapiya is
/// open: it sets the notification again an hour from now with the same
/// words, queues the snooze for the profile to record, and tells Salapiya
/// if it's running. It never opens anything.
@pragma('vm:entry-point')
void reminderActionInBackground(NotificationResponse response) {
  DartPluginRegistrant.ensureInitialized();
  unawaited(
    NativeNotificationDevice.snoozeWithoutApp(
      response.actionId,
      response.payload,
    ),
  );
}

class NativeNotificationDevice implements NotificationDevice {
  static NativeNotificationDevice? _active;
  void Function(String, String?)? _onTap;
  bool _statusHandlerInstalled = false;
  static const statusChannel = MethodChannel(
    'dev.salapiya/native_notification_status',
  );
  void Function()? onClockChanged;

  /// A snooze was queued from Android's background handler.
  void Function()? onSnoozeQueued;
  ReceivePort? _snoozePort;
  static const _snoozePortName = 'salapiya.reminders.snoozed';
  final plugin = FlutterLocalNotificationsPlugin();

  /// The reminder channels (0.9): the chime, and silent for Sounds off.
  /// Android fixes a channel's sound when it's made, so Sounds picks the
  /// channel. Silent mode and Do Not Disturb are Android's to apply.
  static const chimeChannel = 'salapiya_reminders',
      quietChannel = 'salapiya_reminders_quiet';

  /// Before 0.9: one channel with the system's sound.
  static const _oldChannel = 'salapiya_private_reminders';

  static const _settings = InitializationSettings(
    android: AndroidInitializationSettings('ic_notification'),
    windows: WindowsInitializationSettings(
      appName: 'Salapiya',
      appUserModelId: 'Salapiya.Private.Development',
      guid: 'a64517d4-7ea1-49e7-bad5-c3d00db31c1d',
    ),
  );

  static void _received(NotificationResponse response) {
    if (response.payload != null) {
      _active?._onTap?.call(response.payload!, response.actionId);
    }
  }

  Future<void> confirmDeviceOptIn() async {
    if (Platform.isWindows) {
      await statusChannel.invokeMethod<void>('showConfirmation');
    }
  }

  Future<void> showTest({bool sound = true}) async {
    if (Platform.isWindows) {
      await statusChannel.invokeMethod<void>('showConfirmation');
      return;
    }
    await plugin.show(
      id: 999,
      title: reminderTitle,
      body: 'This is a test. Reminders will look like this.',
      notificationDetails: NotificationDetails(
        android: _android(sound, withActions: false),
      ),
    );
  }

  static AndroidNotificationDetails _android(
    bool sound, {
    bool withActions = true,
  }) => AndroidNotificationDetails(
    sound ? chimeChannel : quietChannel,
    sound ? 'Reminders' : 'Reminders without sound',
    channelDescription:
        'Reminders you turned on. They never change your records.',
    icon: 'ic_notification',
    visibility: NotificationVisibility.private,
    category: AndroidNotificationCategory.reminder,
    playSound: sound,
    sound: sound ? const RawResourceAndroidNotificationSound('chime') : null,
    actions: withActions
        ? const [
            AndroidNotificationAction('open', 'Open', showsUserInterface: true),
            AndroidNotificationAction('snooze', 'Snooze 1 hour'),
          ]
        : null,
  );

  @override
  String get capability => Platform.isWindows
      ? 'Windows shows these, and its notification settings decide how.'
      : Platform.isAndroid
      ? 'Android shows these, and can delay them to save battery.'
      : 'This device can’t show reminders.';
  @override
  Future<void> initialize(void Function(String, String?) onTap) async {
    _onTap = onTap;
    _active = this;
    LifeTime.initialize();
    if (Platform.isWindows) {
      await statusChannel.invokeMethod<void>('registerDevelopmentIdentity');
    }
    if (Platform.isWindows) {
      statusChannel.setMethodCallHandler((call) async {
        if (call.method == 'clockChanged') onClockChanged?.call();
      });
      _statusHandlerInstalled = true;
    }
    final initialized = await plugin.initialize(
      settings: _settings,
      onDidReceiveNotificationResponse: _received,
      onDidReceiveBackgroundNotificationResponse: reminderActionInBackground,
    );
    if (initialized != true) {
      throw StateError('Native notification registration failed.');
    }
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          chimeChannel,
          'Reminders',
          description:
              'Reminders you turned on. They never change your records.',
          importance: Importance.defaultImportance,
          sound: RawResourceAndroidNotificationSound('chime'),
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          quietChannel,
          'Reminders without sound',
          description: 'Reminders while Sounds is off in Salapiya. They never change your records.',
          importance: Importance.defaultImportance,
          playSound: false,
        ),
      );
      // Reminders set on the old channel are set again on the new ones by
      // the first look after this, because their words now say which.
      await android.deleteNotificationChannel(channelId: _oldChannel);
      _snoozePort?.close();
      final port = ReceivePort();
      IsolateNameServer.removePortNameMapping(_snoozePortName);
      IsolateNameServer.registerPortWithName(port.sendPort, _snoozePortName);
      port.listen((_) => onSnoozeQueued?.call());
      _snoozePort = port;
    }
    final launch = await plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true &&
        launch?.notificationResponse?.payload != null) {
      onTap(
        launch!.notificationResponse!.payload!,
        launch.notificationResponse!.actionId,
      );
    }
  }

  @override
  Future<bool?> permission({bool request = false}) async {
    if (Platform.isWindows) {
      try {
        return await statusChannel.invokeMethod<int>('windowsSetting') == 0;
      } on PlatformException catch (e) {
        // Unpackaged Windows can report ERROR_NOT_FOUND before first toast
        // registration. Unknown is preserved; opted-in scheduling is verified
        // through the OS pending API, never labeled as permission granted.
        if (e.code == 'status_unavailable' && e.details == -2147023728) {
          return null;
        }
        rethrow;
      }
    }
    if (!Platform.isAndroid) return false;
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()!;
    if (request) await android.requestNotificationsPermission();
    return await android.areNotificationsEnabled() ?? false;
  }

  @override
  Future<String> timezone() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;
  @override
  Future<Set<int>> pending() async =>
      (await plugin.pendingNotificationRequests()).map((r) => r.id).toSet();

  @override
  Future<void> schedule(
    int id,
    DateTime at,
    String payload, {
    required NotificationText text,
    bool sound = true,
  }) => _schedule(plugin, id, at, payload, text: text, sound: sound);

  static Future<void> _schedule(
    FlutterLocalNotificationsPlugin plugin,
    int id,
    DateTime at,
    String payload, {
    required NotificationText text,
    required bool sound,
  }) async {
    final when = tz.TZDateTime.from(at, LifeTime.zone('UTC'));
    if (Platform.isWindows) {
      final windows = plugin
          .resolvePlatformSpecificImplementation<
            FlutterLocalNotificationsWindows
          >();
      try {
        await windows!.zonedScheduleRawXml(
          id: id,
          xml: windowsToast(payload, text: text, sound: sound),
          scheduledDate: when,
        );
      } catch (_) {
        // Without its buttons rather than not at all: a tap still opens it.
        await plugin.zonedSchedule(
          id: id,
          title: text.title,
          body: text.body,
          scheduledDate: when,
          notificationDetails: const NotificationDetails(
            windows: WindowsNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      }
      await statusChannel.invokeMethod<void>('groupScheduled', id);
      return;
    }
    await plugin.zonedSchedule(
      id: id,
      title: text.title,
      body: text.body,
      scheduledDate: when,
      notificationDetails: NotificationDetails(android: _android(sound)),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  /// Snooze pressed where no profile could record it: queue it, set the
  /// same notification again in an hour, and tell a running Salapiya.
  static Future<void> snoozeWithoutApp(
    String? actionId,
    String? payload, {
    FlutterLocalNotificationsPlugin? plugin,
  }) async {
    final press = readReminderPress(actionId, payload);
    if (press == null || press.$1 != ReminderAction.snooze) return;
    final p = press.$2;
    final until = DateTime.now().toUtc().add(const Duration(hours: 1));
    try {
      await SnoozeQueue.device().add(QueuedSnooze(p.key, until));
    } catch (_) {
      /* Still shows again below; Settings just won't say it's snoozed. */
    }
    if (p.id != null && p.text != null) {
      LifeTime.initialize();
      final notifications = plugin ?? FlutterLocalNotificationsPlugin();
      if (plugin == null && !Platform.isAndroid) {
        await notifications.initialize(settings: _settings);
      }
      await _schedule(
        notifications,
        p.id!,
        until,
        p.encode(),
        text: p.text!,
        sound: p.sound,
      );
    }
    IsolateNameServer.lookupPortByName(_snoozePortName)?.send(p.key);
  }

  /// Windows started Salapiya for a toast's button (`-ToastActivated`)
  /// before there's a window. Snooze is done here and Salapiya closes
  /// without its window ever showing; anything else opens as usual. True
  /// when it was a snooze.
  static Future<bool> snoozedBeforeOpening() async {
    try {
      LifeTime.initialize();
      final plugin = FlutterLocalNotificationsPlugin();
      // The same handler the reminders use later, which reach the launch
      // through it: the plugin keeps the first initialization's.
      await plugin.initialize(
        settings: _settings,
        onDidReceiveNotificationResponse: _received,
      );
      NotificationAppLaunchDetails? launch;
      // Windows hands the press over just after registration.
      for (var i = 0; i < 20 && launch?.notificationResponse == null; i++) {
        launch = await plugin.getNotificationAppLaunchDetails();
        if (launch?.notificationResponse == null) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      final response = launch?.notificationResponse;
      if (response == null) return false;
      final press = readReminderPress(response.actionId, response.payload);
      if (press?.$1 != ReminderAction.snooze) return false;
      await snoozeWithoutApp(
        response.actionId,
        response.payload,
        plugin: plugin,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cancel(int id) async {
    await plugin.cancel(id: id);
    // The library removes pending unpackaged toasts. Its shown-toast path is
    // package-only; this narrow AppID overload removes our own shown toast.
    if (Platform.isWindows) {
      await statusChannel.invokeMethod<void>('cancelPresented', id);
    }
  }

  Future<Set<int>> presented() async => Platform.isWindows
      ? (await statusChannel.invokeListMethod<int>('presentedIds') ?? [])
            .toSet()
      : (await plugin.getActiveNotifications())
            .map((n) => n.id)
            .whereType<int>()
            .toSet();
  Future<void> detach() async {
    onClockChanged = null;
    onSnoozeQueued = null;
    _onTap = null;
    if (identical(_active, this)) {
      _active = null;
      _snoozePort?.close();
      _snoozePort = null;
      IsolateNameServer.removePortNameMapping(_snoozePortName);
      if (_statusHandlerInstalled) {
        statusChannel.setMethodCallHandler(null);
        _statusHandlerInstalled = false;
      }
    }
  }
}

/// A Windows toast (0.9): the type on the first line, the item, when and
/// any amount on the second; Open, Snooze 1 hour and Dismiss. Open and a
/// tap bring Salapiya forward; Snooze is handled where Salapiya is, or
/// before its window opens, so it never shows anything; Dismiss is
/// Windows' own and never starts it. Windows' own sound, or none.
String windowsToast(
  String payload, {
  required NotificationText text,
  required bool sound,
}) {
  String a(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('\n', '&#10;');
  final open = a('${ReminderAction.open.name}:$payload'),
      snooze = a('${ReminderAction.snooze.name}:$payload');
  return '<toast launch="$open" activationType="foreground">'
      '<visual><binding template="ToastGeneric">'
      '<text>${a(text.title)}</text><text>${a(text.body)}</text>'
      '</binding></visual>'
      '<actions>'
      '<action content="Open" arguments="$open" activationType="foreground"/>'
      '<action content="Snooze 1 hour" arguments="$snooze" activationType="background"/>'
      '<action content="Dismiss" arguments="dismiss" activationType="system"/>'
      '</actions>'
      '${sound ? '' : '<audio silent="true"/>'}'
      '</toast>';
}
