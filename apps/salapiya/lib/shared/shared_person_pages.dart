import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay, civilMonth;
import '../finance/money_cards.dart' show signedAmount;
import '../local/finance_domain.dart' show sumMinor;
import 'shared_balances_tab.dart'
    show CountedCard, SuggestedCard, balancesUnavailable;
import 'shared_cards.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';
import 'shared_pages.dart';
import 'shared_people_data.dart';
import 'group_page.dart';
import 'group_formulas.dart';

/// The pages Balances and People open: one person, two people, and the lists
/// made to show someone else (§2 Shareable views). Each reads the hub again
/// when it changes.

/// A small heading over a list inside a shareable card.
Widget _listHeading(BuildContext context, String label) {
  final c = CraftTheme.of(context);
  return Padding(
    padding: const EdgeInsets.only(top: Space.lg, bottom: Space.xs),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c.text),
    ),
  );
}

/// "12 Oct", for a table's date column.
String _shortDate(String date) =>
    '${civilMonth(date)} ${DateTime.parse(date).day}';

/// Everything between two people, with the running net (DOMAIN_RULES §17–18).
/// [list] is the shareable version: one heading, the totals and every item,
/// with no actions.
class SharedPairPage extends StatelessWidget {
  const SharedPairPage({
    super.key,
    required this.hub,
    required this.group,
    required this.a,
    required this.b,
    this.list = false,
  });
  final SharedHub hub;
  final String group, a, b;
  final bool list;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([hub, hub.session]),
    builder: (context, _) {
      final source = hub.source();
      final g = source.groups.where((x) => x.id == group).firstOrNull;
      if (g == null || !g.people.containsKey(a) || !g.people.containsKey(b)) {
        return sharedGonePage('Between two people', 'Balances');
      }
      return _PairPage(hub: hub, source: source, g: g, a: a, b: b, list: list);
    },
  );
}

class _PairPage extends StatelessWidget {
  const _PairPage({
    required this.hub,
    required this.source,
    required this.g,
    required this.a,
    required this.b,
    required this.list,
  });
  final SharedHub hub;
  final SharedSource source;
  final SharedGroup g;
  final String a, b;
  final bool list;

