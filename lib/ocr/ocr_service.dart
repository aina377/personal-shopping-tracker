/// Contract for the on-device text recognition used by UCD007 and UCD021.
///
/// Phase 2 implements this with `google_mlkit_text_recognition`. Nothing is
/// uploaded: the picked image is read on the device and only the extracted
/// text reaches the rest of the application, so `receiptImageUrl` and
/// `imageUrl` stay null everywhere.
abstract class OcrService {
  /// Reads every line of text from the image at [imagePath].
  ///
  /// Throws [OcrUnreadableException] when no text could be recognised, which
  /// the UI reports as "Unable to read the receipt. Please retake the photo or
  /// enter the expense manually."
  Future<List<String>> extractText(String imagePath);

  /// UCD007: parses receipt lines into reviewable items.
  Future<ReceiptScanResult> parseReceipt(String imagePath);

  /// UCD021: parses a price tag, product label or checkout screenshot into a
  /// single planned item. [ScannedItem.price] is null when no price was found,
  /// which the UI reports as "Price could not be detected. Please enter the
  /// price manually."
  Future<ScannedItem> parseSingleItem(String imagePath);

  /// Releases the platform recogniser.
  Future<void> dispose();
}

/// One line read from a receipt, before the student reviews it.
class ScannedItem {
  const ScannedItem({
    required this.itemName,
    required this.price,
    this.suggestedCategoryId,
  });

  final String itemName;

  /// Null when the price could not be detected.
  final double? price;

  /// Category chosen by keyword matching (UCD007 step 2.3). Null when no
  /// keyword matched, so the student selects a category manually.
  final String? suggestedCategoryId;

  ScannedItem copyWith({
    String? itemName,
    double? price,
    String? suggestedCategoryId,
  }) {
    return ScannedItem(
      itemName: itemName ?? this.itemName,
      price: price ?? this.price,
      suggestedCategoryId: suggestedCategoryId ?? this.suggestedCategoryId,
    );
  }
}

/// Everything extracted from one receipt image.
class ReceiptScanResult {
  const ReceiptScanResult({required this.items, required this.purchaseDate});

  final List<ScannedItem> items;

  /// Null when the receipt date could not be detected; the caller then uses
  /// the current date and time (SRS UCD007 alternative 2.2).
  final DateTime? purchaseDate;

  bool get isEmpty => items.isEmpty;
}

class OcrUnreadableException implements Exception {
  const OcrUnreadableException();

  @override
  String toString() =>
      'Unable to read the receipt. Please retake the photo or enter the '
      'expense manually.';
}

class OcrPermissionDeniedException implements Exception {
  const OcrPermissionDeniedException();

  @override
  String toString() => 'Camera access is required to scan receipts.';
}
