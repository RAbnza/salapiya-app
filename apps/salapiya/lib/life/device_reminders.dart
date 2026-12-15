import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:timezone/timezone.dart' as tz;

import '../features/life/application/life_controller.dart';
import '../local/local_store.dart';
import 'life_domain.dart';
import 'native_notifications.dart';
import 'notification_text.dart';

const reminderModules = [
  'Personal',
  'Tasks',
  'Learning',
  'Books',
  'Career',
  'Debts',
  'Cards',
  'Recurring',
];

/// Every reminder type in Settings › Notifications: Life's modules, then
/// Meals' cook days (0.8). Meals isn't in [reminderModules], which also
/// seeds `life:view`'s Calendar switches: 0.7 refuses a key it doesn't
/// know there. It's off until turned on, and a device that saved its
/// preferences before it existed has no key for it, which reads as off.
///
/// Group tasks (0.8) are mine in my groups, under the same rule: off until
/// turned on, and a missing key reads as off.
const reminderTypes = [...reminderModules, 'Meals', 'Group tasks'];

const reminderModes = [
  'Inherited',
  'At due time',
  '15 minutes before',
  '1 hour before',
  '1 day before',
  '7 days before',
  'Off',
];

/// What's happening with an item's reminder on this device.
enum ReminderState {
  /// Reminders are off here.
  off,

  /// On, but the device refuses them.
  blocked,

  /// The user turned this one off.
  turnedOff,

  /// The user turned this kind off.
  moduleOff,
  dismissed,
  scheduled,
  snoozed,

  /// Beyond the nearest 128.
  queued,

  /// Further off than the device schedules.
  far,

  /// Its time went by, shown or not.
  passed,

  /// Not looked at yet.
  checking,
}

/// One item's reminder: its state, and when it will fire.
class ReminderView {
  const ReminderView(this.state, {this.at, this.returned = false});
  final ReminderState state;
  final DateTime? at;

  /// The item changed after a dismissal, so the reminder came back.
  final bool returned;
}

class DeviceReminders extends ChangeNotifier with WidgetsBindingObserver {
  DeviceReminders(
    this.store,
    this.sources, {
    NotificationDevice? device,
    DateTime Function()? clock,
    bool Function()? locked,
    bool Function()? sounds,
    this.name,
    this.watch = const [],
    SnoozeQueue? snoozes,
  }) : device = device ?? NativeNotificationDevice(),
       clock = clock ?? DateTime.now,
       locked = locked ?? _never,
       sounds = sounds ?? _always,
       snoozes = snoozes ?? SnoozeQueue.device();
  final LocalStore store;
  final List<AgendaItem> Function() sources;
  final NotificationDevice device;
  final DateTime Function() clock;

  /// App lock is on: what may show is held at Private (R4).
  final bool Function() locked;

  /// Settings › Appearance › Sounds: on, a reminder chimes (Android) or
  /// plays Windows' sound; off, it's silent.
  final bool Function() sounds;

  /// A better name than the item's own (a debt's name), for What it's about.
  final String? Function(AgendaItem)? name;

  /// What [locked] and [sounds] follow: their changes reword what's set.
  final List<Listenable> watch;

  /// Snoozes pressed while Salapiya wasn't there to record them.
  final SnoozeQueue snoozes;
  static bool _never() => false;
  static bool _always() => true;
  Map<String, dynamic> preferences = {
    'enabled': false,
    'enabledAt': '',
    'quiet': true,
    'start': '22:00',
    'end': '07:00',
    'timezone': 'Device',
    'showDate': false,
    'show': NotificationLevel.private.name,
    'modules': {
      for (final m in reminderModules) m: true,
      'Meals': false,
      'Group tasks': false,
    },
  };
  Map<String, dynamic> choices = {};
  bool allowed = false, ready = false, closed = false;
  bool permissionKnown = true;
  String status = 'Reminders are off on this device.';
  String? pendingTap;
  String timezone = 'Asia/Manila';
  void Function(AgendaItem?)? navigate;
  Future<void> _work = Future.value();
  Timer? _timer;
  WidgetsBinding? _binding;
  final Map<String, String> sourceStates = {};

