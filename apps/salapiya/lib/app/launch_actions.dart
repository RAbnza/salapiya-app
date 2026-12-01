import 'dart:async';
import 'dart:io' show Platform;

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../shared/join_codes.dart' show joinCodeFromLink;

/// What a launcher shortcut asks for (0.8, S9): Android's long-press
/// shortcuts and the Windows jump list's tasks. Each only opens a form or a
/// tab; nothing is saved without me.
enum LaunchAction {
  logExpense('log-expense'),
  groceries('groceries'),
  addTask('add-task');

  const LaunchAction(this.name);
  final String name;

  /// Android sends the bare name; Windows starts the app with
  /// `salapiya-action:‹name›`. Anything else isn't a shortcut.
  static LaunchAction? parse(String? raw) {
    if (raw == null) return null;
    const scheme = 'salapiya-action:';
    final name = raw.startsWith(scheme) ? raw.substring(scheme.length) : raw;
    return LaunchAction.values.where((a) => a.name == name).firstOrNull;
  }
}

/// The shortcut that opened or reached the app, waiting until a profile's
/// shell is there to run it. One waits at a time: a newer one replaces it.
class LaunchActions extends ChangeNotifier {
  LaunchActions._();
  static final instance = LaunchActions._();

  static const _channel = MethodChannel('salapiya/launch');
  bool _started = false;
  LaunchAction? _pending;
  StreamSubscription<Uri>? _links;

  /// Listens once, on Android and Windows. Tests don't listen.
  void start() {
    if (_started || kIsWeb) return;
    _started = true;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'action') arrive(call.arguments as String?);
      });
      unawaited(
        _channel
            .invokeMethod<String>('initial')
            .then(arrive)
            .catchError((Object _) {}),
      );
    }
    if (Platform.isAndroid || Platform.isWindows) {
      // The runner hands a second launch's argument to this window (the
      // app_links plugin), so a jump list task reaches the open app. Invite
      // links (16.6) come the same way on both: `salapiya://join/‹code›` and
      // the web link. Anything else (the OAuth callback) isn't ours.
      final links = AppLinks();
      _links = links.uriLinkStream.listen(
        (uri) => arrive('$uri'),
        onError: (Object _) {},
      );
      unawaited(
        links
            .getInitialLink()
            .then((uri) => arrive(uri?.toString()))
            .catchError((Object _) {}),
      );
    }
  }

  LaunchAction? _last;
  DateTime? _lastAt;

  String? _join, _lastJoin;
  DateTime? _lastJoinAt;

  @visibleForTesting
  void arrive(String? raw, {DateTime? now}) {
    final code = joinCodeFromLink(raw);
    if (code != null) {
      final at = now ?? DateTime.now();
      if (code == _lastJoin &&
          _lastJoinAt != null &&
          at.difference(_lastJoinAt!) < const Duration(seconds: 2)) {
        return;
      }
      _lastJoin = code;
      _lastJoinAt = at;
      _join = code;
      notifyListeners();
      return;
    }
    final action = LaunchAction.parse(raw);
    if (action == null) return;
    // Windows can give the first launch's task twice, as the initial link
    // and on the stream: the same one within two seconds runs once.
    final at = now ?? DateTime.now();
    if (action == _last &&
        _lastAt != null &&
        at.difference(_lastAt!) < const Duration(seconds: 2)) {
      return;
    }
    _last = action;
    _lastAt = at;
    _pending = action;
    notifyListeners();
  }

  /// The invite link's code that's waiting (16.6), once; null when there's
  /// none.
  String? takeJoin() {
    final code = _join;
    _join = null;
    return code;
  }

  /// The waiting shortcut, once; null when there's none.
  LaunchAction? take() {
    final action = _pending;
    _pending = null;
    return action;
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }
}
