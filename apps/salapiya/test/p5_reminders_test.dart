import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/features/life/application/life_controller.dart';
import 'package:salapiya/life/device_reminders.dart';
import 'package:salapiya/life/life_controller.dart' show DurableLifeController;
import 'package:salapiya/life/life_domain.dart' show validateLifeView;
import 'package:salapiya/life/native_notifications.dart';
import 'package:salapiya/life/notification_text.dart';
import 'package:salapiya/local/local_store.dart';

import 'local_test_support.dart';

class FakeNotificationDevice implements NotificationDevice {
  bool granted = true;
  final Map<int, (DateTime, String)> scheduled = {};
  final Map<int, (NotificationText, bool)> words = {};
  int calls = 0, cancellations = 0;
  void Function(String, String?)? onTap;
  @override
  String get capability => 'Test double; no native delivery evidence';
  @override
  Future<void> initialize(void Function(String, String?) callback) async {
    onTap = callback;
  }

  @override
  Future<bool> permission({bool request = false}) async => granted;
  @override
  Future<String> timezone() async => 'Asia/Manila';
  @override
  Future<Set<int>> pending() async => scheduled.keys.toSet();
  @override
  Future<void> schedule(
    int id,
    DateTime at,
    String payload, {
    required NotificationText text,
    bool sound = true,
  }) async {
    calls++;
    scheduled[id] = (at, payload);
    words[id] = (text, sound);
  }

  @override
  Future<void> cancel(int id) async {
    cancellations++;
    scheduled.remove(id);
  }
}