  @override
  Widget build(BuildContext context) {
    final flows = SharedFlows(hub);
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final amount = source.amount, me = g.participant(source.actor ?? '');
    final title = a == me
        ? 'You and ${g.personName(b)}'
        : '${g.personName(a)} and ${g.personName(b)}';
    final pair = source.complete
        ? pairBreakdown(g, a, b, me, source.today)
        : null;
    String words(BigInt net) => net > BigInt.zero
        ? owesWords(g, a, b, me)
        : net < BigInt.zero
        ? owesWords(g, b, a, me)
        : a == me
        ? 'Nothing between you'
        : 'Nothing between them';

    /// The running figure in words, so a row never reads "You owe −₱5.00".
    String soFar(BigInt net) => net == BigInt.zero
        ? 'All square so far'
        : '${words(net)} ${amount(net.abs())}';
    String mid(String words) =>
        words.startsWith('You ') ? 'you ${words.substring(4)}' : words;
    final explain =
        'Above zero, ${mid(owesWords(g, a, b, me))}. Below zero, ${mid(owesWords(g, b, a, me))}.';
    Widget total(PairBreakdown p) => Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: LabelAmount(
        key: const ValueKey('pair-total'),
        label: Text(words(p.net), style: text.titleSmall),
        amount: MoneyAmount(amount(p.net.abs())),
      ),
    );
    Widget table(PairBreakdown p) => AppTable(
      key: const ValueKey('pair-table'),
      dense: list,
      columns: const [
        (label: 'Date', flex: 0, width: dateColumn),
        (label: 'What', flex: 1, width: null),
      ],
      moneyColumns: const ['Change', 'So far'],
      rows: [
        for (final r in p.rows)
          () {
            final change = signedAmount(
              r.change,
              amount,
              hidden: source.hidden,
            );
            final net = signedAmount(r.net, amount, hidden: source.hidden);
            void open() => r.kind == PairRowKind.bill
                ? flows.openBill(context, g, r.id)
                : flows.openPayment(context, g, r.id);
            return AppTableRow(
              id: r.id,
              money: [change, net],
              spoken: [
                r.title,
                civilDay(r.date),
                if (r.detail.isNotEmpty) r.detail,
                'Change $change',
                soFar(r.net),
              ].join(', '),
              onTap: list ? null : open,
              cells: [
                Text(
                  _shortDate(r.date),
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(r.title, style: text.titleSmall),
                    if (r.detail.isNotEmpty)
                      Text(
                        r.detail,
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      ),
                  ],
                ),
              ],
              narrow: AdaptiveRow(
                key: ValueKey('pair-row-${r.id}'),
                title: r.title,
                subtitle: detailLine([
                  civilDay(r.date),
                  if (r.detail.isNotEmpty) r.detail,
                  soFar(r.net),
                ]),
                trailing: MoneyAmount(change),
                onTap: list ? null : open,
              ),
            );
          }(),
      ],
    );
    Widget notCounted(PairBreakdown p) => ListGroup(
      children: [
        for (final n in p.notCounted)
          AdaptiveRow(
            key: ValueKey('pair-waiting-${n.id}'),
            title: n.who,
            subtitle: detailLine([civilDay(n.date), paymentStatusLabel(n)]),
            trailing: MoneyAmount(amount(n.amount)),
            onTap: list ? null : () => flows.openPayment(context, g, n.id),
          ),
      ],
    );
    if (list) {
      return GroupPage(
        title: title,
        caption: g.name,
        child: OverviewCard(
          key: const ValueKey('shared-list'),
          title: 'All dates',
          caption: 'As of ${civilDay(source.today)} · Confirmed payments only',
          child: pair == null
              ? balancesUnavailable(source)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StatStrip(
                      stats: [
                        (
                          label: words(pair.net),
                          value: amount(pair.net.abs()),
                          detail: null,
                        ),
                        (
                          label: 'Expenses',
                          value: '${pair.bills}',
                          detail: null,
                        ),
                        (
                          label: 'Payments',
                          value: '${pair.payments}',
                          detail: null,
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.md),
                    Text(
                      explain,
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    ),
                    if (pair.rows.isNotEmpty) ...[
                      const SizedBox(height: Space.sm),
                      table(pair),
                    ],
                    total(pair),
                    if (pair.notCounted.isNotEmpty) ...[
                      _listHeading(context, 'Not counted'),
                      notCounted(pair),
                    ],
                    const ListEnd(),
                  ],
                ),
        ),
      );
    }
    final net = pair?.net ?? BigInt.zero;
    final aName = a == me ? 'you' : g.personName(a);
    final bName = b == me ? 'you' : g.personName(b);
    String cap(String w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1);
    String owes(String who, String to) =>
        '${cap(who)} ${who == 'you' ? 'owe' : 'owes'} $to';
    final why = pair == null || net == BigInt.zero
        ? (a == me ? 'Between you' : 'Between them')
        : 'Why ${net > BigInt.zero ? owes(aName, bName) : owes(bName, aName)} ${amount(net.abs())}'
              .replaceFirst('Why You', 'Why you');
    final sum = pair == null ? null : pairSum(pair);
    Widget sumLine(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xxs),
      child: LabelAmount(
        key: key,
        label: Text(label, style: text.bodyMedium),
        amount: MoneyAmount(value),
      ),
    );
    String plural(int n, String one, String many) =>
        '$n ${n == 1 ? one : many}';
    final sumCard = sum == null
        ? null
        : OverviewCard(
            key: const ValueKey('pair-sum'),
            title: why,
            caption: 'How it adds up',
            info: () => showFormulas(
              context,
              title: 'Between ${a == me ? 'you' : g.personName(a)} and $bName',
              hidden: source.hidden,
              lines: [
                pairFormula(
                  amount,
                  first: cap(aName),
                  second: bName,
                  firstOwes: sum.aOwes,
                  secondOwes: sum.bOwes,
                  payments: -sum.payments,
                  net: sum.net,
                ),
              ],
            ),
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sumLine(
                  'Expenses that left ${aName == 'you' ? 'you' : aName} owing $bName · ${plural(sum.aBills, 'expense', 'expenses')}',
                  amount(sum.aOwes),
                  key: const ValueKey('pair-sum-a'),
                ),
                sumLine(
                  'Expenses that left $bName owing $aName · ${plural(sum.bBills, 'expense', 'expenses')}',
                  source.hidden ? amount(sum.bOwes) : '−${amount(sum.bOwes)}',
                  key: const ValueKey('pair-sum-b'),
                ),
                sumLine(
                  'Payments between ${a == me ? 'you' : 'them'} · ${plural(sum.paymentCount, 'payment', 'payments')}',
                  source.hidden || sum.payments == BigInt.zero
                      ? amount(sum.payments.abs())
                      : '${sum.payments > BigInt.zero ? '+' : '−'}${amount(sum.payments.abs())}',
                  key: const ValueKey('pair-sum-payments'),
                ),
                Divider(height: Space.md, color: c.divider),
                LabelAmount(
                  key: const ValueKey('pair-total'),
                  label: Text(words(net), style: text.titleSmall),
                  amount: MoneyAmount(
                    net == BigInt.zero ? null : amount(net.abs()),
                  ),
                ),
                if (pair!.projected != net) ...[
                  const SizedBox(height: Space.sm),
                  Text(
                    'If waiting payments are confirmed: ${pair.projected == BigInt.zero ? words(pair.projected) : '${words(pair.projected)} ${amount(pair.projected.abs())}'}',
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
                ],
              ],
            ),
          );
    final hero = OverviewCard(
      key: const ValueKey('pair-net'),
      title: a == me ? 'Between you' : 'Between them',
      caption: 'Confirmed payments only',
      accent: true,
      centered: true,
      corner: pair == null
          ? null
          : CardMenu(
              key: const ValueKey('pair-menu'),
              tooltip: 'More',
              items: [
                MenuItemButton(
                  key: const ValueKey('pair-page'),
                  leadingIcon: const Icon(Icons.open_in_new),
                  onPressed: () => flows.openPair(context, g, a, b, list: true),
                  child: const Text('Open as a list'),
                ),
              ],
            ),
      child: pair == null
          ? balancesUnavailable(source)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MoneyAmount(
                  net == BigInt.zero ? words(net) : amount(net.abs()),
                  kind: net == BigInt.zero
                      ? MoneyKind.neutral
                      : (net > BigInt.zero ? a : b) == me
                      ? MoneyKind.owed
                      : (net > BigInt.zero ? b : a) == me
                      ? MoneyKind.owedToYou
                      : MoneyKind.neutral,
                  size: MoneySize.tile,
                  textAlign: TextAlign.start,
                ),
                if (net != BigInt.zero)
                  Text(
                    words(net),
                    style: text.labelMedium?.copyWith(color: c.text),
                  ),
                if (pair.projected != net) ...[
                  const SizedBox(height: Space.sm),
                  FactRow(
                    'If waiting payments are confirmed',
                    pair.projected == BigInt.zero
                        ? words(pair.projected)
                        : '${words(pair.projected)} ${amount(pair.projected.abs())}',
                  ),
                ],
                const SizedBox(height: Space.sm),
                StatStrip(
                  stats: [
                    (label: 'Expenses', value: '${pair.bills}', detail: null),
                    (
                      label: 'Payments',
                      value: '${pair.payments}',
                      detail: null,
                    ),
                  ],
                ),
              ],
            ),
    );
    // Each step in words, oldest first: what the expense was, who paid and
    // both parts (`billSplit`), what it did between them, and where that left
    // them. No signs: a step says who owes whom.
    String step(PairRow r) {
      final did = r.change > BigInt.zero
          ? '${owes(aName, bName)} ${amount(r.change)}'
          : '${owes(bName, aName)} ${amount(-r.change)}';
      if (r.kind == PairRowKind.payment) {
        // A contribution to a plan's keeper says so (R13): the keeper holds
        // it for the plan until it's spent.
        final planId = (g.settlements[r.id]?['plan'] as String?) ?? '';
        final doc = planId.isEmpty ? null : hub.toolsFor(g).doc(planId);
        final kept =
            doc != null &&
            (doc.fields['keepers'] ?? '').contains(
              '${g.settlements[r.id]?['recipient']}=',
            );
        return detailLine([
          if (r.detail.isNotEmpty) r.detail,
          if (doc != null)
            kept
                ? 'Given for ${doc.fields['name']}, kept until it’s spent on it'
                : 'A contribution to ${doc.fields['name']}',
          'So this one: $did',
          'So far: ${soFar(r.net)}',
        ]);
      }
      final split = guarded(() => billSplit(g, r.id, me)) ?? const [];
      String part(String who) {
        final row = split.where((x) => x.person == who).firstOrNull;
        final name = who == me ? 'Your' : '${g.personName(who)}’s';
        return '$name part ${amount(row?.part ?? BigInt.zero)}';
      }

      return detailLine([
        paidBy(g, object(g.revision(r.id)['paid']), me),
        part(a),
        part(b),
        if (r.detail.isNotEmpty) r.detail,
        'So this one: $did',
        'So far: ${soFar(r.net)}',
      ]);
    }

    final statement = pair == null
        ? null
        : OverviewCard(
            key: const ValueKey('pair-statement'),
            title: 'Step by step',
            caption:
                'Oldest first: each expense and payment between ${a == me ? 'you' : 'them'}',
            child: pair.rows.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Nothing between them yet',
                    message: 'Expenses and payments they share show here.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListGroup(
                        leading: true,
                        children: [
                          for (final r in pair.rows)
                            AdaptiveRow(
                              key: ValueKey('pair-row-${r.id}'),
                              leading: r.kind == PairRowKind.bill
                                  ? Icons.receipt_long_outlined
                                  : Icons.payments_outlined,
                              title: '${_shortDate(r.date)} · ${r.title}',
                              subtitle: step(r),
                              trailing: MoneyAmount(amount(r.change.abs())),
                              onTap: () => r.kind == PairRowKind.bill
                                  ? flows.openBill(context, g, r.id)
                                  : flows.openPayment(context, g, r.id),
                            ),
                        ],
                      ),
                      total(pair),
                      const ListEnd(),
                    ],
                  ),
          );
    final waiting = pair == null || pair.notCounted.isEmpty
        ? null
        : OverviewCard(
            key: const ValueKey('pair-not-counted'),
            title: 'Not counted',
            caption: 'Waiting, disputed, cancelled or reversed',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [notCounted(pair), const ListEnd()],
            ),
          );
    final debtor = net > BigInt.zero ? a : b,
        creditor = net > BigInt.zero ? b : a;
    final canLog =
        pair != null &&
        net != BigInt.zero &&
        source.complete &&
        cantAdd(source, g) == null &&
        canLogFor(g, debtor, me);
    return GroupPage(
      title: title,
      caption: g.name,
      actions: [
        if (canLog)
          AppButton(
            'Log payment',
            key: const ValueKey('pair-log'),
            icon: Icons.payments_outlined,
            onPressed: () => flows.logPayment(
              context,
              g,
              sender: debtor,
              recipient: creditor,
            ),
          ),
      ],
      // The sum first, which already answers why; then each step (Simpler
      // groups). Before the group's records are complete, the old hero says
      // they're not available yet.
      child: DashboardGrid(
        cards: isDesktop(context)
            ? [
                (sumCard ?? hero, waiting == null ? 12 : 8, 12),
                ?(waiting == null ? null : (waiting, 4, 12)),
                ?(statement == null ? null : (statement, 12, 12)),
              ]
            : null,
        stacked: [sumCard ?? hero, ?statement, ?waiting],
      ),
    );
  }
}

