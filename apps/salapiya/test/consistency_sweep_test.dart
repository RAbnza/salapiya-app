import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/design_system/kit/form_help.dart';
import 'package:salapiya/app/overview_dashboard.dart' show OverviewTab;
import 'package:salapiya/features/finance/presentation/money_screen.dart'
    show moneyTabs;
import 'package:salapiya/features/finance/presentation/shared_screen.dart'
    show sharedTabs;
import 'package:salapiya/features/life/presentation/life_screen.dart'
    show lifeTabs;
import 'package:salapiya/finance/debt_data.dart' show DebtsTab;
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/profile/profile_data.dart'
    show profileTabs, settingsTabs;
import 'package:salapiya/prototype/scenarios.dart';

import 'shell_parity_test.dart' show key, shellOf;

// Chat 16's five-second question: does every screen follow the same rules?
// The source checks hold real-use code to §3 and §4 (tokens, no legacy
// colors, no older kit). The sweep opens the shell and every section's
// first tab on both platforms, at every width, both text sizes and all four
// themes, and checks nothing overflows and every button a screen reader
// reaches can be pressed. Each section's own sweep covers its other tabs.

/// The real-use code: the production paths of DESIGN_SYSTEM's scope, and
/// the section frames that still live under `lib/features`.
const realUsePaths = [
  'lib/app',
  'lib/finance',
  'lib/shared',
  'lib/life',
  'lib/local',
  'lib/connected',
  'lib/design_system',
  'lib/profile',
  'lib/onboarding',
  'lib/features/finance/presentation/money_screen.dart',
  'lib/features/finance/presentation/debts_screen.dart',
  'lib/features/finance/presentation/shared_screen.dart',
  'lib/features/finance/presentation/financial_review.dart',
  'lib/features/life/presentation/life_screen.dart',
];

/// Files in those paths that only the demo build and the gallery use.
const demoOrGallery = {
  'lib/app/demo_routes.dart',
  'lib/app/previews.dart',
  'lib/design_system/components.dart',
  'lib/design_system/craft.dart',
  'lib/design_system/editorial.dart',
  'lib/design_system/workspace.dart',
  'lib/design_system/kit/component_gallery.dart',
};

/// OS or provider-branding values, defined in one place (§4).
const branding = {
  'lib/design_system/theme.dart',
  'lib/design_system/kit/provider_sign_in.dart',
};

List<File> realUseFiles() => [
  for (final path in realUsePaths)
    if (FileSystemEntity.isDirectorySync(path))
      ...Directory(path)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
    else
      File(path),
].where((f) => !demoOrGallery.contains(_path(f))).toList();

String _path(File f) => f.path.replaceAll('\\', '/');

/// A literal duration or curve handed to an animation (0.9 motion check):
/// `duration:`, `curve:` and their kin, or an `AnimationStyle`, given a
/// `Duration(…)`, `Curves.…` or `Cubic(…)` instead of a `Motion` token.
/// `Duration.zero` means no animation and is allowed; so is a parameter's
/// default in a framework override's signature (`Curve curve = Curves.ease`).
bool literalMotion(String line) {
  const names =
      'duration|reverseDuration|transitionDuration|reverseTransitionDuration|'
      'animationDuration|curve|reverseCurve|sizeCurve|switchInCurve|'
      'switchOutCurve|firstCurve|secondCurve';
  final given = RegExp(
    '\\b($names)\\s*:\\s*(const\\s+)?(Duration\\(|Curves\\.|Cubic\\()',
  );
  final style = RegExp(r'AnimationStyle\([^)]*Duration\(');
  return given.hasMatch(line) || style.hasMatch(line);
}

/// Every match of [pattern] in real-use code, as "file:line: text".
List<String> hits(RegExp pattern, {bool Function(String match)? allowed}) => [
  for (final f in realUseFiles())
    for (final (i, line) in f.readAsLinesSync().indexed)
      for (final m in pattern.allMatches(line))
        if (!(allowed?.call(m[0]!) ?? false))
          '${_path(f)}:${i + 1}: ${line.trim()}',
];

/// A single-quoted string literal and its words.
final _literal = RegExp(r"'((?:[^'\\]|\\.)*)'");

