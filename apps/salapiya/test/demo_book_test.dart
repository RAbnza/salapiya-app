import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_demo.dart';
import 'package:salapiya/finance/credit_data.dart';
import 'package:salapiya/local/finance_domain.dart';

import 'local_test_support.dart';

/// The demo build's book (16.7): every command the sample is built from
/// saves through a real local store, and the store ends where the sample
/// does, pay-later accounts included.
void main() {
  test('the sample replays into a real store and matches it', () async {
    final today = civilToday();
    final commands = demoCommands(today);
    expect(commands, isNotEmpty);
    final f = await LocalFixture.open(owner: commands.first.owner);
    addTearDown(f.close);
    final at = DateTime.now().toUtc().toIso8601String();
    for (final c in commands) {
      await f.store.commit(c, recordedAt: at);
    }
    final stored = (await f.store.snapshot()).labelled;
    final sample = demoOverviewSnapshot(today).labelled;
    expect(stored.version, sample.version);
    for (final a in sample.accounts) {
      expect(stored.balance(a.id), sample.balance(a.id), reason: a.name);
    }
    final later = [
      for (final a in creditAccounts(stored, today))
        if (a.later) a.name,
    ];
    expect(later, ['SPayLater', 'Lazada PayLater']);
    expect(creditReport(stored, today).later, hasLength(2));
  });
}
