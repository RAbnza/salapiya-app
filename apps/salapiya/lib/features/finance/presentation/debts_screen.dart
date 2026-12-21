import 'package:flutter/material.dart';

import '../../../app/tour_sample.dart';
import '../../../design_system/kit/kit.dart' show QuickAction;
import '../../../prototype/scenarios.dart';
import '../../../local/local_finance_controller.dart';
import '../../../finance/debt_demo.dart';
import '../../../finance/debt_screen.dart';

class DebtsScreen extends StatelessWidget {
  const DebtsScreen({
    super.key,
    required this.session,
    this.initial,
    this.actions = const [],
  });
  final PrototypeSession session;

  /// The tab to open on, by its label.
  final String? initial;
  final List<QuickAction> actions;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, TourSample.listenable]),
    builder: (context, _) {
      // A section tour's sample (1.0), in place of the profile's debts.
      if (TourSample.on) {
        return DebtsDashboard(
          key: const ValueKey('debts-sample'),
          listenable: Listenable.merge([session, TourSample.listenable]),
          source: (context) => sampleDebtsSource(session),
          initial: initial,
          actions: actions,
        );
      }
      final c = session.finance;
      if (c is LocalFinancialController) {
        return NativeDebtsScreen(
          controller: c,
          session: session,
          initial: initial,
          actions: actions,
        );
      }
      return DebtsDashboard(
        listenable: session,
        source: (context) => demoDebtsSource(context, session),
        initial: initial,
        actions: actions,
      );
    },
  );
}
