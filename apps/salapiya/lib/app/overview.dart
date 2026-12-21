import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart' show QuickAction;
import '../prototype/scenarios.dart';
import '../shared/shared_hub.dart';
import 'history_page.dart' show HistoryFeed;
import 'overview_dashboard.dart';

/// The Overview destination: the dashboard, for real profiles and the demo
/// build alike.
class Overview extends StatelessWidget {
  const Overview({
    super.key,
    required this.session,
    required this.open,
    this.actions = const [],
    this.onNew,
    this.history,
    this.onHistory,
    this.groups,
    this.startTab,
  });
  final PrototypeSession session;
  final ValueChanged<PreviewSource> open;

  /// Quick actions under the header.
  final List<QuickAction> actions;

  /// Opens one of the shell's create actions by its label.
  final ValueChanged<String>? onNew;

  /// History, for Summary's Recent, and the way to it.
  final HistoryFeed? history;
  final VoidCallback? onHistory;

  /// The shell's groups, read only by the Overview.
  final SharedHub? groups;

  /// The tab it opens on, by label: where a tour started, when it ends.
  final String? startTab;

  @override
  Widget build(BuildContext context) => OverviewDashboard(
    session: session,
    open: open,
    actions: actions,
    onNew: onNew,
    history: history,
    onHistory: onHistory,
    groups: groups,
    startTab: startTab,
  );
}
