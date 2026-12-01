import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/update_controller.dart';
import 'package:salapiya/app/update_views.dart';
import 'package:salapiya/app/updates.dart';
import 'package:salapiya/design_system/theme.dart';

// What the updater shows: About's status and Check for updates, What's new,
// the Updates card, the Overview's notice and the before-install words. No
// network: a fake GitHub and a map for `life_device`.

class _Store implements UpdateStore {
  final notes = <String, String>{};
  @override
  Future<String?> readUpdateNote(String key) async => notes[key];
  @override
  Future<void> writeUpdateNote(String key, String value) async =>
      notes[key] = value;
}

final _offer = UpdateOffer(
  ReleaseManifest.parse(
    utf8.encode(
      jsonEncode({
        'schema': 1,
        'app': 'dev.salapiya.salapiya',
        'tag': 'salapiya-v0.9.0',
        'version': '0.9.0',
        'build': 30,
        'notes': 'Profile pictures.\nFaster logging.',
        'assets': [
          {
            'name': 'Salapiya-0.9.0-windows-x64-setup.exe',
            'platform': 'windows',
            'abi': 'x64',
            'size': 17000000,
            'sha256': 'a' * 64,
          },
        ],
      }),
    ),
  ),
  UpdateAsset(
    name: 'Salapiya-0.9.0-windows-x64-setup.exe',
    platform: UpdatePlatform.windows,
    abi: 'x64',
    size: 17000000,
    sha256: 'a' * 64,
    url: Uri.parse('https://github.com/x/setup.exe'),
  ),
);

UpdateController _controller(
  _Store store, {
  UpdateFetch? fetch,
  UpdateOffer? offer,
}) => UpdateController(
  checker: UpdateChecker(
    store: store,
    platform: UpdatePlatform.windows,
    fetch: fetch ?? (_, _) async => const UpdateResponse(500, []),
    currentBuild: 20,
  ),
)..offer = offer;

Widget _host(
  Widget child,
  UpdateController updates, {
  Brightness brightness = Brightness.light,
  bool highContrast = false,
}) => MaterialApp(
  theme: SalapiyaTheme.build(
    brightness,
    highContrast: highContrast,
    platform: TargetPlatform.windows,
  ),
  home: Scaffold(
    body: UpdateScope(
      updates: updates,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: child,
      ),
    ),
  ),
);

void main() {
  testWidgets('About: a newer version with Install and What’s new, in every '
      'theme', (tester) async {
    for (final (brightness, contrast) in [
      (Brightness.light, false),
      (Brightness.dark, false),
      (Brightness.light, true),
      (Brightness.dark, true),
    ]) {
      final updates = _controller(_Store(), offer: _offer);
      await tester.pumpWidget(
        _host(
          UpdateAboutStatus(updates: updates),
          updates,
          brightness: brightness,
          highContrast: contrast,
        ),
      );
      expect(find.text('Salapiya 0.9.0 is available'), findsOneWidget);
      expect(find.textContaining('17 MB'), findsOneWidget);
      expect(find.byKey(const ValueKey('update-install')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-check')), findsNothing);
      expect(tester.takeException(), isNull);
      updates.dispose();
    }
  });

  testWidgets('What’s new shows the notes as plain text', (tester) async {
    final updates = _controller(_Store(), offer: _offer);
    await tester.pumpWidget(
      _host(UpdateAboutStatus(updates: updates), updates),
    );
    await tester.tap(find.byKey(const ValueKey('update-whats-new')));
    await tester.pumpAndSettle();
    expect(find.text('What’s new in 0.9.0'), findsOneWidget);
    expect(
      tester
          .widget<SelectableText>(find.byKey(const ValueKey('whats-new-notes')))
          .data,
      'Profile pictures.\nFaster logging.',
    );
    updates.dispose();
  });

  testWidgets('About: up to date, then Check for updates asks GitHub', (
    tester,
  ) async {
    var asked = 0;
    final updates = _controller(
      _Store(),
      fetch: (url, _) async {
        asked++;
        return UpdateResponse(
          200,
          utf8.encode(
            jsonEncode({'tag_name': 'salapiya-v0.7.0', 'assets': []}),
          ),
        );
      },
    )..lastChecked = DateTime.utc(2026, 11, 20, 1, 14);
    await tester.pumpWidget(
      _host(UpdateAboutStatus(updates: updates), updates),
    );
    expect(find.text('You have the latest version'), findsOneWidget);
    expect(find.text('Checked 20 Nov 2026, 9:14 AM'), findsOneWidget);
    // As wide as the card.
    expect(
      tester.getSize(find.byKey(const ValueKey('update-check'))).width,
      tester.getSize(find.byKey(const ValueKey('update-about'))).width,
    );
    await tester.tap(find.byKey(const ValueKey('update-check')));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('You have the latest version'), findsOneWidget);
    expect(find.textContaining('Couldn’t reach'), findsNothing);
    updates.dispose();
  });

  testWidgets('About: offline says so, and nothing else changes', (
    tester,
  ) async {
    final updates = _controller(
      _Store(),
      fetch: (_, _) async => throw const SocketException('offline'),
    );
    await tester.pumpWidget(
      _host(UpdateAboutStatus(updates: updates), updates),
    );
    expect(find.text('Not checked yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-check')));
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t reach GitHub. Check your connection and try again.'),
      findsOneWidget,
    );
    expect(find.text('Not checked yet'), findsOneWidget);
    updates.dispose();
  });

  testWidgets('Notifications: the switch turns automatic checks off', (
    tester,
  ) async {
    final store = _Store();
    final updates = _controller(store);
    await tester.pumpWidget(_host(UpdatesCard(updates: updates), updates));
    expect(find.textContaining('Once a day when online'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('updates-automatic')));
    await tester.pumpAndSettle();
    expect(updates.automatic, isFalse);
    expect(await updatesAutomatic(store), isFalse);
    expect(find.textContaining('Off: nothing is sent'), findsOneWidget);
    updates.dispose();
  });

  testWidgets('Overview: Not now hides the notice for this version', (
    tester,
  ) async {
    final store = _Store();
    final updates = _controller(store, offer: _offer);
    await tester.pumpWidget(_host(UpdateNotice(updates: updates), updates));
    expect(find.byKey(const ValueKey('update-notice')), findsOneWidget);
    expect(updates.noticeShown, isTrue);
    await tester.tap(find.byKey(const ValueKey('update-not-now')));
    await tester.pumpAndSettle();
    expect(updates.noticeShown, isFalse);
    expect(jsonDecode(store.notes[updateLaterKey]!), {'build': 30});
    // The bell and About still have it.
    expect(updates.offer, isNotNull);
    updates.dispose();
  });

  testWidgets('Before installing: the backup line and waiting changes', (
    tester,
  ) async {
    final updates = _controller(_Store());
    await tester.pumpWidget(
      _host(
        const BeforeInstallBody(
          backup: (at: '2026-11-23T01:00:00Z', changed: true),
          waiting: 2,
        ),
        updates,
      ),
    );
    expect(
      find.text(
        'Save a backup first? Your last one was on 23 Nov 2026, and your records changed since.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        '2 changes are waiting to sync. They’re saved on this device and upload after the update.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Salapiya closes, installs and opens again on this profile.'),
      findsOneWidget,
    );
    await tester.pumpWidget(
      _host(const BeforeInstallBody(backup: null, waiting: 0), updates),
    );
    expect(
      find.text('Save a backup first? There’s no backup from this device yet.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('before-install-waiting')), findsNothing);
    updates.dispose();
  });
}
