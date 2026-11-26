import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../local/finance_domain.dart' show reject;

// The profile picture (0.8, 3.10): my initial, one of twelve built-in
// pictures in one of the six chart series colours, or my own photo. The
// built-in choice is the profile preference `picture`; a photo is a 256 × 256
// PNG in `profile_picture`. Shared with my groups only when I turn it on.

/// What the profile shows in its circle.
sealed class ProfilePicture {
  const ProfilePicture();

  /// The profile preference `picture`: null for the initial, `photo`, or a
  /// built-in id such as `icon:leaf:3`.
  String? get preference;
}

/// The first letter of the name, as before 0.8. The default.
final class InitialPicture extends ProfilePicture {
  const InitialPicture();
  @override
  String? get preference => null;
  @override
  bool operator ==(Object other) => other is InitialPicture;
  @override
  int get hashCode => 0;
}

/// One of [builtInIcons] on a tint of one of the six series colours.
final class BuiltInPicture extends ProfilePicture {
  const BuiltInPicture(this.icon, this.colour);
  final String icon;

  /// An index into `chartSeries`, 0–5.
  final int colour;
  String get id => 'icon:$icon:$colour';
  @override
  String? get preference => id;
  @override
  bool operator ==(Object other) =>
      other is BuiltInPicture && other.icon == icon && other.colour == colour;
  @override
  int get hashCode => Object.hash(icon, colour);
}

/// My photo, a square PNG: 256 × 256 for my own, 96 × 96 for a member's.
final class PhotoPicture extends ProfilePicture {
  const PhotoPicture(this.png);
  final Uint8List png;
  @override
  String? get preference => 'photo';
  @override
  bool operator ==(Object other) =>
      other is PhotoPicture && identical(other.png, png);
  @override
  int get hashCode => identityHashCode(png);
}

/// The twelve built-in pictures, in the order the chooser shows them. Their
/// ids are what's stored and shared, so they never change; the server takes
/// `icon:[a-z]{1,20}:[0-9]`.
const builtInIcons = <String, IconData>{
  'paw': Icons.pets,
  'leaf': Icons.eco,
  'flower': Icons.local_florist,
  'sun': Icons.wb_sunny,
  'moon': Icons.dark_mode,
  'star': Icons.star,
  'coffee': Icons.local_cafe,
  'book': Icons.menu_book,
  'music': Icons.music_note,
  'bicycle': Icons.pedal_bike,
  'house': Icons.home,
  'heart': Icons.favorite,
};

/// What each picture is called to a screen reader.
const builtInNames = <String, String>{
  'paw': 'Paw',
  'leaf': 'Leaf',
  'flower': 'Flower',
  'sun': 'Sun',
  'moon': 'Moon',
  'star': 'Star',
  'coffee': 'Coffee',
  'book': 'Book',
  'music': 'Music',
  'bicycle': 'Bicycle',
  'house': 'House',
  'heart': 'Heart',
};

/// The series colours' names, in `chartSeries` order.
const pictureColourNames = ['Violet', 'Teal', 'Plum', 'Ochre', 'Blue', 'Gray'];

/// A built-in id, or null when it isn't one this build knows.
BuiltInPicture? parseBuiltIn(String? id) {
  final m = RegExp(r'^icon:([a-z]{1,20}):([0-9])$').firstMatch(id ?? '');
  if (m == null || !builtInIcons.containsKey(m[1])) return null;
  final colour = int.parse(m[2]!);
  if (colour >= pictureColourNames.length) return null;
  return BuiltInPicture(m[1]!, colour);
}

// Limits (3.10).
const maxPhotoBytes = 10 * 1024 * 1024;
const minPhotoSide = 128, maxPhotoSide = 8000;

/// My saved photo, and the copy my groups get.
const photoSide = 256, sharedSide = 96;

/// The server's cap on the shared copy (`apply_avatar`).
const maxSharedBytes = 32 * 1024;

/// The most a saved photo may be (`profile_picture`'s check).
const maxPhotoPng = 512 * 1024;

enum PictureType { png, jpeg, webp }

typedef PictureHeader = ({PictureType type, int width, int height});

int _be16(Uint8List b, int i) => b[i] << 8 | b[i + 1];
int _be32(Uint8List b, int i) =>
    b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3];