/// A role as a pill: an icon and words, never color alone.
Widget memberPill(SharedMember m) => !m.active && m.role != MemberRole.deleted
    ? const StatusPill('Left', icon: Icons.logout)
    : StatusPill(
        m.role.label,
        icon: switch (m.role) {
          MemberRole.owner => Icons.verified_user_outlined,
          MemberRole.admin => Icons.admin_panel_settings_outlined,
          MemberRole.member => Icons.person_outline,
          MemberRole.notRegistered => Icons.person_off_outlined,
          MemberRole.deleted => Icons.no_accounts_outlined,
        },
        tone: m.role == MemberRole.owner || m.role == MemberRole.admin
            ? PillTone.information
            : PillTone.neutral,
      );

/// One person: how their balance adds up, their bills and payments, and
/// their history in the group (DOMAIN_RULES §47). [list] is the shareable
/// version, with no actions.
class SharedPersonPage extends StatelessWidget {
  const SharedPersonPage({
    super.key,
    required this.hub,
    required this.group,
    required this.person,
    this.list = false,
  });
  final SharedHub hub;
  final String group, person;
  final bool list;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([hub, hub.session]),
    builder: (context, _) {
      final source = hub.source();
      final g = source.groups.where((x) => x.id == group).firstOrNull;
      if (g == null || !g.people.containsKey(person)) {
        return sharedGonePage('Person', 'People');
      }
      return _PersonPage(
        hub: hub,
        source: source,
        g: g,
        person: person,
        list: list,
      );
    },
  );
}