/// Hints that aren't placeholders, so they don't start with "Example:": a
/// search box with no label says what it searches, and the grocery edit
/// table's blank last row says what it's for.
const labellessHints = [
  'Search',
  'Go to a place, or search what you did',
  'New item',
];

/// A dropdown's, a picker's or a date cell's empty value, which sits where a
/// placeholder would.
const emptyValues = {'Other', 'No date', 'Your recipes'};

/// A ⋯ item, icon button or link in [source] that deletes, removes, discards
/// or lets go of something and isn't red (§5 Buttons): a plain
/// `MenuItemButton` (`DeleteMenuItem` is the red one), or an `AppIconButton`
/// or `CardLink` without its destructive option. Each is "path: words".
List<String> plainDeletes(String path, String source) {
  final call = RegExp(r'\b(MenuItemButton|AppIconButton|CardLink)\(');
  final deletes = RegExp(r'^(Delete|Remove|Discard|Let go)\b');
  final red = RegExp(
    r'AppIconButtonVariant\.destructive|destructive:\s*(?!false)',
  );
  final found = <String>[];
  for (final m in call.allMatches(source)) {
    // The call's arguments, up to its closing parenthesis; parentheses
    // inside a string don't count.
    var depth = 1, i = m.end;
    var quoted = false;
    while (i < source.length && depth > 0) {
      final ch = source[i];
      if (ch == "'" && source[i - 1] != r'\') quoted = !quoted;
      if (!quoted && ch == '(') depth++;
      if (!quoted && ch == ')') depth--;
      i++;
    }
    final args = source.substring(m.end, i - 1);
    final words = [for (final s in _literal.allMatches(args)) s[1]!];
    final label = words.where(deletes.hasMatch).firstOrNull;
    if (label == null) continue;
    if (m[1] == 'MenuItemButton' || !red.hasMatch(args)) {
      found.add('$path: $label');
    }
  }
  return found;
}

/// Rows of a screen that a screen reader reaches as a button but can't
/// press: `Semantics(excludeSemantics: true)` over a `Pressable` drops the
/// tap unless the `Semantics` has its own `onTap` (§1 principle 9).
Set<String> unpressable(WidgetTester tester) {
  final found = <String>{};
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    if (flags.isButton &&
        !flags.isHidden &&
        flags.isEnabled.toBoolOrNull() != false &&
        !data.hasAction(SemanticsAction.tap)) {
      found.add(data.label.isEmpty ? '(no label)' : data.label);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found;
}

void main() {
  testWidgets('the tap check catches a button it can’t press', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Semantics(
              button: true,
              label: 'Dropped',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () {},
                child: const SizedBox.square(dimension: 48),
              ),
            ),
            Semantics(
              button: true,
              label: 'Kept',
              container: true,
              excludeSemantics: true,
              onTap: () {},
              child: const SizedBox.square(dimension: 48),
            ),
          ],
        ),
      ),
    );
    expect(unpressable(tester), {'Dropped'});
    semantics.dispose();
  });

  group('source', () {
    test('every form field has a helper line (§6, since 30 November)', () {
      expect(fieldsWithoutHelp(), isEmpty);
    });

    test(
      'real-use code takes sizes, spacing, radii and colors from tokens',
      () {
        // The §4 grep. A match is allowed when its only number is 0.
        final literal = RegExp(
          r'EdgeInsets\.[a-zA-Z]+\([^)]*[0-9]|SizedBox\((height|width): [0-9]|BorderRadius\.circular\([0-9]|fontSize: [0-9]|Color\(0x',
        );
        final numbers = RegExp(r'(?<![\w.])\d+(\.\d+)?');
        final found = hits(
          literal,
          allowed: (m) =>
              !m.startsWith('Color(') &&
              numbers.allMatches(m).every((n) => double.parse(n[0]!) == 0),
        ).where((h) => !branding.any(h.startsWith));
        expect(found, isEmpty);
      },
    );

    test('real-use code uses no legacy colors (§3)', () {
      final legacy = RegExp(
        r'Palette\.|(?<!Colors)\.(warm|plum|blue|focalStart|focalEnd|latticeEdge)\b',
      );
      expect(
        hits(legacy)
            .where((h) => !h.startsWith('lib/design_system/theme.dart')),
        isEmpty,
      );
    });

    test('real-use code imports none of the older kit (§5)', () {
      final older = RegExp(
        r"import '[^']*(components|workspace|editorial|form_presentation)\.dart'",
      );
      expect(hits(older), isEmpty);
    });

    test('placeholders give an example (§5 Form field with help)', () {
      // The kit passes its callers' hints through; the screens write them.
      final hint = RegExp(r'\b(hintText|hint):');
      final found = [
        for (final f in realUseFiles())
          if (!_path(f).startsWith('lib/design_system/'))
            for (final (i, line) in f.readAsLinesSync().indexed)
              for (final h in hint.allMatches(line))
                for (final s in _literal.allMatches(line.substring(h.end)))
                  if (!s[1]!.startsWith('Example: ') &&
                      !labellessHints.any(s[1]!.startsWith) &&
                      !emptyValues.contains(s[1]))
                    '${_path(f)}:${i + 1}: ${s[1]}',
      ];
      expect(found, isEmpty);
    });

    test('the motion check catches a literal duration or curve', () {
      final lines = [
        'duration: const Duration(milliseconds: 250),',
        'curve: Curves.easeOutCubic,',
        'transitionDuration: Duration(milliseconds: 160),',
        "animationStyle: const AnimationStyle(duration: Duration(seconds: 1)),",
        'reverseCurve: Cubic(.2, 0, 0, 1),',
        // Allowed: tokens, no animation, and a framework override's default.
        'duration: Motion.of(context, Motion.short),',
        'curve: Motion.spring,',
        'duration: Duration.zero,',
        'Curve curve = Curves.ease,',
        'await Future<void>.delayed(const Duration(milliseconds: 200));',
      ];
      expect([
        for (final l in lines)
          if (literalMotion(l)) l,
      ], lines.take(5).toList());
    });

    test('real-use code takes durations and curves from Motion (0.9)', () {
      // As the color check does for colors: a widget's animation reads
      // `Motion`, so the same kind of change always moves the same way.
      final found = [
        for (final f in realUseFiles())
          if (_path(f) != 'lib/design_system/motion.dart')
            for (final (i, line) in f.readAsLinesSync().indexed)
              if (literalMotion(line)) '${_path(f)}:${i + 1}: ${line.trim()}',
      ];
      expect(found, isEmpty);
    });

    test('the delete check catches a delete that isn’t red', () {
      const source = '''
        MenuItemButton(child: Text('Delete list'), onPressed: go),
        DeleteMenuItem(label: 'Delete plan', onPressed: go),
        AppIconButton(icon: Icons.close, tooltip: 'Remove step', onPressed: go),
        AppIconButton(
          tooltip: 'Remove this',
          variant: AppIconButtonVariant.destructive,
          onPressed: go,
        ),
        CardLink('Let go (keeps the original)', onPressed: go),
        CardLink('Remove', destructive: true, onPressed: go),
        AppIconButton(tooltip: 'Clear search', onPressed: go),
      ''';
      expect(plainDeletes('x', source), [
        'x: Delete list',
        'x: Remove step',
        'x: Let go (keeps the original)',
      ]);
    });

    test('deletes, removes and discards are red (§5 Buttons)', () {
      expect([
        for (final f in realUseFiles())
          ...plainDeletes(_path(f), f.readAsStringSync()),
      ], isEmpty);
    });

    test('tab labels capitalize each main word (§2)', () {
      const minor = {'&', 'and', 'of', 'to', 'in', 'on', 'a', 'the'};
      final labels = [
        for (final t in OverviewTab.values) t.label,
        ...moneyTabs,
        for (final t in DebtsTab.values) t.label,
        ...sharedTabs,
        ...lifeTabs,
        ...profileTabs,
        ...settingsTabs,
      ];
      expect([
        for (final l in labels)
          if (l
              .split(' ')
              .any((w) => !minor.contains(w) && w[0] != w[0].toUpperCase()))
            l,
      ], isEmpty);
    });
  });

  for (final (platform, width) in const [
    (TargetPlatform.android, 320.0),
    (TargetPlatform.android, 360.0),
    (TargetPlatform.android, 412.0),
    (TargetPlatform.windows, 720.0),
    (TargetPlatform.windows, 1200.0),
    (TargetPlatform.windows, 1440.0),
  ]) {
    testWidgets('the shell and every first tab at $width', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final settings = GallerySettings();
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        SalapiyaApp(settings: settings, session: session),
      );
      await tester.pumpAndSettle();
      final unpressed = <String, Set<String>>{};

      Future<void> look(String where) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: where);
        for (final label in unpressable(tester)) {
          unpressed.putIfAbsent(label, () => {}).add(where);
        }
      }

      for (final text in [1.0, 2.0]) {
        for (final theme in [ThemeMode.light, ThemeMode.dark]) {
          for (final contrast in [false, true]) {
            settings.change(() {
              settings.textScale = text;
              settings.themeMode = theme;
            });
            tester.platformDispatcher.accessibilityFeaturesTestValue =
                FakeAccessibilityFeatures(highContrast: contrast);
            final state =
                '$width ${text}x ${theme.name}${contrast ? ' high contrast' : ''}';
            for (final destination in AppDestination.values) {
              shellOf(tester).select(destination);
              await look('${destination.name} $state');
            }
            // Profile and Settings, the two pages that aren't destinations.
            // Where their doors sit follows the width class, which large
            // text drops: the profile card's menu or the header button's
            // sheet, and the sidebar footer (or the rail's cell) for Settings.
            Future<void> tapNow(Finder finder) async {
              await tester.tap(finder.first);
              await tester.pumpAndSettle();
            }

            await tapNow(key('shell-profile'));
            await tapNow(key('profile-menu-Profile'));
            await look('profile $state');
            shellOf(tester).select(AppDestination.overview);
            await tester.pumpAndSettle();
            final footer = [
              key('shell-settings'),
              find.byTooltip('Settings'),
            ].where((f) => f.evaluate().isNotEmpty);
            if (footer.isNotEmpty) {
              await tapNow(footer.first);
            } else {
              await tapNow(key('shell-profile'));
              await tapNow(key('profile-menu-Settings'));
            }
            await look('settings $state');
            shellOf(tester).select(AppDestination.overview);
            await tester.pumpAndSettle();
          }
        }
      }
      semantics.dispose();
      expect({
        for (final e in unpressed.entries)
          e.key: '${e.value.length} views, e.g. ${e.value.first}',
      }, isEmpty);
    }, variant: TargetPlatformVariant.only(platform));
  }
}

