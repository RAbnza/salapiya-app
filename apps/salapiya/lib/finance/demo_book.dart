import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../app/overview_demo.dart';
import '../local/finance_domain.dart';
import '../local/local_finance_controller.dart';
import '../local/local_store.dart';
import '../prototype/scenarios.dart';

/// The demo build's money book (16.7, my ask): the sample profile's records
/// in a throwaway local database, so the demo opens the real Money forms and
/// saves through the real rules. It's made fresh each time the demo opens,
/// in the app's temporary folder under a fixed demo key, and it's never
/// signed in, synced or backed up. Until it's ready, and if it can't open,
/// the demo shows the sample as before.
class DemoBook {
  DemoBook._();

  static LocalFinancialController? _controller;
  static Future<void>? _opening;

  /// The book, once it's open.
  static LocalFinancialController? get controller => _controller;

  /// Opens the book once, then tells [session] whenever it changes.
  static void ensure(PrototypeSession session) {
    if (_opening != null) return;
    _opening = _open(session).catchError((Object _) {});
  }

  static Future<void> _open(PrototypeSession session) async {
    final today = civilToday();
    final commands = demoCommands(today);
    final temp = await getTemporaryDirectory();
    final folder = Directory('${temp.path}/salapiya-demo-book');
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    final db = openLocalDatabase('${folder.path}/demo.sqlite', 'salapiya-demo');
    await db.initialize();
    final store = LocalStore(
      db,
      commands.isEmpty ? 'demo-overview' : commands.first.owner,
    );
    await store.migrate();
    await store.initializeProfile('Demo', {});
    // Replayed as recorded, so a dated review in the sample isn't refused
    // for its date.
    final at = DateTime.now().toUtc().toIso8601String();
    for (final c in commands) {
      await store.commit(c, recordedAt: at);
    }
    final c = LocalFinancialController(store, await store.snapshot());
    await c.reload();
    _controller = c;
    demoLiveSnapshot = () => c.snapshot.labelled;
    c.addListener(session.demoChanged);
    session.demoChanged();
  }
}