class _PersonPage extends StatelessWidget {
  const _PersonPage({
    required this.hub,
    required this.source,
    required this.g,
    required this.person,
    required this.list,
  });
  final SharedHub hub;
  final SharedSource source;
  final SharedGroup g;
  final String person;
  final bool list;

  @override
  Widget build(BuildContext context) {
    final flows = SharedFlows(hub);
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final amount = source.amount, me = g.participant(source.actor ?? '');
    final m = sharedMember(g, person);
    final you = person == me;
    final loaded = source.complete;
    final b = loaded ? personBreakdown(g, person) : null;
    final bills = loaded ? personBills(g, person) : const <PersonBill>[];
    final payments = loaded
        ? [
            for (final p in sharedPaymentRows(g, me, source.today))
              if (p.sender == person || p.recipient == person) p,
          ]
        : const <SharedPaymentRow>[];
    String words(BigInt position) => position > BigInt.zero
        ? (you ? 'You’re owed' : 'They’re owed')
        : position < BigInt.zero
        ? (you ? 'You owe the group' : 'They owe the group')
        : 'All square';
    Widget line(String label, BigInt value, {String? sign}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: LabelAmount(
        label: Text(label, style: text.bodyMedium),
        amount: MoneyAmount(
          source.hidden || sign == null || value == BigInt.zero
              ? amount(value)
              : '$sign${amount(value)}',
        ),
      ),
    );
    Widget adds(PersonBreakdown b) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line('Paid across expenses', b.paid, sign: '+'),
        line(
          you ? 'Your part of expenses' : 'Their part of expenses',
          b.part,
          sign: '−',
        ),
        line('Payments made, confirmed', b.sent, sign: '+'),
        line('Payments received, confirmed', b.received, sign: '−'),
        Divider(height: Space.sm, color: c.divider),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: LabelAmount(
            key: const ValueKey('person-position'),
            label: Text(words(b.position), style: text.titleSmall),
            amount: MoneyAmount(
              amount(b.position.abs()),
              kind: b.position == BigInt.zero || !you
                  ? MoneyKind.neutral
                  : b.position > BigInt.zero
                  ? MoneyKind.owedToYou
                  : MoneyKind.owed,
            ),
          ),
        ),
        if (b.waitingOut > BigInt.zero || b.waitingIn > BigInt.zero) ...[
          Divider(height: Space.sm, color: c.divider),
          Text(
            'Not counted until confirmed',
            style: text.labelMedium?.copyWith(color: c.secondary),
          ),
          if (b.waitingOut > BigInt.zero) line('Payments made', b.waitingOut),
          if (b.waitingIn > BigInt.zero) line('Payments received', b.waitingIn),
        ],
      ],
    );
    Widget billTable() => AppTable(
      key: const ValueKey('person-bills-table'),
      dense: list,
      columns: const [
        (label: 'Date', flex: 0, width: dateColumn),
        (label: 'Expense', flex: 1, width: null),
      ],
      moneyColumns: const ['Paid', 'Part'],
      rows: [
        for (final r in bills)
          AppTableRow(
            id: r.id,
            money: [amount(r.paid), amount(r.part)],
            spoken:
                '${r.name}, ${civilDay(r.date)}, paid ${amount(r.paid)}, part ${amount(r.part)}',
            onTap: list ? null : () => flows.openBill(context, g, r.id),
            cells: [
              Text(
                _shortDate(r.date),
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
              Text(r.name, style: text.titleSmall),
            ],
            narrow: AdaptiveRow(
              key: ValueKey('person-bill-${r.id}'),
              title: r.name,
              subtitle: detailLine([
                civilDay(r.date),
                'Paid ${amount(r.paid)}',
              ]),
              trailing: MoneyAmount(amount(r.part)),
              onTap: list ? null : () => flows.openBill(context, g, r.id),
            ),
          ),
      ],
    );
    final name = you ? 'You' : g.personName(person);
    if (list) {
      return GroupPage(
        title: name,
        caption: g.name,
        child: OverviewCard(
          key: const ValueKey('shared-list'),
          title: 'All dates',
          caption: 'As of ${civilDay(source.today)} · Confirmed payments only',
          child: b == null
              ? balancesUnavailable(source)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    adds(b),
                    if (bills.isNotEmpty) ...[
                      _listHeading(context, 'Expenses'),
                      billTable(),
                    ],
                    if (payments.isNotEmpty) ...[
                      _listHeading(context, 'Payments'),
                      paymentTable(context, g, payments, amount, null),
                    ],
                    const ListEnd(),
                  ],
                ),
        ),
      );
    }
    // Their standing by people: each pair between them and someone, which add
    // up to `positions()[person]`; the one between them and me first.
    final theirs = !loaded || !g.complete
        ? const <SharedEdge>[]
        : (pairsOf(g, person)..sort(
            (x, y) =>
                (x.sender == me || x.recipient == me) ==
                    (y.sender == me || y.recipient == me)
                ? 0
                : (x.sender == me || x.recipient == me)
                ? -1
                : 1,
          ));
    final headline = b == null
        ? name
        : you
        ? (b.position == BigInt.zero
              ? 'You’re all square'
              : 'How your ${amount(b.position.abs())} adds up')
        : b.position == BigInt.zero
        ? '${g.personName(person)} is all square'
        : '${g.personName(person)} ${b.position > BigInt.zero ? 'is owed' : 'owes'} ${amount(b.position.abs())}';
    final byPeople = OverviewCard(
      key: const ValueKey('person-by-people'),
      title: headline,
      info: b == null
          ? null
          : () => showFormulas(
              context,
              title: you
                  ? 'Your standing'
                  : '${g.personName(person)}\u2019s standing',
              hidden: source.hidden,
              lines: personFormulas(
                amount,
                name: you ? 'Your' : g.personName(person),
                paid: b.paid,
                part: b.part,
                sent: b.sent,
                received: b.received,
                position: b.position,
                pairs: [
                  for (final e in theirs)
                    e.recipient == person ? e.amount : -e.amount,
                ],
              ),
            ),
      caption: 'Between them and each person',
      accent: true,
      child: b == null
          ? balancesUnavailable(source)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (theirs.isEmpty)
                  Text(
                    'Nobody owes anyone here, and nobody owes them.',
                    style: text.bodyMedium,
                  )
                else
                  ListGroup(
                    leading: true,
                    children: [
                      for (final e in theirs)
                        AdaptiveRow(
                          key: ValueKey(
                            'person-pair-${e.sender}-${e.recipient}',
                          ),
                          leading: e.recipient == person
                              ? Icons.south_west
                              : Icons.north_east,
                          title: owesWords(g, e.sender, e.recipient, me),
                          subtitle: 'Step by step',
                          trailing: MoneyAmount(amount(e.amount)),
                          onTap: () => flows.openPair(
                            context,
                            g,
                            person,
                            e.sender == person ? e.recipient : e.sender,
                          ),
                        ),
                    ],
                  ),
                Divider(height: Space.md, color: c.divider),
                // Inset as the rows are, its amount under theirs, clear of
                // their chevrons (review 6).
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: ListRow.horizontalPadding,
                    end:
                        ListRow.horizontalPadding +
                        ListRow.leadingSize(context) +
                        Space.sm,
                  ),
                  child: LabelAmount(
                    key: const ValueKey('person-position'),
                    label: Text(words(b.position), style: text.titleSmall),
                    amount: MoneyAmount(
                      amount(b.position.abs()),
                      kind: b.position == BigInt.zero || !you
                          ? MoneyKind.neutral
                          : b.position > BigInt.zero
                          ? MoneyKind.owedToYou
                          : MoneyKind.owed,
                    ),
                  ),
                ),
              ],
            ),
    );
    final balance = OverviewCard(
      key: const ValueKey('person-balance'),
      title: 'Paid and part',
      caption: 'Refunds applied · confirmed payments only',
      corner: b == null
          ? null
          : CardMenu(
              key: const ValueKey('person-menu'),
              tooltip: 'More',
              items: [
                MenuItemButton(
                  key: const ValueKey('person-page'),
                  leadingIcon: const Icon(Icons.open_in_new),
                  onPressed: () =>
                      flows.openPerson(context, g, person, list: true),
                  child: const Text('Open as a list'),
                ),
              ],
            ),
      child: b == null ? balancesUnavailable(source) : adds(b),
    );
    final about = OverviewCard(
      key: const ValueKey('person-about'),
      title: 'About',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FactRow('Role', m.role.label),
          if (m.joined != null) FactRow('Joined', civilDay(m.joined!)),
          if (m.left != null) FactRow('Left', civilDay(m.left!)),
          FactRow('Can', m.can),
        ],
      ),
    );
    final billCard = OverviewCard(
      key: const ValueKey('person-bills'),
      title: 'Expenses',
      caption: 'Newest first · refunds applied',
      child: !loaded
          ? balancesUnavailable(source)
          : bills.isEmpty
          ? const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No expenses yet',
              message: 'Expenses this person is in show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [billTable(), const ListEnd()],
            ),
    );
    final paymentCard = OverviewCard(
      key: const ValueKey('person-payments'),
      title: 'Payments',
      caption: 'Newest first',
      child: !loaded
          ? balancesUnavailable(source)
          : payments.isEmpty
          ? const EmptyState(
              icon: Icons.payments_outlined,
              title: 'No payments yet',
              message: 'Payments this person made or received show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                paymentTable(
                  context,
                  g,
                  payments,
                  amount,
                  (p) => flows.openPayment(context, g, p.id),
                ),
                const ListEnd(),
              ],
            ),
    );
    final events = memberHistory(g, person);
    final history = OverviewCard(
      key: const ValueKey('person-history'),
      title: 'In this group',
      caption: 'Their place in the group over time',
      child: events.isEmpty
          ? const EmptyState(
              icon: Icons.history,
              title: 'Nothing recorded',
              message: 'Added by an admin, with no account of their own.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  children: [
                    for (final e in events)
                      AdaptiveRow(
                        title: e.title,
                        subtitle: detailLine([
                          if (e.date != null) civilDay(e.date!),
                          if ((e.reason ?? '').isNotEmpty) e.reason!,
                        ]),
                      ),
                  ],
                ),
                const ListEnd(),
              ],
            ),
    );
    final anotherWay = FoldCard(
      key: const ValueKey('person-another-way'),
      icon: Icons.calculate_outlined,
      title: 'Another way to see it',
      summary: 'What they paid, their part and payments',
      children: [balance],
    );
    final details = FoldCard(
      key: const ValueKey('person-details'),
      icon: Icons.info_outline,
      title: 'Details',
      summary: [
        m.role.label,
        if (m.joined != null) 'joined ${civilDay(m.joined!)}',
      ].join(' · '),
      children: [about, history],
    );
    final between = !you && me != null;
    final choices = memberChoices(g, me, person);
    return GroupPage(
      title: name,
      caption: [
        if (you) g.personName(person),
        g.name,
        if (m.joined != null) 'Joined ${civilDay(m.joined!)}',
      ].join(' · '),
      status: memberPill(m),
      actions: [
        if (between)
          AppButton.secondary(
            'Between you',
            key: const ValueKey('person-between'),
            icon: Icons.swap_horiz,
            onPressed: () => flows.openPair(context, g, me, person),
          ),
        if (choices.any)
          CardMenu(
            key: const ValueKey('person-actions'),
            tooltip: 'More',
            items: [
              // A code for one person (16.6 review): first, as the quick way.
              if (choices.claim)
                MenuItemButton(
                  key: const ValueKey('person-claim-code'),
                  leadingIcon: const Icon(Icons.link),
                  onPressed: () => flows.makeCode(context, g, person: person),
                  child: const Text('Invite them with a code'),
                ),
              if (choices.claim)
                MenuItemButton(
                  key: const ValueKey('person-claim'),
                  leadingIcon: const Icon(Icons.mail_outline),
                  onPressed: () => flows.invite(context, g, person: person),
                  child: const Text('Invite them by email'),
                ),
              if (choices.rename)
                MenuItemButton(
                  key: const ValueKey('person-rename'),
                  leadingIcon: const Icon(Icons.edit_outlined),
                  onPressed: () => flows.rename(context, g, person: person),
                  child: const Text('Rename'),
                ),
              if (choices.makeAdmin)
                MenuItemButton(
                  key: const ValueKey('person-make-admin'),
                  leadingIcon: const Icon(Icons.admin_panel_settings_outlined),
                  onPressed: () =>
                      flows.role(context, g, admin: true, person: person),
                  child: const Text('Make admin'),
                ),
              if (choices.removeAdmin)
                DeleteMenuItem(
                  key: const ValueKey('person-remove-admin'),
                  label: 'Remove admin',
                  icon: Icons.remove_moderator_outlined,
                  onPressed: () =>
                      flows.role(context, g, admin: false, person: person),
                ),
              if (choices.makeOwner)
                MenuItemButton(
                  key: const ValueKey('person-make-owner'),
                  leadingIcon: const Icon(Icons.swap_horiz),
                  onPressed: () => flows.transfer(context, g, person: person),
                  child: const Text('Make them the main admin'),
                ),
              if (choices.remove)
                DeleteMenuItem(
                  key: const ValueKey('person-remove'),
                  label: 'Remove from group',
                  icon: Icons.person_remove_outlined,
                  onPressed: () => flows.remove(context, g, person: person),
                ),
            ],
          ),
      ],
      // Their standing by people first; paid and part as another way to see
      // it, folded; then their expenses and payments; About and their place
      // in the group under Details (Simpler groups).
      child: DashboardGrid(
        cards: isDesktop(context)
            ? [
                (byPeople, 8, 12),
                (anotherWay, 4, 12),
                (billCard, 12, 12),
                (paymentCard, 12, 12),
                (details, 12, 12),
              ]
            : null,
        stacked: [byPeople, anotherWay, billCard, paymentCard, details],
      ),
    );
  }
}

