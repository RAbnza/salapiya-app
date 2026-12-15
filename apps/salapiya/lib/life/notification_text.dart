import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../features/life/application/life_controller.dart' show AgendaItem;
import '../prototype/fixtures.dart' show DemoMoney;
import 'life_domain.dart' show LifeTime, careerEventKinds;
import 'native_notifications.dart' show reminderBody, reminderTitle;

/// What a reminder may say on this device (0.9, rule R4), from Settings ›
/// Notifications › What may show. Stored as its [name] in the reminder
/// preferences; anything else reads as [private].
enum NotificationLevel {
  /// Today's words: "Salapiya reminder", "You have something coming up."
  private('Private'),

  /// The type and the item: "Debt payment", "Car loan · due today".
  about('What it’s about'),

  /// The same, with the amount where there is one.
  amounts('What it’s about, with amounts');

  const NotificationLevel(this.label);
  final String label;

  static NotificationLevel of(Object? stored) =>
      values.where((l) => l.name == stored).firstOrNull ?? private;
}

/// A notification's two lines: [title] is the first (the type), [body] the
/// second (the item, when, and the amount if allowed). [amount] is the
/// amount shown, when one is.
class NotificationText {
  const NotificationText(this.title, this.body, {this.amount});
  final String title, body;
  final String? amount;

  @override
  bool operator ==(Object other) =>
      other is NotificationText &&
      other.title == title &&
      other.body == body &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(title, body, amount);

  @override
  String toString() => '$title / $body';
}

/// What [item]'s notification says, the one place that decides it.
///
/// - Private unless [level] says otherwise, and always Private while App
///   lock is on ([locked]), because a notification shows on a locked screen.
/// - Notes, contacts and company names never show: Career never reads the
///   item's title, which holds the company.
/// - An amount only at [NotificationLevel.amounts], and only for dues that
///   have one.
/// - [fireDate] is the day it shows, in the display timezone, so "today"
///   and "tomorrow" are true when it's read. With [showDate] the date
///   replaces those words.
/// - [name] is a better name than the item's own (a debt's name).
NotificationText notificationText(
  AgendaItem item, {
  NotificationLevel level = NotificationLevel.private,
  bool showDate = false,
  bool locked = false,
  required String fireDate,
  String? name,
  String Function(BigInt) money = DemoMoney.format,
  bool use24h = false,
}) {
  if (locked || level == NotificationLevel.private) {
    return NotificationText(
      reminderTitle,
      reminderBody(showDate: showDate, date: item.date),
    );
  }
  final career = item.kind == 'Career';
  final followUp = career && _careerKind(item) == 'Follow-up';
  final due =
      !const {'Personal', 'Meals'}.contains(item.kind) && (!career || followUp);
  final type = switch (item.kind) {
    'Debts' => 'Debt payment',
    'Cards' => 'Card payment',
    'Recurring' => 'Recurring bill',
    'Tasks' => 'Task',
    'Personal' => 'Event',
    'Learning' => 'Learning',
    'Books' => 'Book',
    'Meals' => 'Meal prep',
    'Group tasks' => 'Group task',
    'Career' when followUp => 'Career follow-up',
    'Career' => _careerKind(item) ?? 'Career',
    _ => 'Reminder',
  };
  final subject = career
      ? null
      : item.kind == 'Meals' && item.title.startsWith('Cook · ')
      ? item.title.substring('Cook · '.length)
      : name ?? item.title;
  final amount = level == NotificationLevel.amounts && item.amount != null
      ? money(item.amount!)
      : null;
  var when = _when(
    item,
    fireDate,
    showDate: showDate,
    due: due,
    use24h: use24h,
  );
  if (amount != null) when = '$amount $when';
  final body = [?subject, when].join(' · ');
  return NotificationText(
    type,
    body.isEmpty ? body : body[0].toUpperCase() + body.substring(1),
    amount: amount,
  );
}

/// A Career item's kind from its title ("Interview · ‹company›"), only when
/// it's one of the fixed kinds, so the company can never come through.
String? _careerKind(AgendaItem item) {
  if (item.id.startsWith('followUp:')) return 'Follow-up';
  final head = item.title.split(' · ').first;
  return careerEventKinds.contains(head) ? head : null;
}