  /// The same as [sourceStates], for screens to read rather than parse.
  final Map<String, ReminderView> views = {};
  bool reconcileFailed = false;

  /// The words each set reminder was given, by OS id, so a change of words
  /// (What may show, Include the date, App lock, Sounds, a debt's name)
  /// sets it again.
  Map<String, dynamic> _texts = {};
  String? _wording;

  /// What may show, as chosen. [shownLevel] is what applies.
  NotificationLevel get level => NotificationLevel.of(preferences['show']);
  NotificationLevel get shownLevel =>
      locked() ? NotificationLevel.private : level;

  /// What [item]'s notification says when it shows on [fireDate].
  NotificationText textFor(AgendaItem item, String fireDate) =>
      notificationText(
        item,
        level: level,
        locked: locked(),
        showDate: preferences['showDate'] == true,
        fireDate: fireDate,
        name: name?.call(item),
        use24h: PlatformDispatcher.instance.alwaysUse24HourFormat,
      );

  Future<void> initialize() async {
    try {
      _binding = WidgetsBinding.instance;
      _binding!.addObserver(this);
    } catch (_) {
      /* Pure domain tests have no native binding. */
    }
    for (final w in watch) {
      w.addListener(_wordingChanged);
    }
    _wording = _wordingNow();
    final texts = await store.db.getAll(
      'SELECT value FROM life_device WHERE key=?',
      ['reminder:texts'],
    );
    if (texts.isNotEmpty) {
      _texts = Map<String, dynamic>.from(
        jsonDecode(texts.single['value'] as String) as Map,
      );
    }
    for (final key in ['preferences', 'choices']) {
      final rows = await store.db.getAll(
        'SELECT value FROM life_device WHERE key=?',
        ['reminder:$key'],
      );
      if (rows.isNotEmpty) {
        final value = Map<String, dynamic>.from(
          jsonDecode(rows.single['value'] as String) as Map,
        );
        if (key == 'preferences') {
          preferences = value;
        } else {
          choices = value;
        }
      }
    }
    try {
      if (device case final NativeNotificationDevice native) {
        native.onClockChanged = () => unawaited(reconcile());
        native.onSnoozeQueued = () => unawaited(reconcile());
      }
      await device.initialize(_tap);
      ready = true;
      await reconcile();
    } catch (_) {
      status = 'Reminders can’t be set on this device right now. Everything stays in the app. Check your device’s settings, then try again.';
      notifyListeners();
    }
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(reconcile()),
    );
  }

  Future<void> _persist(String key, Map<String, dynamic> value) =>
      store.db.execute(
        'INSERT INTO life_device VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
        ['reminder:$key', jsonEncode(value)],
      );
  Future<void> configure(
    Map<String, dynamic> changes, {
    bool request = false,
  }) async {
    final wasEnabled = preferences['enabled'] == true;
    final next = {...preferences, ...changes};
    LifeTime.zone(
      next['timezone'] == 'Device' ? timezone : next['timezone'] as String,
    );
    LifeController.validateTime(next['start'] as String);
    LifeController.validateTime(next['end'] as String);
    if (next['start'] == next['end']) {
      lifeReject('Quiet hours need a different start and end.');
    }
    if (next['enabled'] == true && preferences['enabled'] != true) {
      next['enabledAt'] = clock().toUtc().toIso8601String();
    }
    if (request) {
      final permission = await device.permission(request: true);
      permissionKnown = permission != null;
      allowed = permission != false;
    }
    await _persist('preferences', next);
    preferences = next;
    if (wasEnabled &&
        next['enabled'] != true &&
        device is NativeNotificationDevice) {
      await (device as NativeNotificationDevice).cancel(999);
    }
    if (request &&
        !wasEnabled &&
        next['enabled'] == true &&
        allowed &&
        device is NativeNotificationDevice) {
      await (device as NativeNotificationDevice).confirmDeviceOptIn();
    }
    await reconcile();
  }

  Future<void> choose(AgendaItem item, String mode, String action) async {
    if (!reminderModes.contains(mode)) {
      lifeReject('Choose a supported reminder offset.');
    }
    final current = sources()
        .where((r) => r.id == item.id && r.generation == item.generation)
        .firstOrNull;
    if (current == null) {
      lifeReject('This item changed. Open it again to set its reminder.');
    }
    final choice = <String, dynamic>{
      'generation': item.generation,
      'mode': mode,
      'action': action,
      if (action == 'Snoozed 1 hour')
        'snooze': clock()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
    };
    final next = {...choices, item.id: choice};
    await _persist('choices', next);
    choices = next;
    await reconcile();
  }

  String _wordingNow() => '${locked()}|${sounds()}';

  /// App lock or Sounds changed: reword what's set, once per real change.
  void _wordingChanged() {
    final now = _wordingNow();
    if (now == _wording) return;
    _wording = now;
    unawaited(reconcile());
  }

  /// Snooze 1 hour from a notification: the same as the reminder's own
  /// Snooze 1 hour, so Settings shows it and it's dropped if the item
  /// changes. [until] is when a snooze pressed while Salapiya wasn't running
  /// was set for. False when the reminder isn't this profile's, or its item
  /// has changed.
  Future<bool> snoozeFromNotification(String key, {DateTime? until}) async {
    final rows = await store.db.getAll(
      'SELECT source_id,generation FROM device_reminder WHERE logical_key=?',
      [key],
    );
    final row = rows.firstOrNull;
    if (row == null || closed) return false;
    final item = sources()
        .where(
          (s) => s.id == row['source_id'] && s.generation == row['generation'],
        )
        .firstOrNull;
    if (item == null) return false;
    final previous = Map<String, dynamic>.from(choices[item.id] as Map? ?? {});
    final next = {
      ...choices,
      item.id: <String, dynamic>{
        'generation': item.generation,
        'mode': previous['generation'] == item.generation
            ? previous['mode'] ?? 'Inherited'
            : 'Inherited',
        'action': 'Snoozed 1 hour',
        'snooze': (until ?? clock().add(const Duration(hours: 1)))
            .toUtc()
            .toIso8601String(),
      },
    };
    await _persist('choices', next);
    choices = next;
    return true;
  }

  /// Records snoozes pressed while Salapiya wasn't running (Android's
  /// background handler, Windows before the window opened). Another
  /// profile's stay queued for it.
  Future<void> _takeSnoozes() async {
    final queued = await snoozes.read();
    if (queued.isEmpty) return;
    final kept = <QueuedSnooze>[];
    for (final s in queued) {
      final done = await snoozeFromNotification(s.key, until: s.until);
      if (!done && s.until.isAfter(clock().subtract(const Duration(days: 2)))) {
        kept.add(s);
      }
    }
    await snoozes.write(kept);
  }

  String state(AgendaItem item) =>
      sourceStates[item.id] ??
      (preferences['enabled'] == true ? 'Checking' : 'In the app only');
  Future<void> reconcile() {
    final next = _work.catchError((Object _) {}).then((_) => _reconcile());
    _work = next;
    return next;
  }

  Future<void> _reconcile() async {
    if (closed || !ready) return;
    try {
      await _takeSnoozes();
    } catch (_) {
      /* A snooze that can't be read stays queued for the next look. */
    }
    try {
      final deviceZone = await device.timezone();
      LifeTime.zone(deviceZone);
      timezone = preferences['timezone'] == 'Device'
          ? deviceZone
          : preferences['timezone'] as String;
      final permission = await device.permission();
      permissionKnown = permission != null;
      allowed = permission != false;
      final enabled = preferences['enabled'] == true && allowed;
      final now = clock().toUtc();
      final optin = DateTime.tryParse(
        preferences['enabledAt'] as String? ?? '',
      );
      final os = await device.pending();
      final rows = await store.db.getAll(
        'SELECT * FROM device_reminder ORDER BY os_id',
      );
      final existing = {
        for (final r in rows)
          r['logical_key'] as String: Map<String, dynamic>.from(r),
      };
      var nextId = rows.isEmpty
          ? int.parse(
                      sha256
                          .convert(utf8.encode(store.owner))
                          .toString()
                          .substring(0, 7),
                      radix: 16,
                    ) *
                    4 +
                1000
          : (rows.last['os_id'] as int) + 1;
      final desired = <String, Map<String, dynamic>>{};
      final currentSources = sources();
      final currentById = {
        for (final source in currentSources) source.id: source,
      };
      sourceStates.clear();
      views.clear();
      reconcileFailed = false;
      for (final item in currentSources) {
        final choice = Map<String, dynamic>.from(
          choices[item.id] as Map? ?? {},
        );
        final same = choice['generation'] == item.generation;
        final mode = choice['mode'] as String? ?? 'Inherited';
        final action = same ? choice['action'] as String? ?? '' : '';
        // Dismissed, then the item changed: the reminder is back, and says why.
        final returned = !same && choice['action'] == 'Dismissed';
        if (!enabled ||
            (preferences['modules'] as Map)[item.kind] != true ||
            mode == 'Off' ||
            action == 'Dismissed') {
          final refused = !allowed && preferences['enabled'] == true;
          sourceStates[item.id] = refused
              ? 'Your device is blocking this'
              : action == 'Dismissed'
              ? 'Dismissed'
              : 'In the app only';
          views[item.id] = ReminderView(
            refused
                ? ReminderState.blocked
                : !enabled
                ? ReminderState.off
                : action == 'Dismissed'
                ? ReminderState.dismissed
                : mode == 'Off'
                ? ReminderState.turnedOff
                : ReminderState.moduleOff,
          );
          continue;
        }
        final lead = switch (mode) {
          '15 minutes before' => const Duration(minutes: 15),
          '1 hour before' => const Duration(hours: 1),
          '1 day before' => const Duration(days: 1),
          '7 days before' => const Duration(days: 7),
          _ => Duration.zero,
        };
        final original =
            item.utc ?? LifeTime.instant(item.date, '09:00', timezone, 'Later');
        var at = original.subtract(lead);
        final snooze = action == 'Snoozed 1 hour'
            ? DateTime.tryParse(choice['snooze'] as String? ?? '')
            : null;
        if (snooze != null) at = snooze;
        at = deferQuiet(at, preferences, timezone);
        if (at.isAfter(now.add(const Duration(days: 90)))) {
          sourceStates[item.id] = 'More than 90 days away';
          views[item.id] = const ReminderView(ReminderState.far);
          continue;
        }
        final key = sha256
            .convert(
              utf8.encode(
                jsonEncode([
                  store.owner,
                  item.id,
                  item.generation,
                  mode,
                  snooze?.toIso8601String(),
                ]),
              ),
            )
            .toString();
        final previous = existing[key];
        if (previous != null &&
            [
              'elapsed',
              'suppressed',
              'dismissed',
            ].contains(previous['state'])) {
          sourceStates[item.id] = 'Its time has passed';
          views[item.id] = const ReminderView(ReminderState.passed);
          continue;
        }
        if (at.isBefore(now) || optin == null || at.isBefore(optin)) {
          sourceStates[item.id] = 'Its time has passed';
          views[item.id] = const ReminderView(ReminderState.passed);
          if (previous == null) {
            await store.db.execute(
              'INSERT INTO device_reminder VALUES(?,?,?,?,?,?,?)',
              [
                key,
                item.id,
                item.generation,
                nextId++,
                at.toUtc().toIso8601String(),
                'suppressed',
                item.sourceId,
              ],
            );
          }
          continue;
        }
        desired[key] = {
          'key': key,
          'item': item,
          'at': at.toUtc(),
          'id': previous?['os_id'] ?? nextId++,
        };
        views[item.id] = ReminderView(
          snooze != null ? ReminderState.snoozed : ReminderState.queued,
          at: at.toUtc(),
          returned: returned,
        );
      }
      final texts = <String, dynamic>{};
      final selected = desired.entries.toList()
        ..sort(
          (a, b) =>
              (a.value['at'] as DateTime).compareTo(b.value['at'] as DateTime),
        );
      bool invalidSource(Map<String, dynamic> row) {
        final current = currentById[row['source_id']],
            choice = choices[row['source_id']] as Map?;
        return !enabled ||
            current == null ||
            current.generation != row['generation'] ||
            (preferences['modules'] as Map)[current.kind] != true ||
            choice?['mode'] == 'Off' ||
            choice?['generation'] == row['generation'] &&
                choice?['action'] == 'Dismissed' ||
            desired.values.any(
              (v) => (v['item'] as AgendaItem).id == row['source_id'],
            );
      }

      final latePending = rows
          .where(
            (r) =>
                os.contains(r['os_id']) &&
                DateTime.parse(r['due_utc'] as String).isBefore(now) &&
                !invalidSource(Map<String, dynamic>.from(r)),
          )
          .length;
      final bounded = Map<String, Map<String, dynamic>>.fromEntries(
        selected.take((128 - latePending).clamp(0, 128)),
      );
      // Cancel obsolete generations before registering successors. Never touch
      // the journal or source business state from this adapter.
      for (final row in rows) {
        final id = row['os_id'] as int, key = row['logical_key'] as String;
        if (!bounded.containsKey(key)) {
          final at = DateTime.parse(row['due_utc'] as String);
          final invalid = invalidSource(Map<String, dynamic>.from(row));
          if ((invalid || at.isAfter(now)) &&
              ['prepared', 'scheduled', 'elapsed'].contains(row['state'])) {
            await device.cancel(id);
            await store.db.execute(
              'UPDATE device_reminder SET state=? WHERE logical_key=?',
              ['obsolete', key],
            );
          } else if (!os.contains(id) &&
              ['prepared', 'scheduled'].contains(row['state']) &&
              at.isBefore(now)) {
            await store.db.execute(
              "UPDATE device_reminder SET state='elapsed' WHERE logical_key=?",
              [key],
            );
          }
        }
      }
      for (final entry in bounded.entries) {
        final value = entry.value,
            item = value['item'] as AgendaItem,
            at = value['at'] as DateTime,
            id = value['id'] as int;
        await store.db.execute(
          'INSERT INTO device_reminder VALUES(?,?,?,?,?,?,?) ON CONFLICT(logical_key) DO UPDATE SET state=excluded.state,due_utc=excluded.due_utc',
          [
            entry.key,
            item.id,
            item.generation,
            id,
            at.toIso8601String(),
            'prepared',
            item.sourceId,
          ],
        );
        final text = textFor(item, reminderFireDate(item, at, timezone));
        final sound = sounds();
        final words = sha256
            .convert(utf8.encode('${text.title}\n${text.body}\n$sound'))
            .toString();
        if (!os.contains(id) ||
            existing[entry.key]?['due_utc'] != at.toIso8601String() ||
            _texts['$id'] != words) {
          if (os.contains(id)) await device.cancel(id);
          if (!sources().any(
            (s) => s.id == item.id && s.generation == item.generation,
          )) {
            await device.cancel(id);
            await store.db.execute(
              "UPDATE device_reminder SET state='obsolete' WHERE logical_key=?",
              [entry.key],
            );
            continue;
          }
          await device.schedule(
            id,
            at,
            ReminderPayload(
              entry.key,
              id: id,
              text: text,
              sound: sound,
            ).encode(),
            text: text,
            sound: sound,
          );
          texts['$id'] = words;
          if (at.isAfter(clock().toUtc()) &&
              !(await device.pending()).contains(id)) {
            throw StateError('The OS did not retain the requested schedule.');
          }
        }
        texts['$id'] = words;
        await store.db.execute(
          "UPDATE device_reminder SET state='scheduled' WHERE logical_key=?",
          [entry.key],
        );
        sourceStates[item.id] = 'Set on this device';
        views[item.id] = ReminderView(
          views[item.id]?.state == ReminderState.snoozed
              ? ReminderState.snoozed
              : ReminderState.scheduled,
          at: at,
          returned: views[item.id]?.returned ?? false,
        );
      }
      if (jsonEncode(texts) != jsonEncode(_texts)) {
        await _persist('texts', texts);
        _texts = texts;
      }
      status =
          '${device.capability}\n${!permissionKnown
              ? 'Windows hasn’t said whether these can show. Send a test to check.'
              : allowed
              ? 'Notifications are allowed.'
              : 'Your device is blocking these.'} ${bounded.length} set, the nearest 128 within 90 days.';
    } catch (_) {
      reconcileFailed = true;
      status = 'Reminders couldn’t be updated. Your records are fine. Reminders already set may still show. Try again.';
    }
    if (!closed) notifyListeners();
  }

  /// A tap or a button. Snooze is recorded where it is and opens nothing,
  /// so it never goes past App lock; Open and a tap wait for [navigate],
  /// which the shell holds until it's unlocked.
  void _tap(String payload, [String? actionId]) {
    if (closed) return;
    final press = readReminderPress(actionId, payload);
    if (press?.$1 == ReminderAction.snooze) {
      unawaited(_snoozePressed(press!.$2));
      return;
    }
    pendingTap = payload;
    if (navigate != null) unawaited(openPendingTap());
  }

  Future<void> _snoozePressed(ReminderPayload payload) async {
    if (await snoozeFromNotification(payload.key)) {
      await reconcile();
    } else if (device is NativeNotificationDevice) {
      // Another profile's reminder: it records the snooze when it opens.
      await NativeNotificationDevice.snoozeWithoutApp(
        ReminderAction.snooze.name,
        payload.encode(),
      );
    }
  }

  Future<void> openPendingTap() async {
    final payload = pendingTap;
    if (payload == null || navigate == null) return;
    pendingTap = null;
    final press = readReminderPress(null, payload);
    if (press == null) return;
    final rows = await store.db.getAll(
      'SELECT source_id,generation FROM device_reminder WHERE logical_key=?',
      [press.$2.key],
    );
    if (closed) return;
    final row = rows.firstOrNull;
    final item = row == null
        ? null
        : sources()
              .where(
                (s) =>
                    s.id == row['source_id'] &&
                    s.generation == row['generation'],
              )
              .firstOrNull;
    navigate?.call(item);
  }

  Future<List<Map<String, dynamic>>> history() async => (await store.db.getAll(
    'SELECT source_id,generation,due_utc,state FROM device_reminder ORDER BY os_id DESC LIMIT 100',
  )).map((r) => Map<String, dynamic>.from(r)).toList();
  Future<void> stop() async {
    closed = true;
    _timer?.cancel();
    _binding?.removeObserver(this);
    for (final w in watch) {
      w.removeListener(_wordingChanged);
    }
    await _work;
    if (device is NativeNotificationDevice) {
      await (device as NativeNotificationDevice).detach();
    }
  }

  Future<void> removeOwnedNotifications() async {
    await stop();
    final rows = await store.db.getAll('SELECT os_id FROM device_reminder');
    for (final row in rows) {
      await device.cancel(row['os_id'] as int);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(reconcile());
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }
}