/// Where everyone stands and who owes whom, for one screenshot.
class SharedWhoOwesPage extends StatelessWidget {
  const SharedWhoOwesPage({super.key, required this.hub, required this.group});
  final SharedHub hub;
  final String group;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([hub, hub.session]),
    builder: (context, _) {
      final source = hub.source();
      final g = source.groups.where((x) => x.id == group).firstOrNull;
      if (g == null) return sharedGonePage('Who owes whom', 'Balances');
      final amount = source.amount, me = g.participant(source.actor ?? '');
      final whole = source.complete && g.complete;
      final positions = whole ? guarded(g.positions) : null;
      final rows = whole ? whoOwesRows(g, me) : const <SharedEdge>[];
      return GroupPage(
        title: 'Who owes whom',
        caption: g.name,
        child: OverviewCard(
          key: const ValueKey('shared-list'),
          title: 'Where it stands',
          caption: 'As of ${civilDay(source.today)} · Confirmed payments only',
          child: positions == null
              ? balancesUnavailable(source)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SharedMoneyTable(
                      key: const ValueKey('who-owes-people'),
                      label: 'Person',
                      columns: const ['Where they stand'],
                      rows: [
                        for (final p in positions.entries)
                          (
                            personLabel(g, p.key, me),
                            [standsWords(p.key, p.value, me, amount)],
                          ),
                      ],
                    ),
                    if (rows.isNotEmpty) ...[
                      _listHeading(context, 'Between people'),
                      SharedMoneyTable(
                        key: const ValueKey('who-owes-pairs'),
                        label: 'Who',
                        columns: const ['Amount'],
                        rows: [
                          for (final e in rows)
                            (
                              owesWords(g, e.sender, e.recipient, me),
                              [amount(e.amount)],
                            ),
                        ],
                      ),
                    ],
                    const ListEnd(),
                  ],
                ),
        ),
      );
    },
  );
}