int _le16(Uint8List b, int i) => b[i] | b[i + 1] << 8;
int _le24(Uint8List b, int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16;
bool _ascii(Uint8List b, int i, String s) =>
    b.length >= i + s.length &&
    [for (var k = 0; k < s.length; k++) b[i + k] == s.codeUnitAt(k)]
        .every((v) => v);

/// The type and size a picture says it is, read from its header without
/// decoding it. Null for anything that isn't a PNG, JPEG or WebP it can read.
PictureHeader? pictureHeader(Uint8List b) {
  if (b.length >= 24 &&
      b[0] == 0x89 &&
      _ascii(b, 1, 'PNG\r\n\x1a\n') &&
      _ascii(b, 12, 'IHDR')) {
    return (type: PictureType.png, width: _be32(b, 16), height: _be32(b, 20));
  }
  if (b.length >= 4 && b[0] == 0xff && b[1] == 0xd8) {
    var i = 2;
    while (i + 3 < b.length) {
      if (b[i] != 0xff) return null;
      var marker = b[i + 1];
      // Fill bytes before a marker.
      while (marker == 0xff && i + 2 < b.length) {
        i++;
        marker = b[i + 1];
      }
      if (marker == 0xd8 ||
          marker == 0x01 ||
          (marker >= 0xd0 && marker <= 0xd7)) {
        i += 2;
        continue;
      }
      if (marker == 0xd9 || marker == 0xda) return null;
      if (i + 4 >= b.length) return null;
      final length = _be16(b, i + 2);
      if (length < 2) return null;
      final frame =
          marker >= 0xc0 &&
          marker <= 0xcf &&
          marker != 0xc4 &&
          marker != 0xc8 &&
          marker != 0xcc;
      if (frame) {
        if (i + 9 > b.length) return null;
        return (
          type: PictureType.jpeg,
          width: _be16(b, i + 7),
          height: _be16(b, i + 5),
        );
      }
      i += 2 + length;
    }
    return null;
  }
  if (b.length >= 30 && _ascii(b, 0, 'RIFF') && _ascii(b, 8, 'WEBP')) {
    if (_ascii(b, 12, 'VP8 ') &&
        b[23] == 0x9d &&
        b[24] == 0x01 &&
        b[25] == 0x2a) {
      return (
        type: PictureType.webp,
        width: _le16(b, 26) & 0x3fff,
        height: _le16(b, 28) & 0x3fff,
      );
    }
    if (_ascii(b, 12, 'VP8L') && b[20] == 0x2f) {
      final bits = b[21] | b[22] << 8 | b[23] << 16 | b[24] << 24;
      return (
        type: PictureType.webp,
        width: (bits & 0x3fff) + 1,
        height: ((bits >> 14) & 0x3fff) + 1,
      );
    }
    if (_ascii(b, 12, 'VP8X')) {
      return (
        type: PictureType.webp,
        width: _le24(b, 24) + 1,
        height: _le24(b, 27) + 1,
      );
    }
  }
  return null;
}

/// Refuses a photo by its size in bytes, before it's read.
void checkPhotoBytes(int bytes) {
  if (bytes > maxPhotoBytes) {
    reject('This picture is over 10 MB. Choose a smaller one.');
  }
  if (bytes < 1) reject('This picture can’t be read. Choose another.');
}

/// Refuses a photo by its header: type, then size. Nothing is decoded.
PictureHeader checkPhoto(Uint8List bytes) {
  checkPhotoBytes(bytes.length);
  final h = pictureHeader(bytes);
  if (h == null) reject('Choose a PNG, JPEG or WebP picture.');
  if (h.width < minPhotoSide || h.height < minPhotoSide) {
    reject('This picture is too small. Choose one at least 128 × 128.');
  }
  if (h.width > maxPhotoSide || h.height > maxPhotoSide) {
    reject('This picture is too big: at most 8,000 pixels on a side.');
  }
  return h;
}

/// True for a PNG of exactly [side] × [side] and at most [most] bytes,
/// checked from its header.
bool squarePng(Uint8List b, int side, int most) {
  final h = pictureHeader(b);
  return b.length <= most &&
      h?.type == PictureType.png &&
      h?.width == side &&
      h?.height == side;
}

/// A shared picture as the server takes it: a built-in id, or `png:` and the
/// 96 × 96 copy in base64.
String sharedValue(ProfilePicture p, Uint8List? smallPng) => switch (p) {
  BuiltInPicture() => p.id,
  _ => 'png:${base64.encode(smallPng!)}',
};

/// A member's shared picture, or null when it can't be shown (then their
/// initial shows).
ProfilePicture? parseShared(String? value) {
  if (value == null) return null;
  if (value.startsWith('png:')) {
    try {
      final png = base64.decode(value.substring(4));
      return squarePng(png, sharedSide, maxSharedBytes)
          ? PhotoPicture(png)
          : null;
    } on FormatException {
      return null;
    }
  }
  return parseBuiltIn(value);
}

// A small PNG writer. Flutter's own encoder writes RGBA with no say over its
// size; the copy my groups get must be at most 32 KB, and a 96 × 96 RGB
// picture is 27,744 bytes before compression, so this one can't go over.

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 != 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
});

