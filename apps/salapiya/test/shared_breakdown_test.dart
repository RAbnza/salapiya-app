import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/shared/group_plan_data.dart';
import 'package:salapiya/shared/shared_data.dart';
import 'package:salapiya/shared/shared_demo.dart';
import 'package:salapiya/shared/shared_domain.dart';
import 'package:salapiya/shared/shared_people_data.dart';

/// Simpler groups (0.8): every breakdown a group shows ends exactly on the
/// rules' own figure. None of them works a figure out itself; each only adds
/// up what `edges()`, `due()` and `positions()` already give, and this holds
/// it to that on the demo's groups, on dates across month and year edges.
void main() {
  for (final date in const [
    '2026-03-01',
    '2026-10-31',
    '2026-11-25',
    '2026-12-31',
    '2027-01-03',
  ]) {
    group('on $date', () {
      final groups = [
        for (final g in demoSharedGroups(date))
          if (g.complete) g,
      ];

      test(
        'a pair\'s three lines add up to due(a, b), and so do its steps',
        () {
          for (final g in groups) {
            final me = g.participant(demoActor);
            for (final x in g.people.keys) {
              for (final y in g.people.keys.where((p) => p != x)) {
                final pair = pairBreakdown(g, x, y, me, date)!;
                final sum = pairSum(pair);
                expect(
                  sum.aOwes - sum.bOwes + sum.payments,
                  g.due(x, y),
                  reason: '${g.name}: $x and $y',
                );
                expect(sum.net, g.due(x, y));
                expect(
                  sum.aBills + sum.bBills + sum.paymentCount,
                  pair.rows.length,
                );
                if (pair.rows.isNotEmpty) {
                  expect(pair.rows.last.net, g.due(x, y));
                }
              }
            }
          }
        },
      );

      test('my summary: what I owe less what I\'m owed is my position, and so '
          'is the sum of my pairs', () {
        for (final g in groups) {
          final me = g.participant(demoActor);
          if (me == null) continue;
          final pairs = pairsWithMe(g, me);
          final t = pairTotals(pairs);
          final position = g.positions()[me]!;
          expect(t.owed - t.owe, position, reason: g.name);
          expect(sumMinor(pairs.map((p) => p.$2)), position);
          expect(sharedStanding(g, me).amount, position.abs());
        }
      });

      test('anyone\'s pairs add up to their position, and paid - part + sent '
          '- received does too', () {
        for (final g in groups) {
          for (final p in g.people.keys) {
            final position = g.positions()[p]!;
            final signed = sumMinor([
              for (final e in pairsOf(g, p))
                e.recipient == p ? e.amount : -e.amount,
            ]);
            expect(signed, position, reason: '${g.name}: $p');
            final b = personBreakdown(g, p)!;
            expect(b.paid - b.part + b.sent - b.received, position);
          }
        }
      });

      test('the whole group\'s standings add up to ₱0.00', () {
        for (final g in groups) {
          final rows = groupRows(g, g.participant(demoActor));
          expect(rows.map((r) => r.person).toSet(), g.people.keys.toSet());
          expect(sumMinor(rows.map((r) => r.b.position)), BigInt.zero);
          for (final r in rows) {
            expect(r.b.position, g.positions()[r.person]);
          }
        }
      });

      test('what an expense left, less what was paid since, is what\'s still '
          'left on it, due(…, bill:)', () {
        for (final g in groups) {
          for (final id in g.bills.keys) {
            final rows = billLeft(g, id);
            for (final r in rows) {
              expect(
                r.left0 - r.paid,
                r.left,
                reason: '${g.name}: ${g.revision(id)['name']}',
              );
              expect(r.left, g.due(r.debtor, r.creditor, bill: id));
            }
            // Its own edges are what the rules' per-bill matching gives.
            final own = matchSharedPositions(g.billPositions(id), bill: id);
            expect(
              sumMinor(rows.map((r) => r.left0)),
              sumMinor(own.map((e) => e.amount)),
            );
          }
        }
      });

      test('the master list\'s totals are the group\'s spending and each '
          'person\'s part', () {
        for (final g in groups) {
          final me = g.participant(demoActor);
          final rows = [
            for (final r in sharedBillRows(g, me))
              if (!r.waiting) r,
          ];
          expect(sumMinor(rows.map((r) => r.total)), g.spending);
          for (final p in peopleTotals(g, me)) {
            expect(
              sumMinor([
                for (final r in rows) r.parts[p.person] ?? BigInt.zero,
              ]),
              p.part,
              reason: '${g.name}: ${p.name}',
            );
          }
          // Each row's parts add up to its total: refunds come off both.
          for (final r in rows) {
            expect(sumMinor(r.parts.values), r.total, reason: r.name);
          }
        }
      });

      test('the review\'s "This leaves" is what the saved expense leaves', () {
        for (final g in groups) {
          for (final id in g.bills.keys) {
            if ((g.bills[id]['refunds'] as List).isNotEmpty) continue;
            final r = g.revision(id);
            final paid = object(r['paid']), shares = object(r['shares']);
            final leaves = matchSharedPositions({
              for (final p in {...paid.keys, ...shares.keys})
                p: sharedMinor(paid[p] ?? '0') - sharedMinor(shares[p] ?? '0'),
            }, source: 'review');
            final saved = billLeft(g, id);
            expect(
              {for (final e in leaves) '${e.sender}>${e.recipient}': e.amount},
              {for (final x in saved) '${x.debtor}>${x.creditor}': x.left0},
              reason: '${g.name}: ${r['name']}',
            );
          }
        }
      });
    });
  }

  test('a plan\'s table totals are its own figures', () {
    final date = '2026-11-25';
    final g = demoSharedGroups(date).firstWhere((x) => x.id == demoHouseholdId);
    final tools = demoGroupTools(g.id, date);
    return tools.load().then((_) {
      final doc = tools.doc(demoPlanId)!;
      final plan = GroupPlan(doc, tools.items(doc.id));
      final f = planFigures(g, plan, tools.things);
      // What the table lists as spent: the plan's tagged expenses.
      final spent = sumMinor([
        for (final id in f.spentBills)
          sharedMinor(g.revision(id)['total']) -
              sumMinor(
                (g.bills[id]['refunds'] as List).map(
                  (x) => sharedMinor(x['total']),
                ),
              ),
      ]);
      expect(spent, f.spent);
      expect(f.spent, BigInt.from(550000));
    });
  });
}
