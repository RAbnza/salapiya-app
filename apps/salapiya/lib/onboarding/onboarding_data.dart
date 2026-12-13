import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../local/local_profiles.dart';
import '../profile/profile_data.dart' show pickerFellBack, pickerFellBackNote;

/// Create profile's questions (0.9, 9.5; they replaced 16.6's presets).
/// Each one sets its own switches on Your setup, the step after; an
/// unanswered question leaves them where they start. Money's questions come
/// first, then Life's.
enum StartAsk {
  debts(
    'Do you have debts or loans you’re paying off?',
    'Due dates, what’s left and the payments you log',
  ),
  cards(
    'Do you use credit cards or pay later?',
    'Statements and monthly installments',
  ),
  reports(
    'Do you want reports on your spending?',
    'Where your money went, by category and month',
  ),
  files(
    'Do you import bank files or keep receipts?',
    'Statement imports and the files you keep',
  ),
  tasks(
    'Do you want to keep tasks and dates here?',
    'A calendar, tasks and reminders',
  ),
  groceries(
    'Do you shop from a list?',
    'Grocery lists and the prices you paid',
  ),
  meals(
    'Do you plan meals or track what you eat?',
    'Recipes, meal prep and a daily target',
  ),
  learning(
    'Are you learning something or reading books?',
    'Courses and skills, and the books you read',
  ),
  career(
    'Are you job hunting or growing your career?',
    'Applications, interviews and follow-ups',
  );

  const StartAsk(this.question, this.line);
  final String question, line;

  /// Whether the switches it sets are on, as [StartChoices] holds them.
  bool of(StartChoices c) => switch (this) {
    debts => c.debtsTicked,
    cards => c.cardsTicked,
    reports => c.reportsTicked,
    files => c.importTicked && c.filesTicked,
    tasks => c.tasks,
    groceries => c.groceries,
    meals => c.meals,
    learning => c.learning && c.books,
    career => c.career,
  };
}

/// What a new profile wants to keep track of: Your setup's switches, one
/// for everything Settings › General › What to show can turn on. Money is a
/// switch too. Money's tabs, Debts and loans and Credit & Installments pay
/// from or sit in accounts, so they need it and are off without it; Bills
/// shared with others and Life's switches don't.
class StartChoices {
  const StartChoices({
    this.money = true,
    this.planningTicked = true,
    this.reportsTicked = false,
    this.importTicked = false,
    this.filesTicked = false,
    this.debtsTicked = false,
    this.cardsTicked = false,
    this.groups = false,
    this.tasks = true,
    this.groceries = false,
    this.meals = false,
    this.learning = false,
    this.books = false,
    this.career = false,
  });

  /// Everything on: Your setup's Turn all on.
  static const all = StartChoices(
    reportsTicked: true,
    importTicked: true,
    filesTicked: true,
    debtsTicked: true,
    cardsTicked: true,
    groups: true,
    groceries: true,
    meals: true,
    learning: true,
    books: true,
    career: true,
  );

  /// Everything off: Your setup's Turn all off. Life still has its Calendar
  /// and Groups always shows, so it's a groups-only start.
  static const none = StartChoices(
    money: false,
    planningTicked: false,
    tasks: false,
  );

  /// What [answers] set, from where the switches start: Your setup's Use
  /// my answers, which undoes what was changed there.
  static StartChoices fromAnswers(Map<StartAsk, bool> answers) {
    var c = const StartChoices();
    for (final MapEntry(key: ask, value: yes) in answers.entries) {
      c = c.answer(ask, yes);
    }
    return c;
  }

  /// Whether every switch is on, which turns Turn all on into Turn all off.
  bool get allOn => this == all;

  /// An answer to [ask]: only its own switches change, so the rest of Your
  /// setup keeps what was changed there.
  StartChoices answer(StartAsk ask, bool yes) => switch (ask) {
    StartAsk.debts => copyWith(debts: yes),
    StartAsk.cards => copyWith(cards: yes),
    StartAsk.reports => copyWith(reports: yes),
    StartAsk.files => copyWith(import: yes, files: yes),
    StartAsk.tasks => copyWith(tasks: yes),
    StartAsk.groceries => copyWith(groceries: yes),
    StartAsk.meals => copyWith(meals: yes),
    StartAsk.learning => copyWith(learning: yes, books: yes),
    StartAsk.career => copyWith(career: yes),
  };

  /// Money's section: everyday spending and accounts.
  final bool money;

  /// What the ticks under Money hold; they count only with Money.
  final bool planningTicked, reportsTicked, importTicked, filesTicked;
  final bool debtsTicked, cardsTicked;
  final bool groups, tasks, groceries, meals, learning, books, career;