/// "due today", "due tomorrow", "due Fri", "due 21 Dec", or with the date
/// "due 21 Dec 2026"; events drop "due" and add the time when they have one.
String _when(
  AgendaItem item,
  String fireDate, {
  required bool showDate,
  required bool due,
  required bool use24h,
}) {
  final day = DateTime.parse('${item.date}T00:00:00Z'),
      from = DateTime.parse('${fireDate}T00:00:00Z');
  final days = day.difference(from).inDays;
  final String date;
  if (showDate) {
    date = '${day.day} ${_months[day.month - 1]} ${day.year}';
  } else if (days < 0 && due) {
    return 'overdue';
  } else if (days == 0) {
    date = 'today';
  } else if (days == 1) {
    date = 'tomorrow';
  } else if (days > 1 && days < 7) {
    date = _weekdays[day.weekday - 1];
  } else {
    date = '${day.day} ${_months[day.month - 1]}';
  }
  final time = item.time.contains(':') ? _clock(item.time, use24h) : null;
  return [if (due) 'due', date, if (time != null) 'at $time'].join(' ');
}

String _clock(String time, bool use24h) {
  final p = time.split(':');
  final h = int.parse(p[0]), m = p[1].substring(0, 2);
  if (use24h) return '${p[0].padLeft(2, '0')}:$m';
  final twelve = h % 12 == 0 ? 12 : h % 12;
  return '$twelve:$m ${h < 12 ? 'AM' : 'PM'}';
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The day [at] falls on in [timezone], as `YYYY-MM-DD`.
String fireDateOf(DateTime at, String timezone) => tz.TZDateTime.from(
  at,
  LifeTime.zone(timezone),
).toIso8601String().substring(0, 10);

/// The day [item]'s reminder at [at] shows on, for "today" and "tomorrow".
/// An item with a time keeps its own timezone's date and time, so it's
/// compared in that zone; an all-day one reminds at 9:00 AM in the reminder
/// [timezone]. Mixing them read "tomorrow at 9:25 AM" at 9:25 AM (0.9, 9.7).
String reminderFireDate(AgendaItem item, DateTime at, String timezone) =>
    fireDateOf(at, item.time.contains(':') ? item.timezone : timezone);

/// What a scheduled reminder carries back when it's tapped or a button is
/// pressed: its logical key, and, so Snooze can show it again an hour later
/// without opening Salapiya, its OS id, its words and whether it chimes.
/// Kept by the OS with the notification, never shown.
class ReminderPayload {
  const ReminderPayload(this.key, {this.id, this.text, this.sound = true});
  final String key;
  final int? id;
  final NotificationText? text;
  final bool sound;

  static final _key = RegExp(r'^p5:([a-f0-9]{64})$');

  /// `p5:‹key›`, then a line of JSON with the rest.
  String encode() => [
    'p5:$key',
    if (id != null && text != null)
      jsonEncode({'i': id, 't': text!.title, 'b': text!.body, 's': sound}),
  ].join('\n');

  /// Null for anything that isn't one of ours. A payload from before 0.9
  /// has only the key line.
  static ReminderPayload? decode(String payload) {
    final lines = payload.split('\n');
    final match = _key.firstMatch(lines.first);
    if (match == null) return null;
    if (lines.length < 2) return ReminderPayload(match[1]!);
    try {
      final v = jsonDecode(lines[1]) as Map<String, dynamic>;
      return ReminderPayload(
        match[1]!,
        id: v['i'] as int,
        text: NotificationText(v['t'] as String, v['b'] as String),
        sound: v['s'] as bool? ?? true,
      );
    } catch (_) {
      return ReminderPayload(match[1]!);
    }
  }
}

/// What a press on a notification asked for.
enum ReminderAction { open, snooze }

/// Reads a press: Android names its button in `actionId`; Windows puts
/// `snooze:` or `open:` before the payload. A tap on the notification
/// itself opens.
(ReminderAction, ReminderPayload)? readReminderPress(
  String? actionId,
  String? payload,
) {
  var text = payload ?? '', action = ReminderAction.open;
  for (final a in ReminderAction.values) {
    if (text.startsWith('${a.name}:')) {
      action = a;
      text = text.substring(a.name.length + 1);
    }
  }
  if (actionId == ReminderAction.snooze.name) action = ReminderAction.snooze;
  final decoded = ReminderPayload.decode(text);
  return decoded == null ? null : (action, decoded);
}