void main() {
  group('what screens read', () {
    const future = '2099-01-01';
    AgendaItem item(String date, {int version = 1}) =>
        AgendaItem('i', 's', 'Tasks', 'A task', date, 'All day', version);
    Future<(LocalFixture, DeviceReminders, FakeNotificationDevice)> open(
      List<AgendaItem> Function() sources,
      DateTime now,
    ) async {
      final f = await LocalFixture.open(), native = FakeNotificationDevice();
      final d = DeviceReminders(
        f.store,
        sources,
        device: native,
        clock: () => now,
      );
      await d.initialize();
      await d.configure({'enabled': true}, request: true);
      return (f, d, native);
    }

    test('each state is readable, and the record never changes', () async {
      final now = DateTime.utc(2026, 11, 1, 1);
      var items = [item('2026-11-20')];
      final (f, d, native) = await open(() => items, now);
      expect(d.views['i']?.state, ReminderState.scheduled);
      expect(d.views['i']?.at, isNotNull);

      await d.choose(items.single, 'Off', 'Planned');
      expect(d.views['i']?.state, ReminderState.turnedOff);
      await d.choose(items.single, 'Inherited', 'Planned');
      expect(d.views['i']?.state, ReminderState.scheduled);

      await d.choose(items.single, 'Inherited', 'Dismissed');
      expect(d.views['i']?.state, ReminderState.dismissed);
      await d.choose(items.single, 'Inherited', 'Restored');
      expect(d.views['i']?.state, ReminderState.scheduled);

      await d.choose(items.single, 'Inherited', 'Dismissed');
      items = [item('2026-11-21', version: 2)];
      await d.reconcile();
      expect(d.views['i']?.state, ReminderState.scheduled);
      expect(d.views['i']?.returned, isTrue);

      await d.configure({
        'modules': {...d.preferences['modules'] as Map, 'Tasks': false},
      });
      expect(d.views['i']?.state, ReminderState.moduleOff);
      await d.configure({
        'modules': {...d.preferences['modules'] as Map, 'Tasks': true},
      });

      native.granted = false;
      await d.reconcile();
      expect(d.views['i']?.state, ReminderState.blocked);
      await d.stop();
      await f.close();
    });

    test('a time gone by reads as passed, and is never resent', () async {
      final now = DateTime.utc(2026, 11, 2, 2);
      final (f, d, native) = await open(() => [item('2026-11-01')], now);
      expect(d.views['i']?.state, ReminderState.passed);
      expect(native.scheduled, isEmpty);
      await d.stop();
      await f.close();
    });

    test('snoozing fires later, and shows until when', () async {
      final now = DateTime.utc(2026, 11, 2, 2);
      final items = [item('2026-11-01')];
      final (f, d, _) = await open(() => items, now);
      await d.choose(items.single, 'Inherited', 'Snoozed 1 hour');
      expect(d.views['i']?.state, ReminderState.snoozed);
      expect(d.views['i']?.at, now.add(const Duration(hours: 1)));
      await d.stop();
      await f.close();
    });

    test('what is too far off says so', () async {
      final now = DateTime.utc(2026, 11, 1, 1);
      final (f, d, _) = await open(() => [item(future)], now);
      expect(d.views['i']?.state, ReminderState.far);
      await d.stop();
      await f.close();
    });
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'local profile removal cancels only its recorded notification IDs',
    () async {
      final f = await LocalFixture.open(), native = FakeNotificationDevice();
      final d = DeviceReminders(f.store, () => [], device: native);
      try {
        await f.store.db.execute(
          'INSERT INTO device_reminder VALUES(?,?,?,?,?,?,?)',
          [
            'owned',
            'owned-source',
            '1',
            101,
            '2026-10-30T00:00:00Z',
            'scheduled',
            'owned',
          ],
        );
        native.scheduled[101] = (DateTime.utc(2026, 10, 30), 'owned');
        native.scheduled[202] = (DateTime.utc(2026, 10, 30), 'unrelated');
        await d.removeOwnedNotifications();
        expect(native.scheduled.containsKey(101), false);
        expect(native.scheduled.containsKey(202), true);
        expect(native.cancellations, 1);
      } finally {
        d.dispose();
        await f.close();
      }
    },
  );
  test('valid delayed OS alarms survive deadline passage, and stale shown generations are explicitly cancelled', () async {
    final f = await LocalFixture.open(), native = FakeNotificationDevice();
    var now = DateTime.utc(2026, 10, 26),
        items = [
          AgendaItem(
            'one',
            'owned',
            'Personal',
            'Private',
            '2026-10-26',
            '00:01',
            1,
            utc: DateTime.utc(2026, 10, 26, 0, 1),
            sourceGeneration: '1',
          ),
        ];
    final d = DeviceReminders(
      f.store,
      () => items,
      device: native,
      clock: () => now,
    );
    await d.initialize();
    await d.configure({'enabled': true, 'quiet': false});
    final id = native.scheduled.keys.single;
    now = now.add(const Duration(minutes: 2));
    await d.reconcile();
    expect(native.scheduled.keys, contains(id));
    expect(
      native.cancellations,
      0,
      reason: 'A still-current inexact OS alarm must not be cancelled merely because it is delayed.',
    );
    native.scheduled.clear();
    items = [];
    await d.reconcile();
    expect(
      native.cancellations,
      1,
      reason: 'Source completion must cancel even a previously displayed generation.',
    );
    await d.reconcile();
    expect(native.cancellations, 1);
    await d.stop();
    d.dispose();
    await f.close();
  });
  test('permission denial, restart, source correction, dismissal and snooze retain exact logical intent without business effects', () async {
    final f = await LocalFixture.open(), native = FakeNotificationDevice();
    var now = DateTime.utc(2026, 10, 26),
        items = <AgendaItem>[
          AgendaItem(
            'task:one',
            'source',
            'Tasks',
            'Private secret title',
            '2026-10-26',
            'All day',
            1,
            sourceGeneration: '1',
          ),
        ];
    final d = DeviceReminders(
      f.store,
      () => items,
      device: native,
      clock: () => now,
    );
    await d.initialize();
    expect(native.scheduled, isEmpty);
    native.granted = false;
    await d.configure({'enabled': true, 'quiet': false}, request: true);
    expect(native.scheduled, isEmpty);
    native.granted = true;
    await d.reconcile();
    expect(native.scheduled.length, 1);
    expect(native.calls, 1);
    final original = native.scheduled.values.single;
    expect(original.$2, startsWith('p5:'));
    expect(original.$2, isNot(contains('Private secret')));
    await d.reconcile();
    expect(native.calls, 1);
    items = [
      AgendaItem(
        'task:one',
        'source',
        'Tasks',
        'Renamed private title',
        '2026-10-27',
        'All day',
        2,
        sourceGeneration: '2',
      ),
    ];
    await d.reconcile();
    expect(native.cancellations, 1);
    expect(native.scheduled.length, 1);
    expect(native.calls, 2);
    await d.choose(items.single, 'Inherited', 'Dismissed');
    expect(native.scheduled, isEmpty);
    expect((await f.store.snapshot()).version, 0);
    expect((await f.store.lifeRecords()), isEmpty);
    await d.stop();
    d.dispose();
    final reopened = DeviceReminders(
      f.store,
      () => items,
      device: native,
      clock: () => now,
    );
    await reopened.initialize();
    expect(native.scheduled, isEmpty);
    expect(native.calls, 2);
    await reopened.choose(items.single, 'Inherited', 'Snoozed 1 hour');
    expect(
      native.scheduled.values.single.$1,
      now.add(const Duration(hours: 1)),
    );
    now = now.add(const Duration(hours: 2));
    native.scheduled.clear();
    await reopened.reconcile();
    expect(native.scheduled, isEmpty);
    final calls = native.calls;
    await reopened.reconcile();
    expect(native.calls, calls);
    items = [];
    await reopened.reconcile();
    expect(native.scheduled, isEmpty);
    await reopened.stop();
    reopened.dispose();
    await f.close();
  });
  test(
    'quiet hours cross midnight and DST without moving the source deadline',
    () {
      final prefs = {'quiet': true, 'start': '22:00', 'end': '07:00'};
      expect(
        deferQuiet(DateTime.utc(2026, 10, 26, 15), prefs, 'Asia/Manila'),
        DateTime.utc(2026, 10, 26, 23),
      );
      expect(
        deferQuiet(DateTime.utc(2026, 10, 26, 2), prefs, 'Asia/Manila'),
        DateTime.utc(2026, 10, 26, 2),
      );
      final gap = {'quiet': true, 'start': '22:00', 'end': '02:30'};
      expect(
        deferQuiet(DateTime.utc(2026, 3, 8, 5), gap, 'America/New_York'),
        DateTime.utc(2026, 3, 8, 7),
      );
    },
  );
  test('source staleness is rechecked on notification tap and independent module settings cancel schedules', () async {
    final f = await LocalFixture.open(), native = FakeNotificationDevice();
    var items = [
      AgendaItem(
        'one',
        'owned-record',
        'Personal',
        'Private event',
        '2026-10-27',
        '10:00',
        1,
        utc: DateTime.utc(2026, 10, 27, 2),
        sourceGeneration: 'one',
      ),
    ];
    final d = DeviceReminders(
      f.store,
      () => items,
      device: native,
      clock: () => DateTime.utc(2026, 10, 26),
    );
    await d.initialize();
    await d.configure({'enabled': true, 'quiet': false});
    AgendaItem? navigated;
    var tapped = false;
    d.navigate = (item) {
      navigated = item;
      tapped = true;
    };
    native.onTap!(native.scheduled.values.single.$2, null);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(navigated?.sourceId, 'owned-record');
    final payload = native.scheduled.values.single.$2;
    items = [];
    tapped = false;
    native.onTap!(payload, null);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(tapped, isTrue);
    expect(navigated, isNull);
    await d.reconcile();
    expect(native.scheduled, isEmpty);
    await d.stop();
    d.dispose();
    await f.close();
  });

  test('Meals cook days remind only once the Meals type is on', () async {
    // Meals isn't a Life module: life:view's Calendar keys stay as 0.7 has
    // them, so this build's backups still restore there.
    expect(reminderModules, isNot(contains('Meals')));
    expect(reminderTypes, [...reminderModules, 'Meals', 'Group tasks']);
    final f = await LocalFixture.open(), native = FakeNotificationDevice();
    expect(
      () => validateLifeView(
        Map<String, dynamic>.from(
          DurableLifeController(f.store).viewPreferences,
        ),
      ),
      returnsNormally,
    );
    const id = 'meals:plan:2026-11-22';
    final d = DeviceReminders(
      f.store,
      () => [
        const AgendaItem(
          id,
          'plan',
          'Meals',
          'Cook · Week 48 prep',
          '2026-11-22',
          'All day',
          1,
          sourceGeneration: id,
        ),
      ],
      device: native,
      clock: () => DateTime.utc(2026, 11, 1, 1),
    );
    await d.initialize();
    await d.configure({'enabled': true}, request: true);
    expect(d.preferences['modules']['Meals'], isFalse);
    expect(d.views[id]?.state, ReminderState.moduleOff);
    expect(native.scheduled, isEmpty);
    await d.configure({
      'modules': {...d.preferences['modules'] as Map, 'Meals': true},
    });
    expect(d.views[id]?.state, ReminderState.scheduled);
    expect(native.scheduled, hasLength(1));
    // A device that saved its choices before Meals existed has no key for
    // it, which reads as off.
    await d.configure({
      'modules': {for (final m in reminderModules) m: true},
    });
    expect(d.views[id]?.state, ReminderState.moduleOff);
    expect(native.scheduled, isEmpty);
    await d.stop();
    d.dispose();
    await f.close();
  });

  test('my group tasks remind only once the Group tasks type is on', () async {
    // Like Meals: not a Life module, off until turned on, and a device's
    // saved choices from before it read as off (0.8).
    expect(reminderModules, isNot(contains('Group tasks')));
    final f = await LocalFixture.open(), native = FakeNotificationDevice();
    const id = 'group-task:t1';
    final d = DeviceReminders(
      f.store,
      () => [
        const AgendaItem(
          id,
          't1',
          'Group tasks',
          'Call the plumber · Household',
          '2026-11-22',
          'All day',
          1,
          sourceGeneration: '$id:2026-11-22:1',
        ),
      ],
      device: native,
      clock: () => DateTime.utc(2026, 11, 1, 1),
    );
    await d.initialize();
    await d.configure({'enabled': true}, request: true);
    expect(d.preferences['modules']['Group tasks'], isFalse);
    expect(d.views[id]?.state, ReminderState.moduleOff);
    expect(native.scheduled, isEmpty);
    await d.configure({
      'modules': {...d.preferences['modules'] as Map, 'Group tasks': true},
    });
    expect(d.views[id]?.state, ReminderState.scheduled);
    expect(native.scheduled, hasLength(1));
    await d.configure({
      'modules': {for (final m in reminderModules) m: true},
    });
    expect(d.views[id]?.state, ReminderState.moduleOff);
    await d.stop();
    d.dispose();
    await f.close();
  });

  group('What may show and the buttons (0.9, R4)', () {
    final now = DateTime.utc(2026, 12, 14, 0);
    final debt = AgendaItem(
      'debt-due:1',
      'schedule-1',
      'Debts',
      'Car loan payment schedule',
      '2026-12-15',
      'All day',
      1,
      amount: BigInt.from(350000),
      sourceGeneration: 'g1',
    );

    test('the words follow the level, App lock and Sounds, and change what '
        'is set', () async {
      final f = await LocalFixture.open(), native = FakeNotificationDevice();
      final lock = ValueNotifier(false), sounds = ValueNotifier(true);
      final d = DeviceReminders(
        f.store,
        () => [debt],
        device: native,
        clock: () => now,
        locked: () => lock.value,
        sounds: () => sounds.value,
        watch: [lock, sounds],
        name: (item) => item.kind == 'Debts' ? 'Car loan' : null,
      );
      await d.initialize();
      await d.configure({'enabled': true, 'quiet': false});
      NotificationText text() => native.words.values.single.$1;
      expect(d.level, NotificationLevel.private);
      expect(text().title, reminderTitle);
      expect(native.scheduled.values.single.$2, isNot(contains('Car loan')));

      final calls = native.calls;
      await d.reconcile();
      expect(native.calls, calls, reason: 'Same words: nothing set again.');

      await d.configure({'show': NotificationLevel.amounts.name});
      expect(text().title, 'Debt payment');
      expect(text().body, 'Car loan · ₱3,500.00 due today');
      expect(native.words.values.single.$2, isTrue);

      await d.configure({'show': NotificationLevel.about.name});
      expect(text().body, 'Car loan · due today');

      // App lock on: held at Private, the choice kept for later.
      lock.value = true;
      await d.reconcile();
      expect(d.shownLevel, NotificationLevel.private);
      expect(d.level, NotificationLevel.about);
      expect(text().title, reminderTitle);
      lock.value = false;
      await d.reconcile();
      expect(text().title, 'Debt payment');

      // Sounds off: set again, silent.
      sounds.value = false;
      await d.reconcile();
      expect(native.words.values.single.$2, isFalse);

      // The words travel in the payload, for Snooze without the app.
      final payload = ReminderPayload.decode(
        native.scheduled.values.single.$2,
      )!;
      expect(payload.text, text());
      expect(payload.id, native.scheduled.keys.single);
      expect(payload.sound, isFalse);
      await d.stop();
      d.dispose();
      await f.close();
    });

    test('Snooze on a notification is the reminder\'s own Snooze 1 hour, '
        'and opens nothing', () async {
      final f = await LocalFixture.open(), native = FakeNotificationDevice();
      var clock = DateTime.utc(2026, 12, 15, 1, 0); // 9:00 in Manila
      final d = DeviceReminders(
        f.store,
        () => [debt],
        device: native,
        clock: () => clock,
        snoozes: MemorySnoozeQueue(),
      );
      await d.initialize();
      await d.configure({'enabled': true, 'quiet': false});
      AgendaItem? opened;
      var navigated = false;
      d.navigate = (item) {
        navigated = true;
        opened = item;
      };
      // It shows at 9:00; the fake keeps it as set.
      final payload = native.scheduled.values.single.$2;
      clock = clock.add(const Duration(minutes: 1));
      native.onTap!(payload, 'snooze');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await d.reconcile();
      expect(navigated, isFalse);
      expect(opened, isNull);
      expect(d.views[debt.id]?.state, ReminderState.snoozed);
      expect(
        native.scheduled.values.single.$1,
        clock.add(const Duration(hours: 1)),
      );
      // Windows says snooze: before the payload.
      native.onTap!('snooze:${native.scheduled.values.single.$2}', null);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(navigated, isFalse);

      // Open goes to the item, as a tap does.
      native.onTap!(native.scheduled.values.single.$2, 'open');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(opened?.id, debt.id);
      await d.stop();
      d.dispose();
      await f.close();
    });

    test('a snooze pressed while Salapiya was closed is recorded, and '
        'survives a restart', () async {
      final f = await LocalFixture.open(), native = FakeNotificationDevice();
      final queue = MemorySnoozeQueue();
      var clock = DateTime.utc(2026, 12, 15, 1, 0);
      DeviceReminders open() => DeviceReminders(
        f.store,
        () => [debt],
        device: native,
        clock: () => clock,
        snoozes: queue,
      );
      final d = open();
      await d.initialize();
      await d.configure({'enabled': true, 'quiet': false});
      final key = ReminderPayload.decode(native.scheduled.values.single.$2)!
          .key;
      await d.stop();
      d.dispose();

      // Pressed with Salapiya closed; another profile's waits its turn.
      final until = clock.add(const Duration(minutes: 61));
      await queue.add(QueuedSnooze(key, until));
      await queue.add(QueuedSnooze('f' * 64, until));
      clock = clock.add(const Duration(minutes: 5));
      final again = open();
      await again.initialize();
      expect(again.views[debt.id]?.state, ReminderState.snoozed);
      expect(again.views[debt.id]?.at, until);
      expect((await queue.read()).map((s) => s.key), ['f' * 64]);

      // Across a restart the snooze is still there.
      await again.stop();
      again.dispose();
      final third = open();
      await third.initialize();
      expect(third.views[debt.id]?.state, ReminderState.snoozed);
      expect(third.views[debt.id]?.at, until);
      await third.stop();
      third.dispose();
      await f.close();
    });
  });
}
