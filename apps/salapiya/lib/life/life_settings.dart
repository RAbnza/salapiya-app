import 'package:flutter/material.dart';

import 'groceries_source.dart' show groceriesShown;
import 'meals_source.dart' show mealsShown;
import '../shared/group_tools.dart' show groupTasksShown;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../prototype/scenarios.dart';
import 'device_reminders.dart';
import 'life_data.dart';
import 'life_forms.dart' show timezoneOptions;
import 'life_hub.dart';

/// What shows on Life's Calendar on this device, and its timezone. Nothing
/// here deletes a record or stops a reminder.
class LifeSettings extends StatefulWidget {
  const LifeSettings({super.key, required this.session});
  final PrototypeSession session;
  @override
  State<LifeSettings> createState() => _LifeSettingsState();
}

class _LifeSettingsState extends State<LifeSettings> {
  String? problem;

  Future<void> save(LifeHub hub, Map<String, dynamic> next) async {
    setState(() => problem = null);
    try {
      await hub.saveView(next);
    } catch (_) {
      if (mounted) {
        setState(() => problem = 'That didn’t save. Nothing changed.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session, hub = lifeHubOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, hub]),
      builder: (context, _) {
        final view = hub.view;
        final calendar = view['calendar'] as Map;
        final onCalendar = OverviewCard(
          key: const ValueKey('life-settings-calendar'),
          title: 'Show on Calendar',
          caption: 'Reminders have their own switches',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final module in reminderModules)
                SwitchRow(
                  label: lifeModuleName(module),
                  switchKey: ValueKey('life-setting-calendar-$module'),
                  value: calendar[module] != false,
                  onChanged: (v) => save(hub, {
                    ...view,
                    'calendar': {...calendar, module: v},
                  }),
                ),
              // Kept apart from `life:view`, which 0.7 can't take a new key
              // in; only while Groceries shows.
              if (groceriesShown(session))
                SwitchRow(
                  label: 'Groceries',
                  switchKey: const ValueKey('life-setting-calendar-Groceries'),
                  value: !session.calendarOff.contains('groceries'),
                  onChanged: (v) => session.setCalendarOff({
                    ...session.calendarOff.where((m) => m != 'groceries'),
                    if (!v) 'groceries',
                  }),
                ),
              // Meals' cook days and planned meals: the same, in
              // `calendarOff`, only while Meals shows.
              if (mealsShown(session))
                SwitchRow(
                  label: 'Meals',
                  switchKey: const ValueKey('life-setting-calendar-Meals'),
                  value: !session.calendarOff.contains('meals'),
                  onChanged: (v) => session.setCalendarOff({
                    ...session.calendarOff.where((m) => m != 'meals'),
                    if (!v) 'meals',
                  }),
                ),
              // My group tasks (0.8): the same, while I have any.
              if (groupTasksShown(session))
                SwitchRow(
                  label: 'Group tasks',
                  switchKey: const ValueKey(
                    'life-setting-calendar-Group tasks',
                  ),
                  value: !session.calendarOff.contains('groupTasks'),
                  onChanged: (v) => session.setCalendarOff({
                    ...session.calendarOff.where((m) => m != 'groupTasks'),
                    if (!v) 'groupTasks',
                  }),
                ),
            ],
          ),
        );
        final zone = OverviewCard(
          key: const ValueKey('life-settings-timezone'),
          title: 'Timezone',
          child: CompactForm(
            child: SearchPickerField(
              key: const ValueKey('life-field-display-timezone'),
              label: 'Show times in',
              value: view['timezone'] as String,
              helper: 'Events keep their own timezone. All-day items and due dates never move.',
              searchLabel: 'Search timezones',
              options: timezoneOptions(),
              onChanged: (v) => save(hub, {...view, 'timezone': v}),
            ),
          ),
        );
        return SectionPage(
          title: 'Life preferences',
          caption: 'These stay on this device.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (problem != null) ...[
                InlineNotice(problem!, tone: NoticeTone.error, live: true),
                SizedBox(height: Space.cardGapOf(context)),
              ],
              DashboardGrid(
                // Which tabs Life shows is in Settings › General › What to
                // show, with Money's.
                cards: isDesktop(context)
                    ? [(onCalendar, 6, 12), (zone, 6, 12)]
                    : null,
                stacked: [onCalendar, zone],
              ),
            ],
          ),
        );
      },
    );
  }
}