  /// Off whenever Money is: they're Money's tabs, or pay from accounts.
  bool get planning => money && planningTicked;
  bool get reports => money && reportsTicked;
  bool get import => money && importTicked;
  bool get files => money && filesTicked;
  bool get debts => money && debtsTicked;
  bool get cards => money && cardsTicked;

  /// Nothing of Life is on.
  bool get lifeOff =>
      !tasks && !groceries && !meals && !learning && !books && !career;

  StartChoices copyWith({
    bool? money,
    bool? planning,
    bool? reports,
    bool? import,
    bool? files,
    bool? debts,
    bool? cards,
    bool? groups,
    bool? tasks,
    bool? groceries,
    bool? meals,
    bool? learning,
    bool? books,
    bool? career,
  }) => StartChoices(
    money: money ?? this.money,
    planningTicked: planning ?? planningTicked,
    reportsTicked: reports ?? reportsTicked,
    importTicked: import ?? importTicked,
    filesTicked: files ?? filesTicked,
    debtsTicked: debts ?? debtsTicked,
    cardsTicked: cards ?? cardsTicked,
    groups: groups ?? this.groups,
    tasks: tasks ?? this.tasks,
    groceries: groceries ?? this.groceries,
    meals: meals ?? this.meals,
    learning: learning ?? this.learning,
    books: books ?? this.books,
    career: career ?? this.career,
  );

  List<bool> get _fields => [
    money,
    planning,
    reports,
    import,
    files,
    debts,
    cards,
    groups,
    tasks,
    groceries,
    meals,
    learning,
    books,
    career,
  ];

