import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/design_system/kit/kit.dart' show AppSwitch;
import 'package:salapiya/features/finance/presentation/money_screen.dart'
    show moneyShownTabs, moneyTabs;
import 'package:salapiya/features/life/presentation/life_screen.dart'
    show lifeShownTabs, lifeTabs;
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/life/life_hub.dart' show lifeHubOf;
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';
import 'package:salapiya/onboarding/onboarding_actions.dart';
import 'package:salapiya/onboarding/onboarding_data.dart';
import 'package:salapiya/onboarding/setup_page.dart';
import 'package:salapiya/onboarding/start_page.dart';
import 'package:salapiya/onboarding/welcome_page.dart';
import 'package:salapiya/profile/what_to_show.dart'
    show groupsOnlyKeys, sectionsOff;
import 'package:salapiya/prototype/scenarios.dart' show AppDestination;

import 'local_money_journey.dart' show localSettle, localTap, localWait;
import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

/// The real app, on a real encrypted store, from a device with no profile.
Future<void> onDevice(
  WidgetTester tester,
  Future<void> Function(LocalRuntime runtime, MemoryProfileVault vault) body, {
  void Function(MemoryProfileVault vault, Directory dir)? prepare,
  void Function(MemoryProfileVault vault)? after,
  ThemeMode theme = ThemeMode.system,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final dir = (await tester.runAsync(
    () => Directory.systemTemp.createTemp('salapiya-setup-'),
  ))!;
  final vault = MemoryProfileVault();
  prepare?.call(vault, dir);
  final settings = GallerySettings()..themeMode = theme;
  final runtime = LocalRuntime(LocalProfiles(dir, vault), settings);
  try {
    await tester.runAsync(() async {
      await runtime.reopen();
      // Its queue is a Future, which deadlocks if it's made on the fake clock.
      runtime.connected.closed;
    });
    after?.call(vault);
    await tester.pumpWidget(
      SalapiyaApp(production: true, settings: settings, localRuntime: runtime),
    );
    await localSettle(tester);
    final greeting = find.byKey(const ValueKey('greeting-start'));
    if (greeting.evaluate().isNotEmpty) await localTap(tester, greeting);
    await body(runtime, vault);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await localSettle(tester);
    await closeWithWidgetClock(tester, runtime.close);
    runtime.dispose();
    settings.dispose();
    await tester.runAsync(() => dir.delete(recursive: true));
  }
}

Future<void> openSetup(WidgetTester tester) async {
  await localTap(tester, find.byKey(const ValueKey('welcome-local')));
  expect(find.byType(ProfileSetupPage), findsOneWidget);
}

Future<void> enterName(WidgetTester tester, String name) async {
  await tester.enterText(find.byType(TextField), name);
  await tester.pump();
}

/// From the name to the questions (0.9, 9.5).
Future<void> toQuestions(WidgetTester tester) async {
  await localTap(tester, find.byKey(const ValueKey('setup-continue')));
  expect(find.byType(StartQuestions), findsOneWidget);
}

/// From the name past the questions to Your setup, where Create profile is.
Future<void> toSetup(WidgetTester tester) async {
  await toQuestions(tester);
  await localTap(tester, find.byKey(const ValueKey('start-continue')));
  expect(find.byType(StartSetup), findsOneWidget);
}

/// Continue twice, then Create profile with the switches as they stand.
Future<void> createProfile(WidgetTester tester) async {
  await toSetup(tester);
  await localTap(tester, find.byKey(const ValueKey('setup-create')));
}

/// A switch on Your setup.
AppSwitch switchOf(WidgetTester tester, String key) =>
    tester.widget<AppSwitch>(find.byKey(ValueKey('start-$key')));

/// Answers a question on step 2.
Future<void> say(WidgetTester tester, StartAsk ask, bool yes) => localTap(
  tester,
  find.byKey(ValueKey('start-${ask.name}-${yes ? 'yes' : 'no'}')),
);

/// The profile is open and the page has gone, which is after its Life tabs
/// are saved.
Future<void> opened(WidgetTester tester, LocalRuntime runtime) => localWait(
  tester,
  () =>
      runtime.session != null &&
      find.byType(ProfileSetupPage).evaluate().isEmpty,
);

void main() {
  testWidgets('a profile is created and the page goes', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      // The name step has no Create profile: it's on the question.
      expect(find.byKey(const ValueKey('setup-create')), findsNothing);
      await createProfile(tester);
      await opened(tester, runtime);
      expect(find.byType(ProfileSetupPage), findsNothing);
      final session = runtime.session!;
      expect(session.profile.name, 'Amihan');
      // The ticks it starts with: everyday spending, tasks and calendar.
      expect(session.show, {'Planning'});
      expect(session.started, 'open');
      expect(moneyShownTabs(session), ['Accounts', 'Activity', 'Planning']);
      expect(lifeShownTabs(lifeHubOf(session)), ['Calendar', 'Tasks']);
    });
  });

  testWidgets('the answers set the switches, and what\'s on is saved', (
    tester,
  ) async {
    await onDevice(tester, (runtime, vault) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await toQuestions(tester);
      expect(find.text('Step 2 of 3'), findsOneWidget);
      for (final ask in StartAsk.values) {
        expect(find.text(ask.question), findsOneWidget, reason: ask.name);
      }
      await say(tester, StartAsk.debts, true);
      await say(tester, StartAsk.cards, true);
      await say(tester, StartAsk.tasks, false);
      await localTap(tester, find.byKey(const ValueKey('start-continue')));
      // Your setup says where its switches came from.
      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(
        find.text(
          'Turned on from your answers in step 2. Change anything before '
          'you start.',
        ),
        findsOneWidget,
      );
      expect(switchOf(tester, 'money').value, isTrue);
      expect(switchOf(tester, 'debts').value, isTrue);
      expect(switchOf(tester, 'cards').value, isTrue);
      expect(switchOf(tester, 'groups').value, isFalse);
      expect(switchOf(tester, 'tasks').value, isFalse);
      await localTap(tester, find.byKey(const ValueKey('setup-create')));
      await opened(tester, runtime);
      final session = runtime.session!;
      expect(session.show, {'Planning', 'Cards', 'debts'});
      expect(moneyShownTabs(session), [
        'Accounts',
        'Activity',
        'Cards',
        'Planning',
      ]);
      // Without Tasks and calendar, Life is the Calendar alone.
      expect(lifeShownTabs(lifeHubOf(session)), ['Calendar']);
      // What the session shows was read back from the store, and it went in
      // with the profile's first preferences.
      final first = (jsonDecode(vault.value!) as Map)['preferences'] as Map;
      expect(first['show'], 'Planning,Cards,debts');
      expect(first['started'], 'open');
    });
  });

  testWidgets('an answer changes only its own switch; Back keeps both', (
    tester,
  ) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await toQuestions(tester);
      await say(tester, StartAsk.meals, true);
      await localTap(tester, find.byKey(const ValueKey('start-continue')));
      expect(switchOf(tester, 'meals').value, isTrue);
      await localTap(tester, find.byKey(const ValueKey('start-groceries')));
      expect(switchOf(tester, 'groceries').value, isTrue);
      await localTap(tester, find.byKey(const ValueKey('setup-back')));
      expect(find.byType(StartQuestions), findsOneWidget);
      await say(tester, StartAsk.meals, false);
      await localTap(tester, find.byKey(const ValueKey('start-continue')));
      expect(switchOf(tester, 'meals').value, isFalse);
      // Changed here, kept: no question about it was changed since.
      expect(switchOf(tester, 'groceries').value, isTrue);
    });
  });

  testWidgets('Money off turns Money and Debts off; its tabs, Debts and '
      'Credit need Money', (tester) async {
    await onDevice(tester, (runtime, vault) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await toSetup(tester);
      await localTap(tester, find.byKey(const ValueKey('start-groups')));
      await localTap(tester, find.byKey(const ValueKey('start-tasks')));
      await localTap(tester, find.byKey(const ValueKey('start-money')));
      expect(switchOf(tester, 'money').value, isFalse);
      // Without Money, its tabs, Debts and Credit can't be turned on.
      const underMoney = [
        'planning',
        'reports',
        'import',
        'files',
        'debts',
        'cards',
      ];
      for (final key in underMoney) {
        expect(switchOf(tester, key).onChanged, isNull, reason: key);
        expect(switchOf(tester, key).value, isFalse, reason: key);
      }
      expect(find.text('Needs Money'), findsNWidgets(underMoney.length));
      await localTap(tester, find.byKey(const ValueKey('setup-create')));
      await opened(tester, runtime);
      final session = runtime.session!;
      expect(session.show, {'groups', ...groupsOnlyKeys});
      expect(sectionsOff(session), {
        AppDestination.money,
        AppDestination.debts,
        AppDestination.life,
      });
      final first = (jsonDecode(vault.value!) as Map)['preferences'] as Map;
      expect((first['show'] as String).split(',').toSet(), {
        'groups',
        ...groupsOnlyKeys,
      });
    });
  });

  testWidgets('Start from Everything turns on everything What to show has, '
      'and Nothing turns it all off', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await toSetup(tester);
      Future<void> pick(String label) => localTap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('start-from')),
          matching: find.text(label),
        ),
      );
      await pick('Everything');
      for (final key in [
        'money',
        'planning',
        'reports',
        'import',
        'files',
        'debts',
        'cards',
        'groups',
        'tasks',
        'groceries',
        'meals',
        'learning',
        'books',
        'career',
      ]) {
        expect(switchOf(tester, key).value, isTrue, reason: key);
      }
      await pick('Nothing');
      expect(switchOf(tester, 'money').value, isFalse);
      expect(switchOf(tester, 'career').value, isFalse);
      await pick('Everything');
      await localTap(tester, find.byKey(const ValueKey('setup-create')));
      await opened(tester, runtime);
      final session = runtime.session!;
      expect(moneyShownTabs(session), moneyTabs);
      expect(lifeShownTabs(lifeHubOf(session)), lifeTabs);
    });
  });

  testWidgets('Life without Money: Life and its tabs on', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await toQuestions(tester);
      await say(tester, StartAsk.groceries, true);
      await say(tester, StartAsk.meals, true);
      await localTap(tester, find.byKey(const ValueKey('start-continue')));
      await localTap(tester, find.byKey(const ValueKey('start-money')));
      await localTap(tester, find.byKey(const ValueKey('setup-create')));
      await opened(tester, runtime);
      final session = runtime.session!;
      expect(session.show, {'hide:money', 'hide:debts', 'groceries', 'meals'});
      expect(sectionsOff(session), {
        AppDestination.money,
        AppDestination.debts,
      });
      expect(lifeShownTabs(lifeHubOf(session)), [
        'Calendar',
        'Tasks',
        'Groceries',
        'Meals',
      ]);
    });
  });

  testWidgets(
    'Back from a step keeps the name, the theme, the answers and switches',
    (tester) async {
      await onDevice(tester, (runtime, _) async {
        await openSetup(tester);
        await enterName(tester, 'Amihan');
        await localTap(tester, find.text('Dark'));
        await toSetup(tester);
        await localTap(tester, find.byKey(const ValueKey('start-cards')));
        await localTap(tester, find.byKey(const ValueKey('setup-back')));
        await localTap(tester, find.byKey(const ValueKey('setup-back')));
        expect(find.byType(StartQuestions), findsNothing);
        expect(find.text('Amihan'), findsOneWidget);
        expect(runtime.settings.themeMode, ThemeMode.dark);
        await toSetup(tester);
        expect(switchOf(tester, 'cards').value, isTrue);
        // The device's Back is the same step back, and asks nothing.
        await tester.binding.handlePopRoute();
        await localSettle(tester);
        expect(find.byType(StartSetup), findsNothing);
        expect(find.byType(StartQuestions), findsOneWidget);
        await tester.binding.handlePopRoute();
        await localSettle(tester);
        expect(find.byType(StartQuestions), findsNothing);
        expect(find.text('Discard your changes?'), findsNothing);
        expect(find.byType(ProfileSetupPage), findsOneWidget);
      });
    },
  );

  testWidgets('the theme chosen is the profile\'s', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await localTap(tester, find.text('Dark'));
      await createProfile(tester);
      await opened(tester, runtime);
      expect(runtime.settings.themeMode, ThemeMode.dark);
    });
  });

  testWidgets('picking a theme shows it straight away', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      Brightness shown() =>
          Theme.of(tester.element(find.byType(ProfileSetupPage))).brightness;
      expect(shown(), Brightness.light);
      await localTap(tester, find.text('Dark'));
      expect(runtime.settings.themeMode, ThemeMode.dark);
      expect(shown(), Brightness.dark);
      await localTap(tester, find.text('Light'));
      expect(shown(), Brightness.light);
    });
  });

  testWidgets('leaving puts the theme back, because nothing keeps it', (
    tester,
  ) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await localTap(tester, find.text('Dark'));
      await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
      expect(find.text('Discard your changes?'), findsOneWidget);
      await localTap(tester, find.text('Keep editing'));
      expect(runtime.settings.themeMode, ThemeMode.dark);
      await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
      await localTap(tester, find.text('Discard changes'));
      expect(find.byType(WelcomePage), findsOneWidget);
      expect(runtime.settings.themeMode, ThemeMode.system);
    });
  });

  testWidgets('Back puts the theme back too', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await localTap(tester, find.text('Light'));
      await tester.binding.handlePopRoute();
      await localSettle(tester);
      await localTap(tester, find.text('Discard changes'));
      expect(runtime.settings.themeMode, ThemeMode.system);
    });
  });

  testWidgets('the switch starts on the theme that\'s showing', (tester) async {
    await onDevice(
      tester,
      (runtime, _) async {
        await openSetup(tester);
        // Nothing has changed, so leaving doesn't ask.
        await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
        expect(find.text('Discard your changes?'), findsNothing);
        expect(runtime.settings.themeMode, ThemeMode.dark);
      },
      after: (_) {},
      theme: ThemeMode.dark,
    );
  });

  testWidgets('a missing name errors on its field, not above it', (
    tester,
  ) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      // Continue stops here: the questions never open without a name.
      await localTap(tester, find.byKey(const ValueKey('setup-continue')));
      expect(find.byType(StartQuestions), findsNothing);
      final field = find.byKey(const ValueKey('setup-name'));
      expect(
        find.descendant(
          of: field,
          matching: find.textContaining('Enter a display name'),
        ),
        findsOneWidget,
      );
      expect(runtime.session, isNull);
      await enterName(tester, 'A');
      expect(find.textContaining('Enter a display name'), findsNothing);
    });
  });

  testWidgets('a refusal that isn\'t about the name stays off its field', (
    tester,
  ) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await tester.runAsync(
        () =>
            File('${runtime.profiles.directory.path}/${newLocalId()}.sqlite')
                .writeAsString('kept'),
      );
      await enterName(tester, 'Amihan');
      await createProfile(tester);
      final message = find.textContaining('earlier profile’s files');
      expect(message, findsOneWidget);
      // It says so where Create profile was pressed, on Your setup.
      expect(find.byType(StartSetup), findsOneWidget);
      expect(find.byKey(const ValueKey('setup-name')), findsNothing);
    });
  });

  testWidgets('a failed Create carries on, with no second profile', (
    tester,
  ) async {
    await onDevice(tester, (runtime, vault) async {
      vault.failAt = 2;
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await createProfile(tester);
      await localWait(
        tester,
        () => find.text('Try again').evaluate().isNotEmpty,
      );
      expect(runtime.session, isNull);
      // Back on the name, which is saved; nothing is asked twice.
      expect(find.byType(StartSetup), findsNothing);
      expect(find.byType(StartQuestions), findsNothing);
      final id = (jsonDecode(vault.value!) as Map)['id'];
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('setup-name')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.readOnly, isTrue);

      await localTap(tester, find.byKey(const ValueKey('setup-create')));
      await localWait(tester, () => runtime.session != null);
      final saved = jsonDecode(vault.value!) as Map;
      expect(saved['id'], id);
      expect(saved['phase'], 'ready');
      expect(runtime.session!.profile.name, 'Amihan');
      // What the first try chose went in with the name.
      expect(runtime.session!.show, {'Planning'});
      expect(runtime.session!.started, 'open');
      final files = (await tester.runAsync(
        () => runtime.profiles.directory
            .list()
            .where((f) => f.path.endsWith('.sqlite'))
            .length,
      ))!;
      expect(files, 1);
    });
  });

  testWidgets('leaving part-way and coming back carries on too', (
    tester,
  ) async {
    await onDevice(tester, (runtime, vault) async {
      vault.failAt = 2;
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await createProfile(tester);
      await localWait(
        tester,
        () => find.text('Try again').evaluate().isNotEmpty,
      );
      expect(find.byKey(const ValueKey('setup-theme')), findsNothing);
      // Nothing is discarded by leaving now, so it doesn't ask.
      await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
      expect(find.text('Discard your changes?'), findsNothing);
      await localSettle(tester);
      expect(find.byType(ProfileSetupPage), findsNothing);
      // The first run is still saved, so Start opens it again.
      await tester.pumpWidget(
        SalapiyaApp(
          production: true,
          settings: runtime.settings,
          localRuntime: runtime,
        ),
      );
      await localSettle(tester);
      await localTap(tester, find.byKey(const ValueKey('welcome-local')));
      await localWait(
        tester,
        () => find.text('Try again').evaluate().isNotEmpty,
      );
      await localTap(tester, find.byKey(const ValueKey('setup-create')));
      await localWait(tester, () => runtime.session != null);
      expect(runtime.session!.profile.name, 'Amihan');
    });
  });

  // 1.0: "Want a quick look around?" right after Create profile only.
  testWidgets('a new profile is asked once whether it wants a tour', (
    tester,
  ) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await createProfile(tester);
      await opened(tester, runtime);
      await localWait(
        tester,
        () => find.text('Want a quick look around?').evaluate().isNotEmpty,
      );
      await localTap(tester, find.text('Not now'));
      expect(find.text('Want a quick look around?'), findsNothing);
      // The section on screen offers its own tour next (milestone 3), and
      // that mark is saved with `ask`.
      await localWait(
        tester,
        () => find.textContaining('New to').evaluate().isNotEmpty,
      );
      expect(runtime.session!.toursSeen, hasLength(2));
      expect(runtime.session!.toursSeen, contains('ask'));
      // Saved through the preferences (reading the store back here would
      // hang the test).
      expect(runtime.preferenceError, isNull);
    });
  });

  testWidgets('a profile opened again, not created, isn\'t asked', (
    tester,
  ) async {
    await onDevice(
      tester,
      (runtime, vault) async {
        expect(runtime.session!.profile.name, 'Amihan');
        await localSettle(tester);
        expect(find.text('Want a quick look around?'), findsNothing);
        expect(runtime.session!.offerTour, isFalse);
      },
      prepare: (vault, dir) {
        vault.value = jsonEncode({
          'version': 1,
          'phase': 'initializing',
          'id': newLocalId(),
          'key': base64Url.encode(List.filled(32, 7)),
          'name': 'Amihan',
          'preferences': <String, String>{},
        });
      },
    );
  });

  testWidgets('a restart part-way through a first run resumes it', (
    tester,
  ) async {
    await onDevice(
      tester,
      (runtime, vault) async {
        expect(runtime.session!.profile.name, 'Amihan');
        expect(find.byType(WelcomePage), findsNothing);
      },
      prepare: (vault, dir) {
        vault.value = jsonEncode({
          'version': 1,
          'phase': 'initializing',
          'id': newLocalId(),
          'key': base64Url.encode(List.filled(32, 7)),
          'name': 'Amihan',
          'preferences': <String, String>{},
        });
      },
    );
  });

  testWidgets('a removal cut short finishes, then Welcome says so', (
    tester,
  ) async {
    await onDevice(
      tester,
      (runtime, vault) async {
        expect((jsonDecode(vault.value!) as Map)['phase'], 'empty');
        expect(find.byType(WelcomePage), findsOneWidget);
        // Welcome reads the device after its first frame.
        await localWait(
          tester,
          () => find
              .textContaining('last profile on this device')
              .evaluate()
              .isNotEmpty,
        );
        expect(find.textContaining('Amihan'), findsNothing);
      },
      prepare: (vault, dir) {
        final id = newLocalId();
        File('${dir.path}/$id.sqlite').writeAsStringSync('left over');
        vault.value = jsonEncode({
          'version': 1,
          'phase': 'removing',
          'id': id,
          'key': base64Url.encode(List.filled(32, 7)),
          'name': 'Amihan',
        });
      },
    );
  });

  testWidgets('kept files turn Start off on a real device', (tester) async {
    await onDevice(
      tester,
      (runtime, vault) async {
        await localWait(
          tester,
          () => find.textContaining('Amihan’s files').evaluate().isNotEmpty,
        );
        await localTap(tester, find.byKey(const ValueKey('welcome-local')));
        expect(find.byType(ProfileSetupPage), findsNothing);
        final refused = await tester.runAsync(() async {
          try {
            await runtime.create('New', ThemeMode.system);
            return false;
          } on LocalRuleException {
            return true;
          }
        });
        expect(refused, isTrue);
      },
      prepare: (vault, dir) {
        final id = newLocalId();
        File('${dir.path}/$id.sqlite').writeAsStringSync('kept');
        vault.value = jsonEncode({
          'version': 1,
          'phase': 'empty',
          'preserved': {'id': id, 'name': 'Amihan'},
        });
      },
    );
  });

  testWidgets('leaving with a name typed asks first, and can stay', (
    tester,
  ) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await enterName(tester, 'Amihan');
      await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
      expect(find.text('Discard your changes?'), findsOneWidget);
      await localTap(tester, find.text('Keep editing'));
      expect(find.byType(ProfileSetupPage), findsOneWidget);
      await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
      await localTap(tester, find.text('Discard changes'));
      expect(find.byType(ProfileSetupPage), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
    });
  });

  testWidgets('leaving with nothing typed doesn\'t ask', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await openSetup(tester);
      await localTap(tester, find.byKey(const ValueKey('setup-cancel')));
      expect(find.text('Discard your changes?'), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
    });
  });

  testWidgets('Don\'t connect is safe with nothing signed in', (tester) async {
    await onDevice(tester, (runtime, _) async {
      await tester.runAsync(LocalOnboardingActions(runtime).dontConnect);
      expect(runtime.connected.error, isNull);
      expect(runtime.session, isNull);
    });
  });

  testWidgets('a restore that stopped part-way picks up from Start', (
    tester,
  ) async {
    await onDevice(
      tester,
      (runtime, vault) async {
        expect(runtime.session, isNull);
        await localWait(
          tester,
          () => find.textContaining('part-way set up').evaluate().isNotEmpty,
        );
      },
      prepare: (vault, dir) {
        // A real start would finish this; here the page reads it before then.
        vault.value = jsonEncode({'version': 1, 'phase': 'empty'});
      },
      after: (vault) {
        vault.value = jsonEncode({
          'version': 1,
          'phase': 'restoring',
          'name': 'Amihan',
        });
      },
    );
  });

  test('every name refusal the form moves is still a rule', () {
    final rules = [
      'lib/local/local_profiles.dart',
      'lib/local/local_store.dart',
    ].map((f) => File(f).readAsStringSync()).join();
    for (final words in [...setupNameErrors, setupNameNeeded]) {
      expect(rules, contains(words));
    }
  });

  test('the device start the form reads is the real one', () async {
    final dir = await Directory.systemTemp.createTemp('salapiya-setup-');
    final vault = MemoryProfileVault()..failAt = 2;
    final profiles = LocalProfiles(dir, vault);
    await expectLater(profiles.create('Amihan', {}), throwsA(anything));
    final start = await readDeviceStart(profiles);
    expect(start.unfinished, isTrue);
    expect(start.pendingName, 'Amihan');
    await profiles.close();
    await dir.delete(recursive: true);
  });
}
