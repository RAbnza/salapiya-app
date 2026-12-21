import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import 'shared_cards.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// "Who paid whom, and what's waiting on someone?" (Simpler groups, picked 25
/// November): what's waiting for me first, then what's waiting for others,
/// then every payment. Who owes whom is on Home's summary, so it isn't here
/// again, and there are no tiles: each repeated a figure from elsewhere.
/// Nothing here moves money: these are records of payments made elsewhere.
class SharedPaymentsTab extends StatelessWidget {
  const SharedPaymentsTab({
    super.key,
    required this.source,
    required this.group,
    required this.onOpen,
    required this.onConfirm,
    required this.onPage,
    this.onConfirmFor,
    this.onConfirmMyself,
  });
  final SharedSource source;
  final SharedGroup group;
  final ValueChanged<SharedPaymentRow> onOpen;

  /// Null while there's no connection.
  final ValueChanged<SharedPaymentRow>? onConfirm, onConfirmFor;
  final ValueChanged<SharedPaymentRow>? onConfirmMyself;
  final VoidCallback onPage;

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final g = group, today = source.today, amount = source.amount;
    final me = g.participant(source.actor ?? '');
    final loaded = source.complete;
    final rows = loaded
        ? sharedPaymentRows(g, me, today)
        : const <SharedPaymentRow>[];
    final open = openPayments(rows);
    final mine = [
      for (final p in open)
        if (p.status == PaymentStatus.toConfirm) p,
    ];
    final others = [
      for (final p in open)
        if (p.status != PaymentStatus.toConfirm) p,
    ];
    final forYou = [
      for (final p in rows)
        if (p.role == PaymentRole.recipient &&
            p.status == PaymentStatus.confirmed &&
            p.confirmedForThem &&
            !p.manual)
          p,
    ];
    final waitingForYou = SharedWaitingCard(
      key: const ValueKey('shared-waiting'),
      title: 'Waiting for you',
      caption: 'Confirm what you got. It counts once you do.',
      accent: true,
      emptyMessage: 'Payments someone logged to you show here to confirm.',
      group: g,
      me: me,
      rows: mine,
      forYou: forYou,
      amount: amount,
      available: loaded,
      onOpen: onOpen,
      onConfirm: onConfirm,
      onConfirmMyself: onConfirmMyself,
    );
    final waitingForOthers = SharedWaitingCard(
      key: const ValueKey('shared-waiting-others'),
      title: 'Waiting for others',
      caption: 'Logged, and not confirmed yet',
      emptyMessage: 'Payments waiting on someone else show here.',
      group: g,
      me: me,
      rows: others,
      amount: amount,
      available: loaded,
      onOpen: onOpen,
      onConfirm: onConfirm,
      onConfirmFor: onConfirmFor,
    );
    final all = SharedPaymentsCard(
      key: ValueKey('payments-${g.id}'),
      group: g,
      rows: rows,
      amount: amount,
      available: loaded,
      onOpen: onOpen,
      onPage: onPage,
    );
    // The Groups tour's steps (1.0).
    final cards = [
      TourTarget(id: 'group-waiting', child: waitingForYou),
      TourTarget(id: 'group-waiting-others', child: waitingForOthers),
      TourTarget(id: 'group-payments', child: all),
    ];
    return DashboardGrid(
      key: const ValueKey('shared-payments-grid'),
      cards: android
          ? null
          : [(cards[0], 8, 12), (cards[1], 4, 12), (cards[2], 12, 12)],
      stacked: cards,
    );
  }
}
