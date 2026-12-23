import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/group_tools.dart';
import 'package:salapiya/features/finance/presentation/shared_screen.dart';

import 'group_tools_test.dart' show FakeHub, FakeWriter, house;

// 1.0: no word breaks in the middle on a narrow row, in a table's status
// column or in a group task's add row. The app's own font, since the test
// font's square letters are far wider.

/// Words drawn over two lines.
List<String> broken(WidgetTester tester) {
  final found = <String>[];
  for (final p in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText, skipOffstage: false),
  )) {
    if (!p.hasSize || p.debugNeedsLayout) continue;
    final text = p.text.toPlainText();
    double? top(int i) => p
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .firstOrNull
        ?.top;
    final letter = RegExp(r'[A-Za-z0-9]');
    for (var i = 1; i < text.length; i++) {
      if (!letter.hasMatch(text[i - 1]) || !letter.hasMatch(text[i])) continue;
      final a = top(i - 1), b = top(i);
      if (a != null && b != null && b - a > 4) {
        found.add('${text.substring(0, i)}/${text.substring(i)}');
      }
    }
  }
  return found;
}

void main() {
  setUpAll(() async {
    await (FontLoader('Geist')
          ..addFont(rootBundle.load('assets/fonts/geist/regular.ttf')))
        .load();
  });

  Widget app(
    Widget child, {
    TargetPlatform on = TargetPlatform.android,
    double width = 400,
    double scale = 1,
  }) => MaterialApp(
    theme: SalapiyaTheme.build(Brightness.light, platform: on),
    home: MediaQuery.withClampedTextScaling(
      minScaleFactor: scale,
      maxScaleFactor: scale,
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );

  testWidgets('a row’s details stay whole while they fit, and break between '
      'words when one doesn’t', (tester) async {
    final details = detailLine([
      'Kitchen and the gate',
      '28 Dec 2026',
      'waiting for you',
    ]);
    for (final row in [
      ListRow(title: 'Stove', subtitle: details),
      ListRow(title: 'Stove', status: 'Overdue 3 days', subtitle: details),
      CheckRow(
        title: 'Stove',
        subtitle: details,
        checked: false,
        onChanged: (_) {},
      ),
    ]) {
      for (final width in [120.0, 140.0, 170.0, 200.0, 120.0]) {
        await tester.pumpWidget(app(row, width: width));
        expect(broken(tester), isEmpty, reason: '${row.runtimeType} $width');
      }
      RenderParagraph line() => tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .firstWhere((p) => p.text.toPlainText().contains('Dec'));
      expect(line().text.toPlainText(), contains('28 Dec 2026'));
      // Wide again: each one whole again.
      await tester.pumpWidget(app(row, width: 280));
      expect(line().text.toPlainText(), contains('28\u00A0Dec\u00A02026'));
      expect(broken(tester), isEmpty);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a table gives its status column room for a whole word', (
    tester,
  ) async {
    AppTableRow row(String id, StatusPill pill) => AppTableRow(
      id: id,
      spoken: id,
      narrow: Text(id),
      money: const ['₱12,000.00'],
      cells: [
        Text(id),
        Align(alignment: AlignmentDirectional.centerStart, child: pill),
        const Text('1 of 3 payments'),
      ],
    );
    // From the narrowest it's still a table at.
    var tables = 0;
    for (var width = 560.0; width < 800; width += 4) {
      await tester.pumpWidget(
        app(
          on: TargetPlatform.windows,
          width: width,
          AppTable(
            columns: const [
              (label: 'Debt', flex: 4, width: null),
              (label: 'Status', flex: 2, width: null),
              (label: 'Progress', flex: 4, width: null),
            ],
            moneyColumns: const ['What you owe'],
            rows: [
              row('Loan', const StatusPill.upcoming()),
              row('Phone', const StatusPill.scheduleNotSet()),
            ],
          ),
        ),
      );
      if (find.text('Status').evaluate().isEmpty) continue;
      tables++;
      expect(broken(tester), isEmpty, reason: '$width');
      // The header stays over its column.
      expect(
        tester.getTopLeft(find.text('Status')).dx,
        closeTo(tester.getTopLeft(find.byType(StatusPill).first).dx, 1),
      );
    }
    expect(tables, greaterThan(20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a group’s Tasks on Windows: the add row and the header break '
      'no word at any width', (tester) async {
    final session = PrototypeSession();
    addTearDown(session.dispose);
    final tools = MemoryGroupTools('g1', actor: 'me');
    final hub = FakeHub(session, FakeWriter(), house(), tools);
    addTearDown(hub.dispose);
    await tools.load();
    await tools.saveTask({'title': 'Buy bulbs'});
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final (width, scale) in [
      (1160.0, 1.0),
      (740.0, 1.0),
      (560.0, 1.0),
      (560.0, 2.0),
    ]) {
      tester.view.physicalSize = Size(width, 3000);
      await tester.pumpWidget(
        app(
          on: TargetPlatform.windows,
          width: width,
          scale: scale,
          SingleChildScrollView(
            child: SharedScreen(session: session, hub: hub, initial: 'Tasks'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('task-priority')), findsOneWidget);
      expect(broken(tester), isEmpty, reason: '$width at $scale');
    }
    expect(tester.takeException(), isNull);
  });
}
