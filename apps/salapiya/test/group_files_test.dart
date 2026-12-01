import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/lists/list_kinds.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/shared/group_files.dart';

// Group attachments (Simpler groups review 2, rule R14): references in the
// `files` field, pictures drawn again as PNGs, PDFs checked, and the limits
// the server holds too.

const a = '6f2b1a0c-3d4e-4f50-8a61-7b8c9d0e1f30';

Future<Uint8List> picture(int w, int h) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF336699),
  );
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test(
    'a reference round-trips, and the format holds the server\u2019s limits',
    () {
      const f = GroupFile(id: a, ext: 'png', bytes: 20480, name: 'Gate.png');
      expect(f.line, '$a.png|20480|Gate.png');
      expect(f.path('g1'), 'g1/$a.png');
      final back = parseFiles(writeFiles([f, f]));
      expect(back.map((x) => x.line), [f.line, f.line]);
      expect(filesValueOk(''), isTrue);
      expect(filesValueOk(f.line), isTrue);
      expect(filesValueOk('$a.png|5242880|big.png'), isTrue);
      expect(filesValueOk('$a.png|5242881|big.png'), isFalse);
      expect(filesValueOk('$a.exe|10|run.exe'), isFalse);
      expect(filesValueOk('$a.png|10|a|b.png'), isFalse);
      expect(filesValueOk('$a.png|0|a.png'), isFalse);
      expect(filesValueOk('$a.png|10|'), isFalse);
      expect(filesValueOk('$a.png|10|${'x' * 121}'), isFalse);
      expect(filesValueOk(List.filled(11, f.line).join('\n')), isFalse);
      expect(listValueOk('files', f.line), isTrue);
    },
  );

  test('a name the field can hold, ending in what the file now is', () {
    expect(fileName('C:/photos/IMG|01\u0001.JPG', 'png'), 'IMG 01.png');
    expect(fileName('', 'pdf'), 'Document.pdf');
    expect(fileName('|||.png', 'png'), 'Picture.png');
    expect(fileName('${'n' * 300}.png', 'png').length, 120);
  });

  test('a PDF is kept as it is; anything that isn\u2019t a picture or PDF is refused', () async {
    final pdf = Uint8List.fromList(utf8.encode('%PDF-1.4\n%%EOF\n'));
    final (bytes, ext) = await prepareFile(pdf);
    expect(ext, 'pdf');
    expect(bytes, pdf);
    await expectLater(
      prepareFile(Uint8List.fromList(utf8.encode('MZ not a picture'))),
      throwsA(isA<LocalRuleException>()),
    );
    final big = Uint8List(maxFileBytes + 1)..setAll(0, utf8.encode('%PDF-'));
    await expectLater(prepareFile(big), throwsA(isA<LocalRuleException>()));
  });

  testWidgets('a picture is drawn again as a PNG no wider than 1280 px', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final wide = await picture(2000, 1000);
      final (bytes, ext) = await prepareFile(wide);
      expect(ext, 'png');
      expect(isPng(bytes), isTrue);
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, maxPictureSide);
      expect(frame.image.height, 640);
      frame.image.dispose();
      // A small one keeps its size.
      final small = await picture(300, 200);
      final (kept, _) = await prepareFile(small);
      final c2 = await ui.instantiateImageCodec(kept);
      final f2 = await c2.getNextFrame();
      expect((f2.image.width, f2.image.height), (300, 200));
      f2.image.dispose();
    });
  });

  test(
    'the memory store keeps, reads, draws seeded files and removes',
    () async {
      const f = GroupFile(id: a, ext: 'pdf', bytes: 3, name: 'a.pdf');
      final store = MemoryAttachments(
        seeded: {
          '$a.png': () async => Uint8List.fromList([1, 2]),
        },
      );
      expect(await store.read('g1', f), isNull);
      await store.upload('g1', f, Uint8List.fromList([7, 8, 9]));
      expect(await store.read('g1', f), [7, 8, 9]);
      const seeded = GroupFile(id: a, ext: 'png', bytes: 2, name: 'b.png');
      expect(await store.read('g1', seeded), [1, 2]);
      await store.remove('g1', f);
      expect(await store.read('g1', f), isNull);
      expect(store.removed, ['g1/$a.pdf']);
    },
  );
}
