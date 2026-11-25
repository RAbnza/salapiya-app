import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_people_data.dart';
import 'group_formulas.dart';

/// Who owes whom and how everyone stands (Simpler groups): Home's Everyone
/// card, and the cards "How the group adds up" holds. Nothing here moves
/// money: these are records of what happened elsewhere, and suggestions are
/// only proposals. Every figure is the rules' own (`reciprocalPairs`,
/// `positions()`).

/// Why a card has no figures: the group is a partial copy, or the first
/// download isn't finished.
Widget balancesUnavailable(SharedSource source) => NotAvailable(
  source.complete
      ? 'You’ve left this group, so these figures aren’t complete.'
      : 'This shows once your records are complete.',
);

enum EveryoneView {
  pairs('Who owes whom'),
  people('Each person');

  const EveryoneView(this.label);
  final String label;
}

/// Everyone: every pair after netting (yours first), or each person's
/// standing in words. Rows open the pair's steps or the person's page. A
/// payment still waiting shows as a line on the row it touches.
class EveryoneCard extends StatefulWidget {
  const EveryoneCard({
    super.key,
    required this.source,
    required this.group,
    required this.onPair,
    required this.onPerson,
    required this.onPeople,
    this.onGroupSum,
    this.onPage,
    this.limit,
  });

  /// Rows shown before "N more", which opens the whole list as a page
  /// (Home beside the summary, review 1). Null shows every row.
  final int? limit;
  final SharedSource source;
  final SharedGroup group;
  final void Function(String a, String b) onPair;
  final ValueChanged<String> onPerson;

  /// Add someone, for a group of one.
  final VoidCallback onPeople;

  /// How the group adds up, and the shareable Who owes whom.
  final VoidCallback? onGroupSum, onPage;

  @override
  State<EveryoneCard> createState() => _EveryoneCardState();
}

class _EveryoneCardState extends State<EveryoneCard> {
  var view = EveryoneView.pairs;