DateTime deferQuiet(
  DateTime instant,
  Map<String, dynamic> prefs,
  String timezone,
) {
  if (prefs['quiet'] != true) return instant;
  final zone = LifeTime.zone(timezone),
      local = tz.TZDateTime.from(instant, zone);
  int minutes(String s) {
    final p = s.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  final start = minutes(prefs['start'] as String),
      end = minutes(prefs['end'] as String),
      value = local.hour * 60 + local.minute;
  final inside = start < end
      ? value >= start && value < end
      : value >= start || value < end;
  if (!inside) return instant;
  final date = DateTime.utc(
    local.year,
    local.month,
    local.day,
  ).add(Duration(days: start > end && value >= start ? 1 : 0));
  // DST gaps can move the quiet endpoint. Choose the first valid minute after
  // it, and the later fold if duplicated, preserving the quiet interval.
  for (var n = 0; n <= 180; n++) {
    final wall = date.add(Duration(minutes: end + n)),
        text = wall.toIso8601String();
    final candidates = LifeTime.candidates(
      text.substring(0, 10),
      text.substring(11, 16),
      timezone,
    );
    if (candidates.isNotEmpty) return candidates.last;
  }
  lifeReject(
    'Quiet hours can’t end at that time in this timezone. Choose another end time.',
  );
}
