part of '../local/local_store.dart';

// The profile picture (0.8, 3.10). A photo is a 256 × 256 PNG in
// `profile_picture`, one row per profile, in the encrypted database; the
// built-in choice is the profile preference `picture`. Schema 9 adds the
// table and nothing else.
Future<void> _migratePicture(SqliteWriteContext tx) => tx.execute(
  '''CREATE TABLE IF NOT EXISTS profile_picture(owner_id TEXT PRIMARY KEY REFERENCES local_profile(id),
    png BLOB NOT NULL CHECK(length(png) BETWEEN 67 AND $maxPhotoPng), updated_at TEXT NOT NULL) STRICT''',
);

/// What my groups last got from this device, in `life_device` (it neither
/// syncs nor goes in a backup): the service's version, a hash of what was
/// sent (null for nothing), what was sent, and the change still waiting.
const _pictureNoteKey = 'picture:shared';

/// Checks a backup's picture section: `{contract: 1, png}`, a 256 × 256 PNG.
void validatePictureArchive(Map<String, dynamic> archive) {
  final png = archive['png'];
  if (archive.length != 2 || archive['contract'] != 1 || png is! String) {
    reject('This backup’s profile picture is damaged. Nothing changed.');
  }
  try {
    if (squarePng(base64.decode(png), photoSide, maxPhotoPng)) return;
  } on FormatException {
    // Falls through to the refusal.
  }
  reject('This backup’s profile picture is damaged. Nothing changed.');
}

extension PictureStore on LocalStore {
  /// The saved photo, or null.
  Future<Uint8List?> photo() async {
    final rows = await db.getAll(
      'SELECT png FROM profile_picture WHERE owner_id=?',
      [owner],
    );
    return rows.isEmpty
        ? null
        : Uint8List.fromList(rows.single['png'] as List<int>);
  }

  Future<void> savePhoto(Uint8List png) async {
    if (!squarePng(png, photoSide, maxPhotoPng)) {
      reject('This picture can’t be saved. Choose another.');
    }
    await db.execute(
      'INSERT INTO profile_picture VALUES(?,?,?) ON CONFLICT(owner_id) DO UPDATE SET png=excluded.png,updated_at=excluded.updated_at',
      [owner, png, DateTime.now().toUtc().toIso8601String()],
    );
  }

  /// Choosing a built-in picture or the initial deletes the photo.
  Future<void> clearPhoto() =>
      db.execute('DELETE FROM profile_picture WHERE owner_id=?', [owner]);

  /// The backup section, or null with no photo (then the key is left out).
  Future<Map<String, dynamic>?> capturePicture(SqliteReadContext tx) async {
    final rows = await tx.getAll(
      'SELECT png FROM profile_picture WHERE owner_id=?',
      [owner],
    );
    if (rows.isEmpty) return null;
    return {
      'contract': 1,
      'png': base64.encode(rows.single['png'] as List<int>),
    };
  }

  Future<void> restorePicture(Map<String, dynamic> archive) async {
    validatePictureArchive(archive);
    await savePhoto(base64.decode(archive['png'] as String));
  }

  // Show my picture in my groups. The service keeps one copy per Google
  // account (`apply_avatar`), so the last device to share it wins, and
  // turning it off anywhere takes it down.

  Future<Map<String, dynamic>> _pictureNote(SqliteReadContext tx) async {
    final rows = await tx.getAll('SELECT value FROM life_device WHERE key=?', [
      _pictureNoteKey,
    ]);
    return rows.isEmpty
        ? {}
        : Map<String, dynamic>.from(
            jsonDecode(rows.single['value'] as String) as Map,
          );
  }

  Future<void> _savePictureNote(
    SqliteWriteContext tx,
    Map<String, dynamic> note,
  ) => tx.execute(
    'INSERT INTO life_device VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
    [_pictureNoteKey, jsonEncode(note)],
  );

  /// My own copy's version, as the groups' download has it. Null when I'm
  /// in no group, so nothing of mine comes down.
  Future<int?> _myPictureVersion(SqliteReadContext tx, String remote) async =>
      (await tx.get(
            'SELECT max(version) AS v FROM p8_avatar WHERE owner_id=?',
            [remote],
          ))['v']
          as int?;

