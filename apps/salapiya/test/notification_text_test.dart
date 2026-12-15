import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/features/life/application/life_controller.dart'
    show AgendaItem;
import 'package:salapiya/life/native_notifications.dart';
import 'package:salapiya/life/notification_text.dart';

// What may show (0.9, R4): one builder decides every notification's words.

const today = '2026-12-14';

AgendaItem item(
  String kind,
  String title, {
  String id = 'x',
  String date = today,
  String time = 'All day',
  BigInt? amount,
}) => AgendaItem(id, 's', kind, title, date, time, 1, amount: amount);

final samples = <String, AgendaItem>{
  'Debts': item(
    'Debts',
    'Car loan payment schedule',
    amount: BigInt.from(350000),
  ),
  'Cards': item('Cards', 'BPI Gold', amount: BigInt.from(1250050)),
  'Recurring': item('Recurring', 'Meralco', amount: BigInt.from(420000)),
  'Tasks': item('Tasks', 'Renew passport'),
  'Personal': item('Personal', 'Dinner with Ana', time: '19:30'),
  'Learning': item('Learning', 'Finish chapter 4'),
  'Books': item('Books', 'Return the library book'),
  'Career': item('Career', 'Follow-up · Acme Corp', id: 'followUp:a1'),
  'Meals': item('Meals', 'Cook · Weekday plan'),
  'Group tasks': item('Group tasks', 'Buy rice · Bahay'),
};

NotificationText words(
  AgendaItem i, {
  NotificationLevel level = NotificationLevel.about,
  bool locked = false,
  bool showDate = false,
  String fireDate = today,
  String? name,
}) => notificationText(
  i,
  level: level,
  locked: locked,
  showDate: showDate,
  fireDate: fireDate,
  name: name,
);