  @override
  Widget build(BuildContext context) {
    final g = widget.group, source = widget.source, amount = source.amount;
    final me = g.participant(source.actor ?? '');
    final whole = source.complete && g.complete;
    final pairs = whole ? whoOwesRows(g, me) : const <SharedEdge>[];
    final sources = pairs.isEmpty
        ? const <(String, String), (int, int)>{}
        : pairSources(g);
    String waitingLine(String a, String b) {
      final w = waitingBetween(g, a, b);
      String one(String from, String to, BigInt v) =>
          '${amount(v)} from ${personLabel(g, from, me)} waiting for ${to == me ? 'you' : personLabel(g, to, me)} to confirm';
      return [
        if (w.aToB > BigInt.zero) one(a, b, w.aToB),
        if (w.bToA > BigInt.zero) one(b, a, w.bToA),
      ].join(' · ');
    }

    final positions = whole
        ? guarded(g.positions) ?? const <String, BigInt>{}
        : const <String, BigInt>{};
    final people = [
      for (final m in sharedMembers(g, me))
        if (m.active || positions[m.person] != BigInt.zero) m,
    ];

    Widget pairsList() => pairs.isEmpty
        ? const EmptyState(
            icon: Icons.handshake_outlined,
            title: 'All square',
            message: 'Nobody owes anyone here right now.',
          )
        : ListGroup(
            leading: true,
            children: [
              for (final e in pairs.take(widget.limit ?? pairs.length))
                () {
                  final behind =
                      sources[(e.sender, e.recipient)] ??
                      sources[(e.recipient, e.sender)] ??
                      (0, 0);
                  final waiting = waitingLine(e.sender, e.recipient);
                  return AdaptiveRow(
                    key: ValueKey('who-owes-${e.sender}-${e.recipient}'),
                    leading: e.recipient == me
                        ? Icons.south_west
                        : e.sender == me
                        ? Icons.north_east
                        : Icons.swap_horiz,
                    title: owesWords(g, e.sender, e.recipient, me),
                    subtitle: waiting.isNotEmpty
                        ? waiting
                        : sourceWords(behind.$1, behind.$2),
                    trailing: MoneyAmount(
                      amount(e.amount),
                      kind: e.sender == me
                          ? MoneyKind.owed
                          : e.recipient == me
                          ? MoneyKind.owedToYou
                          : MoneyKind.neutral,
                    ),
                    // The user's side comes first, so "You and Nico".
                    onTap: () => e.recipient == me
                        ? widget.onPair(e.recipient, e.sender)
                        : widget.onPair(e.sender, e.recipient),
                  );
                }(),
            ],
          );

    Widget peopleList() => ListGroup(
      children: [
        for (final m in people.take(widget.limit ?? people.length))
          () {
            final p = positions[m.person] ?? BigInt.zero;
            final you = m.person == me;
            final name = you ? 'You' : g.personName(m.person);
            return AdaptiveRow(
              key: ValueKey('everyone-${m.person}'),
              title: name,
              subtitle: detailLine([
                if (!m.active && m.role != MemberRole.deleted) 'Left',
                standingWords(p, you: you),
              ]),
              trailing: MoneyAmount(
                p == BigInt.zero ? null : amount(p.abs()),
                kind: !you || p == BigInt.zero
                    ? MoneyKind.neutral
                    : p > BigInt.zero
                    ? MoneyKind.owedToYou
                    : MoneyKind.owed,
              ),
              onTap: () => widget.onPerson(m.person),
            );
          }(),
      ],
    );

    // How each pair and the group add up (review 5).
    void explain() {
      showFormulas(
        context,
        title: 'Everyone',
        hidden: source.hidden,
        unavailable: !whole,
        seeAll: widget.onGroupSum,
        lines: [
          for (final e in pairs)
            if (pairBreakdown(g, e.sender, e.recipient, me, source.today)
                case final b?)
              () {
                final sum = pairSum(b);
                return pairFormula(
                  amount,
                  first: personLabel(g, e.sender, me),
                  second: personLabel(g, e.recipient, me),
                  firstOwes: sum.aOwes,
                  secondOwes: sum.bOwes,
                  payments: -sum.payments,
                  net: sum.net,
                );
              }(),
          groupSumFormula(amount, [
            for (final m in people) positions[m.person] ?? BigInt.zero,
          ]),
        ],
      );
    }

    return OverviewCard(
      key: const ValueKey('balances-who-owes'),
      title: 'Everyone',
      info: explain,
      caption: view == EveryoneView.pairs
          ? 'What each pair owes now'
          : 'Where each person stands now',
      // Under the title unless there's room beside it (review 1).
      stackBelow: rowBase * 2,
      trailing: !whole || g.people.length == 1
          ? null
          : MiniSegmented<EveryoneView>(
              key: const ValueKey('everyone-view'),
              label: 'Show',
              options: [for (final v in EveryoneView.values) (v, v.label)],
              selected: view,
              onSelected: (v) => setState(() => view = v),
            ),
      corner: !whole || (widget.onGroupSum == null && widget.onPage == null)
          ? null
          : CardMenu(
              key: const ValueKey('balances-who-owes-menu'),
              tooltip: 'More',
              items: [
                if (widget.onGroupSum != null)
                  MenuItemButton(
                    key: const ValueKey('everyone-group-sum'),
                    leadingIcon: const Icon(Icons.calculate_outlined),
                    onPressed: widget.onGroupSum,
                    child: const Text('How the group adds up'),
                  ),
                if (widget.onPage != null && pairs.isNotEmpty)
                  MenuItemButton(
                    key: const ValueKey('balances-who-owes-page'),
                    leadingIcon: const Icon(Icons.open_in_new),
                    onPressed: widget.onPage,
                    child: const Text('Open as a page'),
                  ),
              ],
            ),
      child: !whole
          ? balancesUnavailable(source)
          : g.people.length == 1
          ? EmptyState(
              icon: Icons.group_add_outlined,
              title: 'Just you so far',
              message: 'Add someone to this group to start sharing expenses.',
              action: AppButton(
                'Add someone',
                key: const ValueKey('balances-add-someone'),
                icon: Icons.person_add_alt_outlined,
                onPressed: widget.onPeople,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwipeChoices<EveryoneView>(
                  choices: EveryoneView.values,
                  selected: view,
                  onSelected: (v) => setState(() => view = v),
                  child: view == EveryoneView.pairs ? pairsList() : peopleList(),
                ),
                () {
                  final count = view == EveryoneView.pairs
                      ? pairs.length
                      : people.length;
                  final more = widget.limit == null
                      ? 0
                      : count - widget.limit!;
                  final open = view == EveryoneView.pairs
                      ? widget.onPage
                      : widget.onGroupSum;
                  return more > 0 && open != null
                      ? ListEnd(
                          key: const ValueKey('balances-who-owes-end'),
                          label: '$more more',
                          onPressed: open,
                        )
                      : const ListEnd(key: ValueKey('balances-who-owes-end'));
                }(),
              ],
            ),
    );
  }
}

/// Where someone stands, in words: "Is owed", "Owes the group", "All square".
String standingWords(BigInt position, {bool you = false}) => position >
        BigInt.zero
    ? (you ? 'You’re owed' : 'Is owed')
    : position < BigInt.zero
    ? (you ? 'You owe the group' : 'Owes the group')
    : 'All square';

