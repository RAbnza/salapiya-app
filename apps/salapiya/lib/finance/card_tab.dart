import 'package:flutter/material.dart';

import '../app/history_data.dart' show HistoryPart, HistoryScope;
import '../app/history_page.dart' show showHistory;
import '../app/overview_cards.dart' show ActivityCard, civilLabel;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'card_cards.dart';
import 'card_data.dart';
import 'credit_data.dart';
import 'debt_cards.dart' show dueWhen;
import 'finance_screen.dart' show formTitles;
import 'money_data.dart';
import 'money_formulas.dart';

/// Credit & Installments (0.8, 16.7, R20; the tab's key stays `Cards`):
/// "What do I owe on my cards and pay-later accounts, what's due this month,
/// and how much credit is left?" Credit debt and available credit are never
/// shown as money you have.
class CardsTab extends StatelessWidget {
  const CardsTab({super.key, required this.source, required this.onActivity});

  /// How many records Recent card activity shows.
  static const recentRows = 10;
  final MoneySource source;

  /// Opens Activity, narrowed to cards.
  final VoidCallback onActivity;

  void add() => source.actions.form('creditCard', formTitles['creditCard']!);
  void addLater() => source.actions.form('payLater', formTitles['payLater']!);

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final s = source.snapshot, today = source.today;
    final complete = source.complete, hidden = source.hidden;
    final amount = source.amount, actions = source.actions;
    final summary = CardsSummary(
      complete ? cardRows(s, today) : const <CardRow>[],
    );
    if (complete && summary.cards.isEmpty) {
      return SurfaceCard(
        key: const ValueKey('cards-empty'),
        child: EmptyState(
          icon: Icons.credit_card_outlined,
          title: 'No cards or pay later yet',
          message: 'Add a credit card or a pay-later account like SPayLater to track what you owe, each month’s payments and what’s left.',
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              AppButton(
                'Add a card',
                key: const ValueKey('cards-add'),
                icon: Icons.add,
                onPressed: add,
              ),
              AppButton.secondary(
                formTitles['payLater']!,
                key: const ValueKey('cards-add-later'),
                icon: Icons.shopping_bag_outlined,
                onPressed: addLater,
              ),
            ],
          ),
        ),
      );
    }
    String? known(BigInt v) => complete ? amount(v) : null;
    final trend = complete && !hidden;
    final dues = complete ? cardDues(s, today) : const <CardDue>[];
    final overdue = dues.where((d) => d.item.days < 0).length;
    final next = dues.firstOrNull;
    final months = cardDebtByMonth(s, today);
    final before = lastMonthEnd(today);
    Widget words(String text) =>
        MoneyAmount(text, size: MoneySize.tile, textAlign: TextAlign.start);
    const labels = [
      'Credit debt',
      'Due next',
      'Still due on statements',
      'Available credit',
    ];
    final limited = summary.limited.length;
    void explain(String title, List<FormulaLine> lines) => showFormulas(
      context,
      title: title,
      hidden: hidden,
      unavailable: !complete,
      lines: lines,
    );
    final tiles = <Widget>[
      TourTarget(
        id: 'cards-debt',
        child: KpiTile(
          key: const ValueKey('cards-debt'),
          labels: labels,
          accent: true,
          compactSpark: true,
          icon: Icons.credit_card_outlined,
          label: 'Credit debt',
          value: MoneyAmount(
            known(summary.owed),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
          ),
          change: trend
              ? ChangeLine.between(
                  summary.owed,
                  months[months.length - 2].$2,
                  versus: 'since ${civilLabel(before)}',
                  meaning: ChangeMeaning.riseIsBad,
                )
              : null,
          spark: trend ? [for (final m in months) m.$2] : const [],
          caption: 'Not counted in Available money',
          formulas: () => explain(
            'Credit debt',
            cardDebtFormulas(
              amount,
              owed: [for (final c in summary.cards) c.owed],
              total: summary.owed,
              credit: summary.credit,
              before: months[months.length - 2].$2,
              since: civilLabel(before),
            ),
          ),
        ),
      ),
      TourTarget(
        id: 'cards-due-next',
        child: KpiTile(
          key: const ValueKey('cards-due-next'),
          labels: labels,
          icon: Icons.event_outlined,
          label: 'Due next',
          value: !complete
              ? MoneyAmount(
                  null,
                  size: MoneySize.tile,
                  textAlign: TextAlign.start,
                )
              : next == null
              ? words('Nothing due')
              : MoneyAmount(
                  amount(next.item.amount),
                  size: MoneySize.tile,
                  textAlign: TextAlign.start,
                ),
          caption: next == null
              ? null
              : overdue > 0
              ? '$overdue overdue · oldest ${next.name}'
              : '${next.name} · ${civilLabel(next.item.date)} · ${dueWhen(next.item.days)}',
        ),
      ),
      TourTarget(
        id: 'cards-still-due',
        child: KpiTile(
          key: const ValueKey('cards-still-due'),
          labels: labels,
          icon: Icons.receipt_long_outlined,
          label: 'Still due on statements',
          value: MoneyAmount(
            known(summary.stillDue),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
          ),
          caption: !complete
              ? null
              : summary.statementsDue == 0
              ? 'No statements to pay'
              : 'Newest statement on each card',
          formulas: () => explain(
            'Still due on statements',
            cardStillDueLines(amount, summary),
          ),
        ),
      ),
      TourTarget(
        id: 'cards-available',
        child: KpiTile(
          key: const ValueKey('cards-available'),
          labels: labels,
          icon: Icons.speed_outlined,
          label: 'Available credit',
          value: !complete
              ? MoneyAmount(
                  null,
                  size: MoneySize.tile,
                  textAlign: TextAlign.start,
                )
              : limited == 0
              ? words('No limit recorded')
              : MoneyAmount(
                  amount(summary.available),
                  size: MoneySize.tile,
                  textAlign: TextAlign.start,
                ),
          caption: !complete
              ? null
              : 'Not money you have · $limited of ${summary.cards.length} ${summary.cards.length == 1 ? 'account has' : 'accounts have'} a limit',
          // "No limit recorded" isn't worked out.
          formulas: complete && limited == 0
              ? null
              : () => explain(
                  'Available credit',
                  cardCreditLines(amount, summary),
                ),
        ),
      ),
    ];

    final credit = complete
        ? creditAccounts(s, today)
        : const <CreditAccount>[];
    final cards = TourTarget(
      id: 'cards-yours',
      child: YourCardsCard(
        key: const ValueKey('cards-yours'),
        summary: summary,
        accounts: credit,
        today: today,
        amount: amount,
        available: complete,
        hidden: hidden,
        onOpen: actions.openItem,
        onAdd: add,
        onPay: (a) => payMonth(actions, a, today),
        corner: complete
            ? CardMenu(
                key: const ValueKey('cards-menu'),
                tooltip: 'More',
                items: [
                  MenuItemButton(
                    key: const ValueKey('cards-history'),
                    leadingIcon: const Icon(Icons.history),
                    onPressed: () => showHistory(
                      context,
                      part: HistoryPart.money,
                      scope: HistoryScope.cards,
                    ),
                    child: const Text('History'),
                  ),
                ],
              )
            : null,
      ),
    );
    final due = TourTarget(
      id: 'cards-dues',
      child: CardDuesCard(
        key: const ValueKey('cards-dues'),
        dues: dues,
        amount: amount,
        available: complete,
        onLog: (d) => logCardPayment(actions, s, d.card, left: d.item.amount),
        onOpen: (d) => actions.openItem(d.source),
        onAll: actions.openCardDues,
      ),
    );
    final debt = TourTarget(
      id: 'cards-debt-chart',
      child: CardDebtCard(
        key: const ValueKey('cards-debt-chart'),
        months: months,
        amount: amount,
        available: complete,
        hidden: hidden,
      ),
    );
    final tasks = complete ? cardTasks(s, summary.cards) : const <CardTask>[];
    final attention = tasks.isEmpty
        ? null
        : TourTarget(
            id: 'cards-attention',
            child: CardTasksCard(
              key: const ValueKey('cards-attention'),
              tasks: tasks,
              onOpen: (t) => actions.openItem(t.id),
            ),
          );
    final activity = complete
        ? moneyActivity(s, source.categoryName, waiting: source.waiting)
              .where(
                (r) =>
                    r.type == ActivityType.cards &&
                    r.date.compareTo(today) <= 0,
              )
              .toList()
        : const <MoneyRow>[];
    final recent = TourTarget(
      id: 'cards-recent',
      child: ActivityCard(
        key: const ValueKey('cards-recent'),
        title: 'Recent card activity',
        caption: 'Newest first',
        action: CardLink(
          'See all',
          key: const ValueKey('cards-see-all'),
          onPressed: onActivity,
        ),
        rows: [
          for (final r in activity.take(recentRows))
            (
              icon: moneyIcon(r),
              title: r.title,
              date: r.date,
              category: r.categoryLabel.isEmpty ? r.label : r.categoryLabel,
              amount: complete ? r.shown(amount, hidden: hidden) : null,
              onTap: () => actions.openRecord(r.id),
            ),
        ],
        footer: ListEnd(
          key: const ValueKey('cards-recent-end'),
          label: activity.length > recentRows
              ? '${activity.length - recentRows} more in Activity'
              : 'That’s everything',
          onPressed: activity.length > recentRows ? onActivity : null,
        ),
        empty: !complete
            ? const NotAvailable(
                'Activity shows once your records are complete.',
              )
            : const EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No card activity yet',
                message: 'Purchases and payments on your cards show here.',
              ),
      ),
    );
    return DashboardGrid(
      key: const ValueKey('cards-grid'),
      cards: android
          ? null
          : [
              for (final t in tiles) (t, 3, 6),
              (cards, 8, 12),
              (due, 4, 12),
              (debt, attention == null ? 12 : 7, 12),
              ?(attention == null ? null : (attention, 5, 12)),
              (recent, 12, 12),
            ],
      // On phones Card debt takes the full width, its sparkline beside the
      // value; the next two tiles pair up.
      stacked: [
        KeyedSubtree(child: tiles.first),
        // A phone's way to the report (picked 29 November): under the accent
        // card, then each account.
        TourTarget(
          id: 'cards-report',
          child: AppButton.secondary(
            'Monthly report',
            key: const ValueKey('cards-report'),
            icon: Icons.table_chart_outlined,
            expand: true,
            onPressed: actions.openCreditReport,
          ),
        ),
        cards,
        tiles[1],
        tiles[2],
        KeyedSubtree(child: tiles[3]),
        due,
        ?attention,
        debt,
        recent,
      ],
    );
  }
}