void main() {
  test('Private is the default and says nothing about the item', () {
    for (final i in samples.values) {
      final t = notificationText(i, fireDate: today);
      expect(t.title, reminderTitle);
      expect(t.body, reminderBody());
      expect(t.amount, isNull);
    }
  });

  test('every level for every type', () {
    final expected = <String, List<(String, String)>>{
      'Debts': [
        ('Debt payment', 'Car loan · due today'),
        ('Debt payment', 'Car loan · ₱3,500.00 due today'),
      ],
      'Cards': [
        ('Card payment', 'BPI Gold · due today'),
        ('Card payment', 'BPI Gold · ₱12,500.50 due today'),
      ],
      'Recurring': [
        ('Recurring bill', 'Meralco · due today'),
        ('Recurring bill', 'Meralco · ₱4,200.00 due today'),
      ],
      'Tasks': [
        ('Task', 'Renew passport · due today'),
        ('Task', 'Renew passport · due today'),
      ],
      'Personal': [
        ('Event', 'Dinner with Ana · today at 7:30 PM'),
        ('Event', 'Dinner with Ana · today at 7:30 PM'),
      ],
      'Learning': [
        ('Learning', 'Finish chapter 4 · due today'),
        ('Learning', 'Finish chapter 4 · due today'),
      ],
      'Books': [
        ('Book', 'Return the library book · due today'),
        ('Book', 'Return the library book · due today'),
      ],
      'Career': [
        ('Career follow-up', 'Due today'),
        ('Career follow-up', 'Due today'),
      ],
      'Meals': [
        ('Meal prep', 'Weekday plan · today'),
        ('Meal prep', 'Weekday plan · today'),
      ],
      'Group tasks': [
        ('Group task', 'Buy rice · Bahay · due today'),
        ('Group task', 'Buy rice · Bahay · due today'),
      ],
    };
    for (final MapEntry(key: kind, value: i) in samples.entries) {
      final name = kind == 'Debts' ? 'Car loan' : null;
      expect(
        words(i, level: NotificationLevel.private, name: name).title,
        reminderTitle,
        reason: kind,
      );
      for (final (n, level) in [
        NotificationLevel.about,
        NotificationLevel.amounts,
      ].indexed) {
        final t = words(i, level: level, name: name);
        expect((t.title, t.body), expected[kind]![n], reason: '$kind $level');
      }
    }
  });

  test('Career never shows the company, whatever the level', () {
    final steps = [
      samples['Career']!,
      item('Career', 'Interview · Acme Corp', time: '10:00'),
      item('Career', 'Acme Corp'), // not a known kind: nothing of the title
    ];
    for (final i in steps) {
      for (final level in NotificationLevel.values) {
        final t = words(i, level: level);
        expect('${t.title} ${t.body}', isNot(contains('Acme')));
      }
    }
    expect(words(steps[1]).title, 'Interview');
    expect(words(steps[1]).body, 'Today at 10:00 AM');
    expect(words(steps[2]).title, 'Career');
  });

  test('amounts only at the third level, and only where there is one', () {
    final debt = samples['Debts']!;
    expect(words(debt).amount, isNull);
    expect(words(debt).body, isNot(contains('₱')));
    expect(words(debt, level: NotificationLevel.amounts).amount, '₱3,500.00');
    expect(
      words(samples['Tasks']!, level: NotificationLevel.amounts).amount,
      isNull,
    );
  });

  test('held at Private while App lock is on', () {
    for (final i in samples.values) {
      for (final level in NotificationLevel.values) {
        final t = words(i, level: level, locked: true);
        expect(t.title, reminderTitle);
        expect(t.body, reminderBody());
        expect(t.amount, isNull);
      }
    }
    final dated = words(
      samples['Debts']!,
      level: NotificationLevel.amounts,
      locked: true,
      showDate: true,
    );
    expect(dated.body, reminderBody(showDate: true, date: today));
  });

  test('when it shows decides today and tomorrow; the date replaces them', () {
    final task = item('Tasks', 'Pay rent', date: '2026-12-18');
    expect(words(task, fireDate: '2026-12-18').body, 'Pay rent · due today');
    expect(words(task, fireDate: '2026-12-17').body, 'Pay rent · due tomorrow');
    expect(words(task, fireDate: '2026-12-14').body, 'Pay rent · due Fri');
    expect(words(task, fireDate: '2026-12-01').body, 'Pay rent · due 18 Dec');
    expect(words(task, fireDate: '2026-12-19').body, 'Pay rent · overdue');
    expect(
      words(task, fireDate: '2026-12-17', showDate: true).body,
      'Pay rent · due 18 Dec 2026',
    );
    expect(
      words(
        samples['Debts']!,
        level: NotificationLevel.amounts,
        name: 'Car loan',
        showDate: true,
      ).body,
      'Car loan · ₱3,500.00 due 14 Dec 2026',
    );
    expect(
      notificationText(
        samples['Personal']!,
        level: NotificationLevel.about,
        fireDate: today,
        use24h: true,
      ).body,
      'Dinner with Ana · today at 19:30',
    );
  });

  test('the payload carries the key, and the words for Snooze', () {
    final key = 'a' * 64;
    const t = NotificationText('Debt payment', 'Car loan · due today');
    final payload = ReminderPayload(key, id: 1234, text: t, sound: false);
    final back = ReminderPayload.decode(payload.encode())!;
    expect(back.key, key);
    expect(back.id, 1234);
    expect(back.text, t);
    expect(back.sound, isFalse);
    // Before 0.9 a payload was the key alone.
    expect(ReminderPayload.decode('p5:$key')!.key, key);
    expect(ReminderPayload.decode('p5:nothex'), isNull);
    expect(ReminderPayload.decode('something else'), isNull);
  });

  test('a press reads the same from Android and Windows', () {
    final payload = ReminderPayload(
      'b' * 64,
      id: 7,
      text: const NotificationText('Task', 'Pay rent · due today'),
    ).encode();
    expect(readReminderPress(null, payload)!.$1, ReminderAction.open);
    expect(readReminderPress('open', payload)!.$1, ReminderAction.open);
    expect(readReminderPress('snooze', payload)!.$1, ReminderAction.snooze);
    expect(
      readReminderPress('snooze:$payload', 'snooze:$payload')!.$1,
      ReminderAction.snooze,
    );
    expect(
      readReminderPress('open:$payload', 'open:$payload')!.$2.key,
      'b' * 64,
    );
    expect(readReminderPress('dismiss', 'dismiss'), isNull);
  });

  test(
    'the Windows toast has two lines, three buttons, and quiet when asked',
    () {
      const t = NotificationText('Debt payment', 'A & B <loan> · "due" today');
      final payload = ReminderPayload('c' * 64, id: 9, text: t).encode();
      final xml = windowsToast(payload, text: t, sound: true);
      expect(xml, contains('<text>Debt payment</text>'));
      expect(
        xml,
        contains('<text>A &amp; B &lt;loan&gt; · &quot;due&quot; today</text>'),
      );
      expect(xml, contains('content="Open"'));
      expect(xml, contains('content="Snooze 1 hour"'));
      expect(
        xml,
        contains(
          'content="Dismiss" arguments="dismiss" '
          'activationType="system"',
        ),
      );
      expect(xml, isNot(contains('<audio')));
      expect(xml, isNot(contains('\n')));
      expect(
        windowsToast(payload, text: t, sound: false),
        contains('<audio silent="true"/>'),
      );
    },
  );
}
