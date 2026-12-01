import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../app/shell_navigation.dart' show tabLabel;
import '../features/finance/presentation/money_screen.dart';
import '../features/life/presentation/life_screen.dart'
    show lifeShownTabs, lifeTabs;
import '../life/life_hub.dart';
import '../local/local_finance_controller.dart' show LocalFinancialController;
import '../prototype/scenarios.dart';

/// Everything What to show can turn on outside Life: Money's optional tabs
/// and the two topics. A profile that never chose starts from all of them.
const showEverything = {...moneyOptionalTabs, 'debts', 'groups'};

/// What to show's section keys (0.8, 16.6, R19). Money, Debts and Life can
/// be turned off, and First steps' Just groups turns all three off; Groups,
/// History and Windows' Overview always show. They're keys that hide, so a
/// profile from before keeps every section, and 0.7 ignores them.
const hideMoney = 'hide:money',
    hideDebts = 'hide:debts',
    hideLife = 'hide:life';

/// The three keys of a groups-only setup.
const groupsOnlyKeys = {hideMoney, hideDebts, hideLife};

/// Whether Money holds a record, so it shows whatever was chosen. While the
/// first download is unfinished nothing can be counted.
bool moneyHoldsRecords(PrototypeSession session) {
  final finance = session.finance;
  return finance is LocalFinancialController &&
      session.complete &&
      finance.snapshot.current.isNotEmpty;
}

/// Whether Life holds a record.
bool lifeHoldsRecords(PrototypeSession session) =>
    lifeHubOf(session).tabsInUse.isNotEmpty;

/// The sections turned off that hold nothing: a section with records never
/// hides (R19).
Set<AppDestination> sectionsOff(PrototypeSession session) {
  final show = session.show;
  if (show == null || !show.any(groupsOnlyKeys.contains)) return const {};
  return {
    if (show.contains(hideMoney) && !moneyHoldsRecords(session))
      AppDestination.money,
    if (show.contains(hideDebts) && !debtsInUse(session)) AppDestination.debts,
    if (show.contains(hideLife) && !lifeHoldsRecords(session))
      AppDestination.life,
  };
}

/// Settings › General › What to show: a switch per tab. A tab shows when
/// it's on or has something in it, so one that holds records is on and
/// locked. Money's choices are saved with the profile; Life's stay where
/// Life preferences kept them.
class WhatToShowCard extends StatefulWidget {
  const WhatToShowCard({super.key, required this.session});
  final PrototypeSession session;
  @override
  State<WhatToShowCard> createState() => _WhatToShowCardState();
}

class _WhatToShowCardState extends State<WhatToShowCard> {
  String? problem;
  PrototypeSession get session => widget.session;

  void setMoney(String key, bool on) {
    final next = {...session.show ?? showEverything};
    on ? next.add(key) : next.remove(key);
    session.setShow(next);
  }

  Future<void> setLife(LifeHub hub, String tab, bool on) async {
    setState(() => problem = null);
    // Groceries' switch lives in `show`: 0.7 refuses any new key in
    // `life:view`, so a backup from this build still restores there.
    if (tab == 'Groceries') return setMoney('groceries', on);
    if (tab == 'Meals') return setMoney('meals', on);
    final view = hub.view;
    try {
      await hub.saveView({
        ...view,
        'tabs': {...view['tabs'] as Map, tab: on},
      });
    } catch (_) {
      if (mounted) {
        setState(() => problem = 'That didn’t save. Nothing changed.');
      }
    }
  }

  Widget heading(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs),
    child: Semantics(
      header: true,
      child: Text(
        label.toUpperCase(),
        semanticsLabel: label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final hub = lifeHubOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, hub]),
      builder: (context, _) {
        final money = moneyShownTabs(session);
        final moneyInUse = moneyTabsInUse(session);
        final life = lifeShownTabs(hub);
        final lifeInUse = hub.tabsInUse;
        final debtsUsed = debtsInUse(session);
        // Signed in with Google, the profile can be in a group.
        final groupsUsed = !session.local;
        // Sections (16.6, R19): Money, Debts and Life can be off while they
        // hold nothing; Groups and History always show.
        final show = session.show ?? showEverything;
        Widget section(String label, String key, bool used) => SwitchRow(
          label: label,
          note: used ? 'In use' : null,
          switchKey: ValueKey('show-section-$label'),
          value: used || !show.contains(key),
          onChanged: used ? null : (on) => setMoney(key, !on),
        );
        final sectionsOn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            section('Money', hideMoney, moneyHoldsRecords(session)),
            section('Debts', hideDebts, debtsUsed),
            section('Life', hideLife, lifeHoldsRecords(session)),
          ],
        );
        final sectionsAlways = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final label in ['Groups', 'History'])
              SwitchRow(
                label: label,
                note: 'Always on',
                switchKey: ValueKey('show-section-$label'),
                value: true,
                onChanged: null,
              ),
          ],
        );
        final moneyRows = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(context, 'Money'),
            for (final tab in moneyTabs)
              if (!moneyOptionalTabs.contains(tab))
                SwitchRow(
                  label: tabLabel(tab),
                  note: 'Always on',
                  switchKey: ValueKey('show-$tab'),
                  value: true,
                  onChanged: null,
                )
              else
                SwitchRow(
                  label: tabLabel(tab),
                  note: moneyInUse.contains(tab) ? 'In use' : null,
                  switchKey: ValueKey('show-$tab'),
                  value: money.contains(tab),
                  onChanged: moneyInUse.contains(tab)
                      ? null
                      : (on) => setMoney(tab, on),
                ),
            heading(context, 'Also keep track of'),
            SwitchRow(
              label: 'Debts and loans',
              note: debtsUsed ? 'In use' : null,
              switchKey: const ValueKey('show-debts'),
              value: debtsShown(session),
              onChanged: debtsUsed ? null : (on) => setMoney('debts', on),
            ),
            SwitchRow(
              label: 'Bills shared with others',
              note: groupsUsed ? 'In use' : null,
              switchKey: const ValueKey('show-groups'),
              value: groupsShown(session),
              onChanged: groupsUsed ? null : (on) => setMoney('groups', on),
            ),
          ],
        );
        final lifeRows = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(context, 'Life'),
            for (final tab in lifeTabs)
              SwitchRow(
                label: tab,
                note: lifeInUse.contains(tab)
                    ? 'In use'
                    : life.length == 1 && life.contains(tab)
                    ? 'One always stays'
                    : null,
                switchKey: ValueKey('life-setting-$tab'),
                value: life.contains(tab),
                // A tab with records stays, and so does the last one shown.
                onChanged:
                    lifeInUse.contains(tab) ||
                        (life.length == 1 && life.contains(tab))
                    ? null
                    : (on) => setLife(hub, tab, on),
              ),
          ],
        );
        return OverviewCard(
          key: const ValueKey('settings-what-to-show'),
          title: 'What to show',
          caption:
              'A tab shows when it’s on or has something in it. Turning one '
              'off keeps everything.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (problem != null) ...[
                InlineNotice(problem!, tone: NoticeTone.error, live: true),
                const SizedBox(height: Space.sm),
              ],
              LayoutBuilder(
                builder: (context, box) {
                  Widget pair(Widget a, Widget b) =>
                      narrowAt(context, box.maxWidth, Space.xxxl * 11)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [a, b],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: a),
                            const SizedBox(width: Space.xl),
                            Expanded(child: b),
                          ],
                        );
                  // Sections first (16.6, R19), then Money beside Life.
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      heading(context, 'Sections'),
                      pair(sectionsOn, sectionsAlways),
                      pair(moneyRows, lifeRows),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
