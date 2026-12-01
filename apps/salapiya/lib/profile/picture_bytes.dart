import 'dart:typed_data';

import '../local/finance_domain.dart' show reject;

// A profile picture's bytes (0.8, 3.10): the limits, and what a picture's
// header says it is, read without decoding it. Plain Dart with no Flutter,
// so the store and its crash-test workers can use it; picture_data.dart
// re-exports it for everything else.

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