int _crc(List<int> bytes) {
  var c = 0xffffffff;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
  }
  return c ^ 0xffffffff;
}

/// An opaque PNG from straight RGBA bytes, alpha dropped.
Uint8List encodePngRgb(int width, int height, Uint8List rgba) {
  if (rgba.length != width * height * 4) {
    throw ArgumentError('Expected ${width * height * 4} bytes');
  }
  final rows = Uint8List(height * (1 + width * 3));
  var o = 0;
  for (var y = 0; y < height; y++) {
    rows[o++] = 0; // No filter.
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      rows[o++] = rgba[i];
      rows[o++] = rgba[i + 1];
      rows[o++] = rgba[i + 2];
    }
  }
  final out = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  void chunk(String type, List<int> data) {
    final head = ByteData(4)..setUint32(0, data.length);
    final body = [...ascii.encode(type), ...data];
    final crc = ByteData(4)..setUint32(0, _crc(body));
    out
      ..add(head.buffer.asUint8List())
      ..add(body)
      ..add(crc.buffer.asUint8List());
  }

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // Bit depth.
    ..setUint8(9, 2); // RGB; compression, filter and interlace stay 0.
  chunk('IHDR', ihdr.buffer.asUint8List());
  chunk('IDAT', ZLibEncoder(level: 9).convert(rows));
  chunk('IEND', const []);
  return out.takeBytes();
}

/// [crop] (in [image]'s pixels) drawn at [side] × [side] as an opaque PNG.
/// A see-through photo sits on white, the photo's own background rather
/// than a colour of the app, so it reads the same in every theme.
Future<Uint8List> cropToPng(ui.Image image, Rect crop, int side) async {
  final recorder = ui.PictureRecorder();
  final target = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
  Canvas(recorder)
    ..drawRect(target, Paint()..color = Colors.white)
    ..drawImageRect(
      image,
      crop,
      target,
      Paint()..filterQuality = FilterQuality.high,
    );
  final picture = recorder.endRecording();
  final drawn = await picture.toImage(side, side);
  picture.dispose();
  try {
    final data = await drawn.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (data == null) reject('This picture can’t be read. Choose another.');
    return encodePngRgb(side, side, data.buffer.asUint8List());
  } finally {
    drawn.dispose();
  }
}

/// Decodes a checked photo small enough to crop: its shorter side about
/// 1024 and its longer at most 4096, so an 8,000-pixel photo never decodes
/// whole.
Future<ui.Image> decodeForCrop(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final w = descriptor.width, h = descriptor.height;
    final scale = math.min(
      1.0,
      math.min(1024 / math.min(w, h), 4096 / math.max(w, h)),
    );
    final codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (w * scale).round()),
      targetHeight: math.max(1, (h * scale).round()),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } catch (e) {
    if (e is Error) rethrow;
    reject('This picture can’t be read. Choose another.');
  } finally {
    descriptor?.dispose();
    buffer.dispose();
  }
}

/// The 96 × 96 copy of a saved photo, for my groups.
Future<Uint8List> sharedCopy(Uint8List png) async {
  final image = await decodeForCrop(png);
  try {
    return await cropToPng(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      sharedSide,
    );
  } finally {
    image.dispose();
  }
}
