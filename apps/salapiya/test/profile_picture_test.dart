import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/connected/command_connector.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_store.dart';
import 'package:salapiya/profile/picture_data.dart';

import 'local_test_support.dart';

const actor = '30000000-0000-4000-8000-000000000016';

Uint8List bytes(List<int> b) => Uint8List.fromList(b);
List<int> be32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
List<int> le32(int v) => [v & 255, v >> 8 & 255, v >> 16 & 255, v >> 24 & 255];

/// A PNG header only: signature and IHDR, which is all the check reads.
Uint8List pngHeader(int w, int h) => bytes([
  0x89, ...ascii.encode('PNG\r\n\x1a\n'), //
  0, 0, 0, 13, ...ascii.encode('IHDR'), ...be32(w), ...be32(h),
  8, 2, 0, 0, 0, 0, 0, 0, 0,
]);

/// A JPEG with an APP0 segment before its frame, as cameras write them.
Uint8List jpegHeader(int w, int h) => bytes([
  0xff, 0xd8, //
  0xff, 0xe0, 0, 16, ...ascii.encode('JFIF\x00'), 1, 1, 0, 0, 1, 0, 1, 0, 0,
  0xff, 0xc2, 0, 17, 8, h >> 8, h & 255, w >> 8, w & 255, 3,
  1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1,
]);

Uint8List webp(String chunk, List<int> body) => bytes([
  ...ascii.encode('RIFF'), ...le32(4 + 8 + body.length), //
  ...ascii.encode('WEBP'), ...ascii.encode(chunk), ...le32(body.length),
  ...body, ...List.filled(8, 0),
]);

Uint8List noise(int w, int h, int seed) {
  final r = Random(seed);
  return bytes([for (var i = 0; i < w * h * 4; i++) r.nextInt(256)]);
}

Future<ui.Image> drawn(int w, int h) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = const Color(0xff336699),
    )
    ..drawCircle(Offset(w / 2, h / 2), h / 3, Paint()..color = Colors.amber);
  return recorder.endRecording().toImage(w, h);
}

Future<void> connect(LocalStore store) async {
  await store.stageConnection(actor, 'picture@example.test', newLocalId());
  await store.db.execute("UPDATE connected_profile SET phase='connected'");
}

/// `apply_avatar`, as far as these tests need it: one copy per account,
/// a version that must match, put and delete.
class FakeAvatars {
  String? picture;
  int version = 0;
  final sent = <ListOp>[];
  Map<String, dynamic> answer(ListOp op) {
    sent.add(op);
    Map<String, dynamic> no(String reason) => {
      'id': op.id,
      'owner_id': actor,
      'outcome': 'rejected',
      'reason': reason,
      'version': null,
      'change_no': null,
    };
    if (op.target != 'avatar' || op.scope != 'personal') return no('invalid');
    if (op.expectedVersion != version) return no('changed');
    if (op.op == 'delete') {
      if (picture == null) return no('invalid');
      picture = null;
      version = 0;
    } else {
      picture = op.fields!['picture'];
      version++;
    }
    return {
      'id': op.id,
      'owner_id': actor,
      'outcome': 'accepted',
      'reason': null,
      'version': version,
      'change_no': version,
    };
  }

  Future<void> upload(LocalStore store) async {
    final connector = FinancialConnector(
      store: store,
      actor: actor,
      credentials: () async => null,
      submit: (_, _) async => throw StateError('No money changes here'),
      submitLists: (id, payload) async => answer(ListOp.decode(id, payload)),
    );
    while (await store.db.getNextCrudTransaction() != null) {
      await connector.uploadData(store.db);
    }
  }
}