/// How the group adds up (Simpler groups): each person's paid, part and
/// confirmed payments, and where that leaves them, `positions()`. Everyone's
/// standing adds up to ₱0.00 (DOMAIN_RULES §19). Then Suggested payments, a
/// proposal, and what the balances count.
class SharedGroupSumPage extends StatelessWidget {
  const SharedGroupSumPage({super.key, required this.hub, required this.group});
  final SharedHub hub;
  final String group;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([hub, hub.session]),
    builder: (context, _) {
      final source = hub.source();
      final g = source.groups.where((x) => x.id == group).firstOrNull;
      if (g == null) return sharedGonePage('How the group adds up', 'Home');
      final flows = SharedFlows(hub);
      final text = Theme.of(context).textTheme;
      final c = CraftTheme.of(context);
      final amount = source.amount, me = g.participant(source.actor ?? '');
      final whole = source.complete && g.complete;
      final rows = whole ? groupRows(g, me) : const <GroupPersonRow>[];
      String stands(BigInt p, bool you) => p == BigInt.zero
          ? 'All square'
          : p > BigInt.zero
          ? (you ? 'You’re owed ${amount(p)}' : 'Is owed ${amount(p)}')
          : (you ? 'You owe ${amount(-p)}' : 'Owes ${amount(-p)}');
      final people = OverviewCard(
        key: const ValueKey('group-sum'),
        title: 'Everyone',
        info: () => showFormulas(
          context,
          title: 'How the group adds up',
          hidden: source.hidden,
          unavailable: !whole,
          lines: [
            for (final r in rows)
              personFormulas(
                amount,
                name: r.name,
                paid: r.b.paid,
                part: r.b.part,
                sent: r.b.sent,
                received: r.b.received,
                position: r.b.position,
                pairs: const [],
              ).first,
            groupSumFormula(amount, [for (final r in rows) r.b.position]),
          ],
        ),
        caption: 'Paid, part and confirmed payments, refunds applied',
        accent: true,
        child: !whole
            ? balancesUnavailable(source)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SharedMoneyTable(
                    key: const ValueKey('group-sum-table'),
                    label: 'Person',
                    columns: const ['Paid', 'Part', 'Sent', 'Received'],
                    rows: [
                      for (final r in rows)
                        (
                          r.name,
                          [
                            amount(r.b.paid),
                            amount(r.b.part),
                            amount(r.b.sent),
                            amount(r.b.received),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  ListGroup(
                    children: [
                      for (final r in rows)
                        AdaptiveRow(
                          key: ValueKey('group-sum-${r.person}'),
                          title: r.name,
                          subtitle: stands(r.b.position, r.person == me),
                          onTap: () => flows.openPerson(context, g, r.person),
                        ),
                    ],
                  ),
                  Divider(height: Space.md, color: c.divider),
                  Text(
                    'Everyone’s standing adds up to ${amount(sumMinor(rows.map((r) => r.b.position)))}: what some are owed, others owe.',
                    key: const ValueKey('group-sum-zero'),
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
                ],
              ),
      );
      final open = g.settlements.values
          .where((s) => s['state'] == 'pending')
          .length;
      final suggested = SuggestedCard(
        source: source,
        group: g,
        me: me,
        waiting: open,
        onLog: cantAdd(source, g) == null && g.people.length > 1
            ? (sender, recipient) => flows.logPayment(
                context,
                g,
                sender: sender,
                recipient: recipient,
              )
            : null,
        onPayments: () => Navigator.of(context).maybePop(),
      );
      final counted = CountedCard(source: source, group: g);
      return GroupPage(
        title: 'How the group adds up',
        caption: g.name,
        child: DashboardGrid(
          cards: isDesktop(context)
              ? [(people, 12, 12), (suggested, 7, 12), (counted, 5, 12)]
              : null,
          stacked: [people, suggested, counted],
        ),
      );
    },
  );
}