  /// Queues what my groups should see: a built-in id or `png:` and the
  /// 96 × 96 copy, or null to take it down. Nothing happens on a profile
  /// that isn't connected, or when it's what was already sent. Without
  /// [explicit], null only takes down what this device sent; turning the
  /// switch off ([explicit]) takes down whatever is there.
  Future<bool> queuePicture(String? want, {bool explicit = false}) =>
      db.writeTransaction((tx) async {
        final binding = await connectionIn(tx);
        if (binding == null || binding['phase'] != 'connected') return false;
        final note = await _pictureNote(tx);
        final hash = want == null
            ? null
            : sha256.convert(utf8.encode(want)).toString();
        if (note['sent'] == hash && (want != null || !explicit)) return false;
        if (want == null && note['sent'] == null && !explicit) return false;
        final version =
            note['version'] as int? ??
            await _myPictureVersion(tx, binding['remote_owner'] as String) ??
            0;
        if (want == null && version == 0) {
          await _savePictureNote(tx, {'version': 0, 'sent': null});
          return false;
        }
        await _queuePicture(tx, want, version, hash, retried: false);
        return true;
      });

  Future<void> _queuePicture(
    SqliteWriteContext tx,
    String? want,
    int version,
    String? hash, {
    required bool retried,
  }) async {
    final op = ListOp(
      id: newLocalId(),
      op: want == null ? 'delete' : 'put',
      target: 'avatar',
      scope: 'personal',
      profile: owner,
      group: '',
      list: '',
      record: '',
      kind: '',
      expectedVersion: version,
      fields: want == null ? null : {'picture': want},
      recordedAt: _listNow(),
    );
    await tx.execute('INSERT INTO p8_transport(id,payload) VALUES(?,?)', [
      op.id,
      op.payload,
    ]);
    // What the service's version will be once this lands.
    await _savePictureNote(tx, {
      'version': want == null ? 0 : version + 1,
      'sent': hash,
      'want': want,
      'op': op.id,
      'retried': retried,
    });
  }

  /// The service's answer to a picture change. It never becomes a change to
  /// check: a picture isn't a record, and the latest one simply wins.
  Future<void> recordPictureReceipt(
    ListOp op,
    String actor,
    Map<String, dynamic> receipt,
  ) => db.writeTransaction((tx) async {
    if (receipt['id'] != op.id ||
        receipt['owner_id'] != actor ||
        !['accepted', 'rejected'].contains(receipt['outcome'])) {
      reject(
        'Salapiya couldn’t confirm your picture with the service. Try again.',
      );
    }
    final note = await _pictureNote(tx);
    // A later change is queued behind it, and carries on from there.
    if (note['op'] != op.id) return;
    if (receipt['outcome'] == 'accepted') {
      await _savePictureNote(tx, {
        ...note,
        'version': receipt['version'] as int? ?? 0,
        'op': null,
      });
      return;
    }
    final reason = receipt['reason'];
    if (op.op == 'delete' && reason == 'invalid') {
      // Nothing was there to take down.
      await _savePictureNote(tx, {'version': 0, 'sent': null});
      return;
    }
    if (reason == 'changed' && note['retried'] != true) {
      // Another of my devices changed it: go again from its version.
      await _queuePicture(
        tx,
        note['want'] as String?,
        await _myPictureVersion(tx, actor) ?? 0,
        note['sent'] as String?,
        retried: true,
      );
      return;
    }
    // Forget it, so the next change tries again from the download.
    await tx.execute('DELETE FROM life_device WHERE key=?', [_pictureNoteKey]);
  });

  /// Each group's picture (review 1): the newest `groupLook` list's fields,
  /// by group.
  Future<Map<String, Map<String, String>>> groupLooks() async => {
    for (final r in await db.getAll(
      "SELECT group_id,fields FROM list_doc WHERE owner_id=? AND kind='groupLook' AND deleted=0 ORDER BY updated_at,id",
      [owner],
    ))
      r['group_id'] as String: Map<String, String>.from(
        jsonDecode(r['fields'] as String) as Map,
      ),
  };

  /// Members' shared pictures, by Google account, from the groups I'm in.
  Future<Map<String, String>> groupPictures() async => {
    for (final r in await db.getAll(
      'SELECT owner_id,picture FROM p8_avatar ORDER BY updated_at,id',
    ))
      if (r['owner_id'] case final String id) id: r['picture'] as String,
  };
}