void main() {
  group('limits from the header', () {
    test('PNG, JPEG and WebP sizes come from their headers', () {
      expect(pictureHeader(pngHeader(640, 480)), (
        type: PictureType.png,
        width: 640,
        height: 480,
      ));
      expect(pictureHeader(jpegHeader(4000, 3000)), (
        type: PictureType.jpeg,
        width: 4000,
        height: 3000,
      ));
      // Lossy: a frame tag, the start code, then 14-bit sizes.
      expect(
        pictureHeader(
          webp('VP8 ', [0, 0, 0, 0x9d, 0x01, 0x2a, 0x20, 0x03, 0x58, 0x02]),
        ),
        (type: PictureType.webp, width: 800, height: 600),
      );
      // Lossless: 14 bits each, less one.
      final bits = (1024 - 1) | (768 - 1) << 14;
      expect(pictureHeader(webp('VP8L', [0x2f, ...le32(bits)])), (
        type: PictureType.webp,
        width: 1024,
        height: 768,
      ));
      // Extended: 24 bits each, less one.
      expect(
        pictureHeader(webp('VP8X', [0, 0, 0, 0, 0x3f, 0x1f, 0, 0xff, 0x0f, 0])),
        (type: PictureType.webp, width: 8000, height: 4096),
      );
    });

    test('refuses another type, too small, too big and over 10 MB', () {
      String refusal(void Function() check) {
        try {
          check();
        } on LocalRuleException catch (e) {
          return e.message;
        }
        return 'accepted';
      }

      expect(refusal(() => checkPhoto(pngHeader(128, 128))), 'accepted');
      expect(refusal(() => checkPhoto(jpegHeader(8000, 8000))), 'accepted');
      expect(
        refusal(() => checkPhoto(bytes(ascii.encode('GIF89a......')))),
        'Choose a PNG, JPEG or WebP picture.',
      );
      expect(
        refusal(() => checkPhoto(pngHeader(127, 400))),
        'This picture is too small. Choose one at least 128 × 128.',
      );
      expect(
        refusal(() => checkPhoto(jpegHeader(8001, 200))),
        'This picture is too big: at most 8,000 pixels on a side.',
      );
      expect(
        refusal(() => checkPhotoBytes(maxPhotoBytes + 1)),
        'This picture is over 10 MB. Choose a smaller one.',
      );
      expect(refusal(() => checkPhotoBytes(maxPhotoBytes)), 'accepted');
    });
  });

  group('ids and the shared value', () {
    test('built-in ids read back, and anything else is refused', () {
      expect(parseBuiltIn('icon:leaf:3'), const BuiltInPicture('leaf', 3));
      expect(const BuiltInPicture('heart', 5).id, 'icon:heart:5');
      expect(builtInIcons, hasLength(12));
      expect(pictureColourNames, hasLength(6));
      for (final bad in ['icon:leaf:6', 'icon:dog:1', 'leaf', 'icon:Leaf:1']) {
        expect(parseBuiltIn(bad), isNull, reason: bad);
      }
    });

    test('a shared picture shows only when it is a 96 × 96 PNG', () {
      final small = encodePngRgb(96, 96, noise(96, 96, 1));
      expect(parseShared('png:${base64.encode(small)}'), isA<PhotoPicture>());
      final wrong = encodePngRgb(64, 64, noise(64, 64, 2));
      expect(parseShared('png:${base64.encode(wrong)}'), isNull);
      expect(parseShared('png:not base64'), isNull);
      expect(parseShared('icon:sun:1'), const BuiltInPicture('sun', 1));
    });
  });

  group('the PNG writer and cropping', () {
    test('a 96 × 96 copy of pure noise stays under 32 KB', () {
      final png = encodePngRgb(96, 96, noise(96, 96, 3));
      expect(png.length, lessThanOrEqualTo(maxSharedBytes));
      expect(squarePng(png, sharedSide, maxSharedBytes), isTrue);
      expect(sharedValue(PhotoPicture(png), png).length, lessThan(43700));
    });

    testWidgets('a crop is saved at 256 and shared at 96', (tester) async {
      await tester.runAsync(() async {
        final image = await drawn(400, 300);
        final png = await cropToPng(
          image,
          const Rect.fromLTWH(50, 0, 300, 300),
          photoSide,
        );
        image.dispose();
        expect(pictureHeader(png), (
          type: PictureType.png,
          width: 256,
          height: 256,
        ));
        final small = await sharedCopy(png);
        expect(squarePng(small, sharedSide, maxSharedBytes), isTrue);
        // A checked photo decodes small enough to crop.
        final big = await decodeForCrop(
          encodePngRgb(2400, 1200, noise(2400, 1200, 4)),
        );
        expect([big.width, big.height], [2048, 1024]);
        big.dispose();
      });
    });
  });

  group('storage', () {
    test('schema 8 upgrades to 9 and keeps everything', () async {
      final f = await LocalFixture.open();
      try {
        await f.account('Kept wallet', '100.00');
        await f.store.db.execute('DROP TABLE profile_picture');
        await f.store.db.execute('UPDATE local_schema SET version=8');
        await f.store.migrate();
        expect(
          (await f.store.db.get('SELECT version FROM local_schema'))['version'],
          9,
        );
        expect(await f.store.photo(), isNull);
        expect((await f.store.snapshot()).accounts.single.name, 'Kept wallet');
        await f.store.integrity();
      } finally {
        await f.close();
      }
    });

    test(
      'a photo comes back from a backup; an older one restores without',
      () async {
        final f = await LocalFixture.open();
        final dir = await Directory.systemTemp.createTemp('salapiya-picture-');
        final old = await Directory.systemTemp.createTemp(
          'salapiya-picture-old-',
        );
        try {
          await f.account('Restored wallet');
          final photo = encodePngRgb(256, 256, noise(256, 256, 5));
          await f.store.savePhoto(photo);
          final bundle = await LocalBackup.capture(f.store);
          expect(bundle['localSchema'], 9);
          expect((bundle['picture'] as Map)['contract'], 1);
          final sealed = await LocalBackup.seal(bundle, 'A' * 43 + '=');
          final opened = await LocalBackup.unseal(sealed, 'A' * 43 + '=');
          final restored = await LocalProfiles(
            dir,
            MemoryProfileVault(),
          ).restore(opened);
          expect(await restored.photo(), photo);

          final before = Map<String, dynamic>.from(bundle)
            ..remove('picture')
            ..['localSchema'] = 8;
          LocalBackup.validate(before);
          final back = await LocalProfiles(
            old,
            MemoryProfileVault(),
          ).restore(before);
          expect(await back.photo(), isNull);
          expect(
            (await back.snapshot()).accounts.single.name,
            'Restored wallet',
          );

          final damaged = Map<String, dynamic>.from(bundle)
            ..['picture'] = {
              'contract': 1,
              'png': base64.encode(pngHeader(96, 96)),
            };
          expect(
            () => LocalBackup.validate(damaged),
            throwsA(isA<LocalRuleException>()),
          );
          await restored.close();
          await back.close();
        } finally {
          await f.close();
          await dir.delete(recursive: true);
          await old.delete(recursive: true);
        }
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('choosing something else deletes the photo', () async {
      final f = await LocalFixture.open();
      try {
        await f.store.savePhoto(encodePngRgb(256, 256, noise(256, 256, 6)));
        await f.store.clearPhoto();
        expect(await f.store.photo(), isNull);
        expect(
          () => f.store.savePhoto(encodePngRgb(128, 128, noise(128, 128, 7))),
          throwsA(isA<LocalRuleException>()),
        );
      } finally {
        await f.close();
      }
    });
  });

  group('show my picture in my groups', () {
    test('nothing is sent from a profile that isn’t connected', () async {
      final f = await LocalFixture.open();
      try {
        expect(await f.store.queuePicture('icon:leaf:3'), isFalse);
        expect(await f.store.db.getNextCrudTransaction(), isNull);
      } finally {
        await f.close();
      }
    });

    test('on, then off, takes the service copy down', () async {
      final f = await LocalFixture.open();
      final service = FakeAvatars();
      try {
        await connect(f.store);
        expect(await f.store.queuePicture('icon:leaf:3'), isTrue);
        // The same picture again sends nothing.
        expect(await f.store.queuePicture('icon:leaf:3'), isFalse);
        await service.upload(f.store);
        expect(service.picture, 'icon:leaf:3');
        expect(service.version, 1);
        final small = encodePngRgb(96, 96, noise(96, 96, 8));
        final photo = sharedValue(PhotoPicture(small), small);
        expect(await f.store.queuePicture(photo), isTrue);
        await service.upload(f.store);
        expect(service.picture, photo);
        expect(await f.store.queuePicture(null), isTrue);
        await service.upload(f.store);
        expect(service.picture, isNull);
        expect(service.sent.map((o) => (o.op, o.expectedVersion)), [
          ('put', 0),
          ('put', 1),
          ('delete', 2),
        ]);
        // Off with nothing there sends nothing.
        expect(await f.store.queuePicture(null), isFalse);
      } finally {
        await f.close();
      }
    });

    test('a change from another device is gone over, once', () async {
      final f = await LocalFixture.open();
      final service = FakeAvatars()
        ..picture = 'icon:sun:1'
        ..version = 4;
      try {
        await connect(f.store);
        // What the groups' download says my copy is.
        await f.store.db.execute(
          'INSERT INTO p8_avatar(id,group_id,owner_id,picture,version,updated_at) VALUES(?,?,?,?,?,?)',
          [
            'g:$actor',
            '40000000-0000-4000-8000-000000000016',
            actor,
            'icon:sun:1',
            4,
            '2026-11-26 01:00:00Z',
          ],
        );
        while (true) {
          final t = await f.store.db.getNextCrudTransaction();
          if (t == null) break;
          await t.complete();
        }
        expect(await f.store.groupPictures(), {actor: 'icon:sun:1'});
        // This device starts from the download's version.
        await f.store.queuePicture('icon:moon:2');
        await service.upload(f.store);
        expect(service.picture, 'icon:moon:2');
        // Another device moves it on; this one's next change is refused,
        // then goes again from the download's version.
        service.version = 9;
        await f.store.db.execute(
          'UPDATE p8_avatar SET version=9 WHERE owner_id=?',
          [actor],
        );
        while (true) {
          final t = await f.store.db.getNextCrudTransaction();
          if (t == null) break;
          await t.complete();
        }
        await f.store.queuePicture('icon:star:4');
        await service.upload(f.store);
        expect(service.picture, 'icon:star:4');
        expect(service.sent.map((o) => (o.op, o.expectedVersion)), [
          ('put', 4),
          ('put', 5),
          ('put', 9),
        ]);
        // Turning it off on a device that never sent it still takes it down.
        final other = await LocalFixture.open();
        try {
          await connect(other.store);
          expect(await other.store.queuePicture(null), isFalse);
        } finally {
          await other.close();
        }
        expect(await f.store.queuePicture(null, explicit: true), isTrue);
        await service.upload(f.store);
        expect(service.picture, isNull);
      } finally {
        await f.close();
      }
    });
  });
}
