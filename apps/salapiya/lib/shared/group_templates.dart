import '../lists/list_model.dart';
import 'group_plan_data.dart' show parseShares;
import 'shared_domain.dart';

/// Repeating bills (0.8, S3): a bill a group adds every month or week, kept
/// as a `billTemplate` list. A due period shows as ready to add until a bill
/// carrying its tag exists; nothing is ever added by itself, and the server
/// takes one bill per period.

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _short = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

DateTime _day(String civil) => DateTime.utc(
  int.parse(civil.substring(0, 4)),
  int.parse(civil.substring(5, 7)),
  int.parse(civil.substring(8, 10)),
);
String _civil(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
int _lastDay(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// One repeating bill as the screens read it.
class BillTemplate {
  const BillTemplate(this.doc);
  final ListDoc doc;
  String get id => doc.id;
  String get title => doc.fields['title'] ?? 'Bill';
  String get amount => doc.fields['amount'] ?? '';
  String get payer => doc.fields['payer'] ?? '';
  String get split => doc.fields['split'] ?? 'equal';
  bool get weekly => doc.fields['repeat'] == 'weekly';
  String get start => doc.fields['start'] ?? '';
  Map<String, String> get shares => parseShares(doc.fields['shares'] ?? '');

  /// Day of the month (1–31) or of the week (1 Monday – 7 Sunday); empty
  /// means the start's.
  int get day {
    final d = int.tryParse(doc.fields['day'] ?? '');
    if (d != null) return d;
    if (start.isEmpty) return 1;
    return weekly ? _day(start).weekday : _day(start).day;
  }

  /// "Every month on the 5th", "Every week on Monday".
  String get repeats => weekly
      ? 'Every week on ${weekdays[(day - 1).clamp(0, 6)]}'
      : 'Every month on day $day';

  /// Due dates from the start through [today], newest first. A monthly day
  /// past a month's end is that month's last day.
  List<String> dueThrough(String today, {int limit = 2}) {
    if (start.isEmpty || today.compareTo(start) < 0) return const [];
    final out = <String>[];
    final t = _day(today), s = _day(start);
    if (weekly) {
      var d = t.subtract(Duration(days: (t.weekday - day + 7) % 7));
      while (out.length < limit && !d.isBefore(s)) {
        out.add(_civil(d));
        d = d.subtract(const Duration(days: 7));
      }
    } else {
      var y = t.year, m = t.month;
      while (out.length < limit) {
        final d = DateTime.utc(y, m, day.clamp(1, _lastDay(y, m)));
        if (d.isBefore(s)) break;
        if (!d.isAfter(t)) out.add(_civil(d));
        m--;
        if (m == 0) {
          m = 12;
          y--;
        }
      }
    }
    return out;
  }

  /// The tag a bill for the period due on [due] carries.
  String tag(String due) => '$id:$due';

  /// "Rent for November", "Rent for the week of 23 Nov".
  String periodTitle(String due) {
    final d = _day(due);
    return weekly
        ? '$title for the week of ${d.day} ${_short[d.month - 1]}'
        : '$title for ${_months[d.month - 1]}';
  }
}

/// A period ready to add: its template and the day it's due.
typedef ReadyBill = ({BillTemplate template, String due});

/// The current and previous due periods of each repeating bill that no bill
/// in the group's records carries yet, oldest first. Older ones drop off;
/// nothing is stored for them.
List<ReadyBill> readyToAdd(
  Iterable<ListDoc> templates,
  SharedGroup g,
  String today, {
  Iterable<String> waiting = const [],
}) {
  final added = {
    for (final id in g.bills.keys)
      if (g.revision(id)['template'] case final String t) t,
    ...waiting,
  };
  final out = <ReadyBill>[];
  for (final d in templates) {
    if (d.archived) continue;
    final t = BillTemplate(d);
    for (final due in t.dueThrough(today)) {
      if (!added.contains(t.tag(due))) out.add((template: t, due: due));
    }
  }
  return out..sort((a, b) => a.due.compareTo(b.due));
}
