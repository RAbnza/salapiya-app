/// While a guided tour runs nothing is saved but the tour's own seen marks
/// (1.0, the tour kit). The tour host turns this on and off; the places that
/// write ask it first, so a gap in one tour can't save a record, a draft or
/// a preference.
///
/// Never import Flutter here, not even `foundation.dart`: the local store reads
/// the gate, and it also runs in plain Dart processes (the crash tests'
/// workers), which can't load Flutter.
abstract final class TourGate {
  static bool _running = false;
  static final List<void Function()> _listeners = [];

  /// True from the moment a tour starts until it has ended.
  static bool get running => _running;

  /// Called each time a tour starts or ends.
  static void addListener(void Function() listener) => _listeners.add(listener);
  static void removeListener(void Function() listener) =>
      _listeners.remove(listener);

  /// The tour host's switch. Not for screens.
  static void set(bool value) {
    if (_running == value) return;
    _running = value;
    for (final listener in [..._listeners]) {
      listener();
    }
  }

  /// Throws [TourRefusal] while a tour runs. [what] says what was refused,
  /// for the error and the logs.
  static void check(String what) {
    if (_running) throw TourRefusal(what);
  }
}

/// A write refused because a guided tour is running.
class TourRefusal implements Exception {
  const TourRefusal(this.what);
  final String what;
  @override
  String toString() => 'Nothing is saved while a tour runs ($what).';
}

/// Where a profile keeps which tours it has seen. The session holds them;
/// the kit only reads and marks.
abstract interface class TourMarks {
  bool tourSeen(String tour);
  void markTourSeen(String tour);
}

/// Seen marks kept only in memory: the demo build, the gallery and tests.
class MemoryTourMarks implements TourMarks {
  final Set<String> seen = {};
  @override
  bool tourSeen(String tour) => seen.contains(tour);
  @override
  void markTourSeen(String tour) => seen.add(tour);
}