/// One proposed way to even the group out (DOMAIN_RULES §20–22). It moves
/// nothing, doesn't claim to be the fewest payments, and pauses for a dispute.
class SuggestedCard extends StatelessWidget {
  const SuggestedCard({
    super.key,
    required this.source,
    required this.group,
    required this.me,
    required this.waiting,
    required this.onLog,
    required this.onPayments,
  });
  final SharedSource source;
  final SharedGroup group;
  final String? me;

  /// Payments still waiting, which aren't counted here.
  final int waiting;
  final void Function(String sender, String recipient)? onLog;
  final VoidCallback onPayments;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = group, amount = source.amount;
    final (state, rows) = source.complete
        ? sharedSuggestions(g)
        : (SuggestionState.unavailable, const <SuggestionRow>[]);
    String name(String person) => personLabel(g, person, me);
    return OverviewCard(
      key: const ValueKey('balances-suggested'),
      title: 'Suggested payments',
      caption: 'A proposal. Nothing changes until someone logs a payment.',
      child: switch (state) {
        SuggestionState.unavailable => balancesUnavailable(source),
        SuggestionState.paused => EmptyState(
          key: const ValueKey('balances-suggested-paused'),
          icon: Icons.pause_circle_outline,
          title: 'Paused while a payment is disputed',
          message: 'Suggestions come back once the dispute is answered.',
          action: AppButton.secondary(
            'See Payments',
            key: const ValueKey('balances-see-payments'),
            onPressed: onPayments,
          ),
        ),
        SuggestionState.none => const EmptyState(
          icon: Icons.check_circle_outline,
          title: 'Nothing to suggest',
          message: 'Everyone’s balance in the group is even.',
        ),
        SuggestionState.ready => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListGroup(
              children: [
                for (final s in rows)
                  AdaptiveRow(
                    key: ValueKey('suggestion-${s.sender}-${s.recipient}'),
                    title: '${name(s.sender)} → ${name(s.recipient)}',
                    subtitle: suggestionWords(s, g, me, amount),
                    trailing: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MoneyAmount(amount(s.amount)),
                        if (s.direct &&
                            onLog != null &&
                            canLogFor(g, s.sender, me))
                          CardLink(
                            'Log payment',
                            key: ValueKey('suggestion-log-${s.recipient}'),
                            chevron: false,
                            onPressed: () => onLog!(s.sender, s.recipient),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            if (waiting > 0) ...[
              const SizedBox(height: Space.sm),
              Text(
                waiting == 1
                    ? 'A payment still waiting isn’t counted here. Confirming it changes this.'
                    : '$waiting payments still waiting aren’t counted here. Confirming them changes this.',
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
            ],
            const ListEnd(key: ValueKey('balances-suggested-end')),
          ],
        ),
      },
    );
  }
}

/// Says whether a suggestion only pays what's owed. Past that it redirects
/// someone else's obligation, so it can't be done alone (DOMAIN_RULES §22).
String suggestionWords(
  SuggestionRow s,
  SharedGroup g,
  String? me,
  String Function(BigInt) amount,
) {
  final you = s.sender == me;
  final from = you ? 'You' : g.personName(s.sender);
  final to = s.recipient == me ? 'you' : g.personName(s.recipient);
  const agree = 'Everyone involved needs to agree first.';
  if (s.direct) return '$from ${you ? 'owe' : 'owes'} $to at least this';
  if (s.owed > BigInt.zero) {
    return 'More than the ${amount(s.owed)} ${you ? 'you owe' : '$from owes'} $to directly. $agree';
  }
  return '$from ${you ? 'don’t owe' : 'doesn’t owe'} $to directly. $agree';
}

/// What these balances are made of, and what they leave out.
class CountedCard extends StatelessWidget {
  const CountedCard({super.key, required this.source, required this.group});
  final SharedSource source;
  final SharedGroup group;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final amount = source.amount;
    final n = source.complete && group.complete ? balanceCounts(group) : null;
    Widget row(String label, int count, BigInt value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: LabelAmount(
        label: Text('$label · $count', style: text.bodyMedium),
        amount: MoneyAmount(amount(value)),
      ),
    );
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(bottom: Space.xxs),
      child: Text(label, style: text.labelMedium?.copyWith(color: c.secondary)),
    );
    return OverviewCard(
      key: const ValueKey('balances-counted'),
      title: 'What these balances count',
      caption: 'Everything in the group, taken together',
      child: n == null
          ? balancesUnavailable(source)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading('Counted'),
                row('Expenses', n.billCount, n.bills),
                row('Refunds', n.refundCount, n.refunds),
                row('Confirmed payments', n.confirmedCount, n.confirmed),
                const SizedBox(height: Space.sm),
                heading('Not counted'),
                row('Waiting', n.waitingCount, n.waiting),
                row('Disputed', n.disputedCount, n.disputed),
                const ListEnd(key: ValueKey('balances-counted-end')),
              ],
            ),
    );
  }
}