/// Screens whose fields filter or search and save nothing, and Settings'
/// switches: not forms, so no helper line (DESIGN_SYSTEM §6).
const notForms = {
  'lib/finance/forecast_page.dart',
  'lib/finance/report_tab.dart',
  'lib/finance/money_dashboard.dart',
  'lib/finance/import_review.dart',
  'lib/life/life_settings.dart',
  'lib/life/reminders_tab.dart',
  'lib/life/meals_tab.dart',
  'lib/life/groceries_tab.dart',
  'lib/profile/help_tab.dart',
  'lib/profile/profile_demo.dart',
  'lib/profile/profile_tab.dart',
  'lib/profile/what_to_show.dart',
  'lib/shared/shared_header.dart',
  'lib/shared/group_notes_tab.dart',
  'lib/app/history_page.dart',
  'lib/finance/form_mechanics.dart',
};

/// Every form field in real-use code with no helper line (§6, since 30
/// November 2026), as "file:line: label". A field passes its own helper, or
/// goes through a form helper that falls back to `formHelp` with a key and
/// label it knows. A call that forwards its key and label from its caller is
/// checked at the caller.
List<String> fieldsWithoutHelp() {
  const fallback = {
    'textInput',
    'amountInput',
    'pickInput',
    'dateInput',
    'accountInput',
    'categoryInput',
    'reasonInput',
    'FinanceInput',
    'TextSpec',
    'AmountSpec',
    'PickSpec',
    'DateSpec',
    'MonthSpec',
    'TermSpec',
    'TermsSpec',
    'SwitchSpec',
  };
  const raw = {
    'HelpTextField',
    'AmountField',
    'OptionPicker',
    'DateField',
    'MonthYearField',
  };
  final call = RegExp(
    r'(?<![\w.])(' + [...fallback, ...raw].join('|') + r')(<[^>(]*>)?\(',
  );
  final literal = RegExp(r"^\s*'((?:[^'\\]|\\.)*)'");
  final explicit = RegExp(r'\b(helper|help|helperText|note)\s*:');
  final found = <String>[];
  for (final f in realUseFiles()) {
    final path = _path(f);
    if (path.startsWith('lib/design_system/') || notForms.contains(path)) {
      continue;
    }
    final source = f.readAsStringSync();
    for (final m in call.allMatches(source)) {
      final before = source.substring(m.start < 40 ? 0 : m.start - 40, m.start);
      // A helper's own definition, not a field.
      if (RegExp(r'(Widget|class|extends|ToolField|=>)\s*$').hasMatch(before) &&
          !before.trimRight().endsWith('=>')) {
        continue;
      }
      var depth = 1, i = m.end;
      while (i < source.length && depth > 0) {
        final c = source[i];
        if (c == "'") {
          i++;
          while (i < source.length && source[i] != "'") {
            if (source[i] == '\\') i++;
            i++;
          }
        } else if (c == '(' || c == '[' || c == '{') {
          depth++;
        } else if (c == ')' || c == ']' || c == '}') {
          depth--;
        }
        i++;
      }
      final body = source.substring(m.end, i - 1);
      final trimmed = body.trimLeft();
      if (trimmed.startsWith('super.') ||
          trimmed.startsWith('this.') ||
          trimmed.startsWith('{')) {
        continue;
      }
      if (explicit.hasMatch(body)) continue;
      // A switch arm matching a field type, a read-only fact, and the Month
      // and Year halves of `MonthYearField` (its line sits under both).
      if (trimmed.isEmpty ||
          body.contains('final ') ||
          body.contains('readOnly: true') ||
          body.contains('chosenLine: false')) {
        continue;
      }
      final name = m[1]!;
      final line = source.substring(0, m.start).split('\n').length;
      String? at(int n) {
        // The n-th top-level positional argument, if it's a plain literal.
        final args = <String>[];
        var d = 0, start = 0;
        for (var j = 0; j < body.length; j++) {
          final c = body[j];
          if (c == "'") {
            j++;
            while (j < body.length && body[j] != "'") {
              if (body[j] == '\\') j++;
              j++;
            }
          } else if ('([{'.contains(c)) {
            d++;
          } else if (')]}'.contains(c)) {
            d--;
          } else if (c == ',' && d == 0) {
            args.add(body.substring(start, j));
            start = j + 1;
          }
        }
        args.add(body.substring(start));
        if (n >= args.length) return null;
        final lm = literal.firstMatch(args[n]);
        if (lm == null || args[n].trim().length != lm[0]!.trim().length) {
          return args[n].trim().isEmpty ? null : '\u0000';
        }
        return lm[1]!.contains(r'$') ? '\u0001' : lm[1];
      }

      if (raw.contains(name)) {
        final label = RegExp(r"label:\s*'((?:[^'\\]|\\.)*)'").firstMatch(body);
        found.add('$path:$line: $name ${label?[1] ?? '(no label)'}');
        continue;
      }
      String? key, label;
      switch (name) {
        case 'reasonInput':
          key = 'reason';
          label = at(0) ?? 'Why you’re changing this';
        case 'accountInput':
          key = RegExp(r"key:\s*'([^']*)'").firstMatch(body)?[1] ?? 'account';
          label = at(0);
        default:
          key = at(0);
          label = at(1);
      }
      // Forwarded from a caller, which is checked where it's written.
      if (key == '\u0000' || label == '\u0000') continue;
      if (key == null ||
          label == null ||
          key == '\u0001' ||
          label == '\u0001' ||
          formHelp(key, label) == null) {
        found.add('$path:$line: $name $key · $label');
      }
    }
  }
  return found;
}