  @override
  bool operator ==(Object other) {
    if (other is! StartChoices) return false;
    final mine = _fields, theirs = other._fields;
    for (var i = 0; i < mine.length; i++) {
      if (mine[i] != theirs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_fields);

  /// What to show's saved set: Money's optional tabs, the two topics and
  /// Life's Groceries and Meals (which `life:view` can't hold for 0.7).
  /// Without Money, the section keys (R19): Money and Debts off, and Life
  /// off too when nothing of Life is ticked.
  Set<String> get show => {
    if (!money) ...{'hide:money', 'hide:debts'},
    if (!money && lifeOff) 'hide:life',
    // Planning before Cards, as a profile from before 0.9 saved them.
    if (planning) 'Planning',
    if (cards) 'Cards',
    if (reports) 'Reports',
    if (import) 'Import',
    if (files) 'Files',
    if (debts) 'debts',
    if (groups) 'groups',
    if (groceries) 'groceries',
    if (meals) 'meals',
  };

  /// Life's tabs as they'll show, in Life's own order; none when Life is
  /// off.
  List<String> get lifeShown => !money && lifeOff
      ? const []
      : [
          'Calendar',
          if (tasks) 'Tasks',
          if (groceries) 'Groceries',
          if (meals) 'Meals',
          if (learning) 'Learning',
          if (books) 'Books',
          if (career) 'Career',
        ];

  /// Life's tabs as `life:view` keeps them. Calendar always shows.
  Map<String, bool> get lifeTabs => {
    'Calendar': true,
    'Tasks': tasks,
    'Learning': learning,
    'Books': books,
    'Career': career,
  };

  /// Money's tabs as they'll show, in Money's own order; none without
  /// Money.
  List<String> get moneyTabs => !money
      ? const []
      : [
          'Accounts',
          'Activity',
          if (cards) 'Cards',
          if (planning) 'Planning',
          if (reports) 'Reports',
          if (import) 'Import',
          if (files) 'Files',
        ];
}

/// What this installation holds before a profile is open. Read only: it
/// mirrors what `LocalProfiles.create` will accept, so Welcome doesn't offer
/// what would then be refused. The stored key never leaves [readDeviceStart].
class DeviceStart {
  const DeviceStart({
    this.phase,
    this.keptFiles = false,
    this.keptName,
    this.pendingName,
  });
  static const fresh = DeviceStart();

  /// The saved stage, or null on a device that has never held a profile.
  final String? phase;

  /// An earlier profile's files are still here, so a new one can't start.
  final bool keptFiles;

  /// That profile's name, when it's known.
  final String? keptName;

  /// The name of a first run or restore that didn't finish.
  final String? pendingName;

  /// The last profile here was removed, and nothing of it is left.
  bool get removedLast => phase == 'empty' && !keptFiles;

  /// A first run or restore stopped part-way. Starting anything else would be
  /// refused, so it carries on instead.
  bool get unfinished => phase == 'initializing' || phase == 'restoring';
  bool get canCreate => (phase == null || phase == 'empty') && !keptFiles;
}

Future<DeviceStart> readDeviceStart(LocalProfiles profiles) async {
  final raw = await profiles.vault.read();
  Map<String, dynamic>? saved;
  if (raw != null) {
    try {
      saved = jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return DeviceStart.fresh;
    }
  }
  final phase = saved?['phase'] as String?;
  final kept = saved?['preserved'];
  final mayStart = phase == null || phase == 'empty';
  final files =
      mayStart &&
      await profiles.directory.exists() &&
      await profiles.directory.list().any(
        (f) => p.basename(f.path).contains('.sqlite'),
      );
  return DeviceStart(
    phase: phase,
    keptFiles: files,
    keptName: kept is Map ? kept['name'] as String? : null,
    pendingName: phase == 'initializing' || phase == 'restoring'
        ? saved!['name'] as String?
        : null,
  );
}

/// Why Salapiya couldn't open. Each has its own words on the failure screen.
enum StartupProblem {
  keyUnavailable,
  unreadable,
  missingRecords,
  newerVersion,
  damaged,
  restoreUnfinished,
  removalUnfinished,
  unknown,
}

/// The rules' words, as each starts. `rule_messages_test` holds these to the
/// rule files.
const startupMessages = <String, StartupProblem>{
  'Salapiya can’t reach the key': StartupProblem.keyUnavailable,
  'Salapiya can’t read what it needs': StartupProblem.unreadable,
  'Your profile’s records aren’t on this device': StartupProblem.missingRecords,
  'This version of Salapiya can’t open your records':
      StartupProblem.newerVersion,
  'Salapiya found a problem with your records': StartupProblem.damaged,
  'Some of your records are incomplete': StartupProblem.damaged,
  'Your records don’t add up': StartupProblem.damaged,
  'These records belong to a different profile': StartupProblem.damaged,
  'A restore didn’t finish': StartupProblem.restoreUnfinished,
  'Invalid recovery staging descriptor': StartupProblem.restoreUnfinished,
  'This profile’s folder points somewhere else':
      StartupProblem.removalUnfinished,
  'Some of this profile’s files are links': StartupProblem.removalUnfinished,
  'Some of this profile’s attached files are links':
      StartupProblem.removalUnfinished,
  'Invalid profile identity': StartupProblem.removalUnfinished,
  'Local removal path is outside': StartupProblem.removalUnfinished,
};

/// Which problem this is, from the rule's words and the stage that was saved.
/// A removal or restore that stopped part-way is what matters most, whatever
/// went wrong under it.
StartupProblem startupProblemOf(String? message, {String? phase}) {
  if (phase == 'removing') return StartupProblem.removalUnfinished;
  if (phase == 'restoring') return StartupProblem.restoreUnfinished;
  if (message == null) return StartupProblem.unknown;
  for (final MapEntry(key: start, value: problem) in startupMessages.entries) {
    if (message.startsWith(start)) return problem;
  }
  return StartupProblem.unknown;
}

/// What the failure screen says.
class StartupWords {
  const StartupWords({
    required this.title,
    required this.happened,
    required this.safe,
    required this.canDo,
  });
  final String title, happened, safe, canDo;
}

const _elsewhere =
    'A backup can restore them on another device, and Google sign-in there '
    'brings back what has synced.';

StartupWords startupWords(
  StartupProblem problem, {
  String? message,
  required bool desktop,
}) {
  final account = desktop ? 'Windows account' : 'account on this phone';
  return switch (problem) {
    StartupProblem.keyUnavailable => StartupWords(
      title: 'Salapiya can’t reach your profile’s key',
      happened:
          'The key that opens your profile isn’t available right now. Your '
          'device keeps it, not Salapiya.',
      safe: 'Your files. Nothing was reset or replaced.',
      canDo: 'Make sure you’re signed in to the same $account, then try again.',
    ),
    StartupProblem.unreadable => const StartupWords(
      title: 'Salapiya can’t read what opens your profile',
      happened: 'What Salapiya keeps to open your profile can’t be read.',
      safe: 'Your files. Nothing was reset or replaced.',
      canDo: 'Try again. If this keeps happening, $_elsewhere',
    ),
    StartupProblem.missingRecords => const StartupWords(
      title: 'Your records aren’t on this device',
      happened: 'The file that holds your records has gone from this device.',
      safe: 'Nothing was replaced with an empty profile.',
      canDo: 'If you moved it, put it back and try again. $_elsewhere',
    ),
    StartupProblem.newerVersion => const StartupWords(
      title: 'This version can’t open your records',
      happened: 'Your records need a newer version of Salapiya.',
      safe: 'Your files. Nothing was changed.',
      canDo: 'Update Salapiya, then open it again.',
    ),
    StartupProblem.damaged => const StartupWords(
      title: 'Salapiya found a problem with your records',
      happened:
          'A check on your records didn’t pass, so Salapiya stopped before '
          'opening them.',
      safe: 'Your files. Salapiya didn’t change them.',
      canDo: 'Keep your files as they are. $_elsewhere',
    ),
    StartupProblem.restoreUnfinished => StartupWords(
      title: 'A restore didn’t finish',
      happened: message != null && message.startsWith('A restore didn’t finish')
          ? message
          : 'Salapiya was restoring a backup here and stopped part-way.',
      safe: 'Your backup file isn’t affected.',
      canDo:
          'Try again. If this keeps happening, your backup can restore on '
          'another device.',
    ),
    StartupProblem.removalUnfinished => StartupWords(
      title: 'Removing this profile didn’t finish',
      happened:
          message != null &&
              startupMessages[_startOf(message)] ==
                  StartupProblem.removalUnfinished &&
              !message.startsWith('Invalid') &&
              !message.startsWith('Local')
          ? message
          : 'Salapiya was removing this profile from this device and stopped '
                'part-way.',
      safe: 'Your backups and connected account aren’t affected.',
      canDo: 'Try again. Salapiya carries on from where it stopped.',
    ),
    StartupProblem.unknown => StartupWords(
      title: 'Salapiya couldn’t open your profile',
      happened: 'Something on this device stopped it from opening.',
      safe: 'Your files. Nothing was reset or replaced.',
      canDo:
          'Check there’s free storage and that you’re signed in to the same '
          '$account, then try again.',
    ),
  };
}

String? _startOf(String message) {
  for (final start in startupMessages.keys) {
    if (message.startsWith(start)) return start;
  }
  return null;
}

/// How a sign-in ended, on a device with no profile yet, so nothing can talk
/// about "your records". Null when there's nothing to say.
String? noProfileNote(String? outcome) => switch (outcome) {
  null ||
  'ready' ||
  'google_code_exchange_verified' ||
  'waiting_for_google' ||
  'choosing_google_account' ||
  'interrupted_attempt_restored' => null,
  pickerFellBack => pickerFellBackNote,
  'wrong_account_local_data_preserved' =>
    'That Google account can’t be used here. Try another one.',
  'cancelled_local_data_preserved' ||
  'provider_cancelled' => 'Sign-in cancelled. Nothing was uploaded.',
  'late_callback_ignored' =>
    'That sign-in was cancelled, so it was ignored. Start again when you’re '
        'ready.',
  'browser_launch_failed' =>
    'Your browser didn’t open. Check that one is set up, then try again.',
  'expired_attempt_preserved_local_data' =>
    'That sign-in took too long, so it stopped. Start again when you’re ready.',
  _ => 'Sign-in didn’t finish. Nothing was uploaded. Try again.',
};

/// The connection's messages that assume a profile, as they read without one.
/// `rule_messages_test` holds the keys to the rule file.
const noProfileErrors = {
  'The connection dropped. Your records and waiting changes are safe. Try '
          'again when you’re connected.':
      'The connection dropped. Nothing changed on this device. Try again when '
      'you’re connected.',
  'The service couldn’t do that. Try again when you’re connected. Your '
          'records are safe.':
      'The service couldn’t do that. Nothing changed on this device. Try '
      'again when you’re connected.',
  'Sign in with the Google account this profile uses. Your records are still '
          'here.':
      'Sign in with Google again. Nothing changed on this device.',
  'You’ve been signed out. Sign in again to sync. Your records are still '
          'here.':
      'You’ve been signed out. Sign in again. Nothing changed on this device.',
  'Can’t connect right now. Your records are safe on this device.':
      'Can’t connect right now. Try again when you’re connected.',
};

String noProfileError(String message) => noProfileErrors[message] ?? message;

/// What the failure screen can show about the installation.
class StartupFacts {
  const StartupFacts({this.phase, this.folder});

  /// The stage that was saved, when it can be read.
  final String? phase;

  /// Where the profile's files are. Shown only under Show details.
  final String? folder;
}

/// Reads the saved stage after a failed start. Failing here changes nothing:
/// the screen just has less to say.
Future<StartupFacts> readStartupFacts(LocalProfiles profiles) async {
  final folder = profiles.directory.path;
  try {
    return StartupFacts(
      phase: (await readDeviceStart(profiles)).phase,
      folder: folder,
    );
  } on FileSystemException {
    return StartupFacts(folder: folder);
  } catch (_) {
    return StartupFacts(folder: folder);
  }
}
