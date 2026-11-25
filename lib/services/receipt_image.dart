import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Shrinks a receipt photo so it fits inside a Firestore document.
///
/// Cloud Storage is not enabled, so a receipt is stored as a base64 JPEG in
/// `receipts/{id}`. A document may hold 1 MiB, and base64 adds a third, so the
/// JPEG itself is kept at or under [maxBytes].
///
/// The text on a receipt has to stay readable, so the photo is not squeezed
/// harder than necessary: it starts at 1280 pixels and quality 72, and only
/// gets smaller if it is still too big.
class ReceiptImage {
  const ReceiptImage._();

  /// Largest stored JPEG, in bytes, before base64 encoding.
  static const int maxBytes = 600 * 1024;

  /// Longest side to start from, then the smaller sizes tried in turn.
  static const List<int> _sides = <int>[1280, 1024, 800, 640];
  static const List<int> _qualities = <int>[72, 60, 48];

  /// Returns a JPEG of [original] that is at most [maxBytes], or throws a
  /// [FormatException] when [original] is not an image or cannot be made small
  /// enough.
  static Uint8List compress(Uint8List original) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(original);
    } catch (_) {
      // A damaged or non-image file can make the decoder throw instead of
      // returning null; both mean the same thing here.
      decoded = null;
    }
    if (decoded == null) {
      throw const FormatException('That file is not a readable image.');
    }
    // Phone cameras store rotation in metadata; bake it in so the stored
    // photo is upright everywhere.
    final upright = img.bakeOrientation(decoded);

    for (final side in _sides) {
      final longest = upright.width > upright.height
          ? upright.width
          : upright.height;
      final scaled = longest > side
          ? img.copyResize(
              upright,
              width: upright.width >= upright.height ? side : null,
              height: upright.height > upright.width ? side : null,
              interpolation: img.Interpolation.average,
            )
          : upright;

      for (final quality in _qualities) {
        final bytes = Uint8List.fromList(
          img.encodeJpg(scaled, quality: quality),
        );
        if (bytes.length <= maxBytes) return bytes;
      }
    }
    throw const FormatException('That photo is too large to store.');
  }
}
