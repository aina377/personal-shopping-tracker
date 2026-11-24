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
    this.alternatives = const <ScannedItem>[],
  });

  final String itemName;

  /// Set when the image listed several items. The student picks one; they are
  /// never added together automatically.
  final List<ScannedItem> alternatives;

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
      alternatives: alternatives,
    );
  }
}

/// Everything extracted from one receipt image.
class ReceiptScanResult {
  const ReceiptScanResult({
    required this.items,
    required this.purchaseDate,
    this.purchaseDateHasTime = false,
    this.adjustments = const <ReceiptAdjustment>[],
    this.totalPaid,
  });

  final List<ScannedItem> items;

  /// Discount, voucher and shipping lines. Amounts are signed: reductions are
  /// negative. They are shown for reconciliation and never saved as expenses.
  final List<ReceiptAdjustment> adjustments;

  /// The "Total Paid" printed on the receipt, or null when none was found.
  final double? totalPaid;

  /// Sum of every adjustment. A shipping fee (positive) and a shipping
  /// discount (negative) cancel each other here.
  double get adjustmentsTotal =>
      adjustments.fold(0.0, (sum, adjustment) => sum + adjustment.amount);

  /// Null when the receipt date could not be detected; the caller then uses
  /// the current date and time (SRS UCD007 alternative 2.2).
  final DateTime? purchaseDate;

  /// True when the receipt printed a time with [purchaseDate]. When false the
  /// time is left empty ("Time not recorded") instead of being set to 00:00.
  final bool purchaseDateHasTime;

  bool get isEmpty => items.isEmpty;
}

enum ReceiptAdjustmentKind { discount, voucher, shippingFee, shippingDiscount }

/// A non-item receipt line that changes what was paid. [amount] is signed:
/// discounts, vouchers and shipping discounts are negative, a shipping fee is
/// positive.
class ReceiptAdjustment {
  const ReceiptAdjustment({
    required this.kind,
    required this.label,
    required this.amount,
  });

  final ReceiptAdjustmentKind kind;
  final String label;
  final double amount;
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
