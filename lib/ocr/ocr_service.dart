/// Contract for the on-device text recognition used by UCD007 and UCD021.
///
/// Phase 2 implements this with `google_mlkit_text_recognition`. Nothing is
/// uploaded: the picked image is read on the device and only the extracted
/// text reaches the rest of the application.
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

/// Implemented by a recogniser that also knows how large each price was
/// printed.
abstract class PrintedPriceReader {
  /// The price that stood out in the last reading of [imagePath], or null.
  double? prominentPriceFor(String imagePath);
}

/// Implemented by a recogniser that can also decode the bars of a barcode, so
/// a price tag or product label gives its item code even when the digits
/// printed under the bars are too small to read as text.
abstract class BarcodeReader {
  /// The values of the barcodes found in the image at [imagePath], most
  /// likely product codes first. Empty when there is none.
  Future<List<String>> readBarcodes(String imagePath);
}

/// One line read from a receipt, before the student reviews it.
class ScannedItem {
  const ScannedItem({
    required this.itemName,
    required this.price,
    this.suggestedCategoryId,
    this.alternatives = const <ScannedItem>[],
    this.quantity = 1,
    this.note = '',
  });

  final String itemName;

  /// Something worth keeping with the item that is not its name, such as who a
  /// transfer was sent to. The review screen puts it in the note field.
  final String note;

  /// Units bought. Read from a receipt that prints unit price and quantity
  /// columns; 1 otherwise, in which case [price] is the line amount.
  final int quantity;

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
      quantity: quantity,
      note: note,
    );
  }
}

/// The items and the amount to pay read from checkout screenshots.
class CheckoutScanResult {
  const CheckoutScanResult({
    required this.items,
    this.totalPayable,
    this.totalRank = 0,
  });

  final List<ScannedItem> items;

  /// "Total Payment" or "Total" on the screenshot, or null.
  final double? totalPayable;

  /// How sure the total is: "Total Paid" or "Amount to pay" (3) beats a plain
  /// "Total" (2). Used to choose between screenshots.
  final int totalRank;

  bool get isEmpty => items.isEmpty && totalPayable == null;

  /// Sum of price x quantity of every item.
  double get itemsTotal =>
      items.fold(0.0, (sum, item) => sum + (item.price ?? 0) * item.quantity);

  /// Several screenshots of the same checkout, read as one. An item that
  /// shows on two overlapping screenshots is kept once.
  static CheckoutScanResult merge(Iterable<CheckoutScanResult> parts) {
    final items = <ScannedItem>[];
    final seen = <String>{};
    double? total;
    var rank = 0;
    for (final part in parts) {
      for (final item in part.items) {
        final key =
            '${item.itemName.toLowerCase()}|${item.price}|${item.quantity}';
        if (seen.add(key)) items.add(item);
      }
      final partTotal = part.totalPayable;
      if (partTotal != null && part.totalRank > rank) {
        total = partTotal;
        rank = part.totalRank;
      }
    }
    return CheckoutScanResult(
      items: List<ScannedItem>.unmodifiable(items),
      totalPayable: total,
      totalRank: rank,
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
    this.referenceNumber,
    this.otherReferences = const <String>[],
  });

  final List<ScannedItem> items;

  /// The receipt, invoice or order number printed on the document, or null
  /// when none was found. Two photos of one document share it.
  final String? referenceNumber;

  /// The other numbers read from the document (an order number beside the
  /// invoice number, the reference of the payment). They are kept with the
  /// expense so that a second photo that reads another line well still finds
  /// the first one.
  final List<String> otherReferences;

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

enum ReceiptAdjustmentKind {
  discount,
  voucher,
  shippingFee,
  shippingDiscount,

  /// A subsidy, service charge, tax, rounding or any other printed deduction.
  other,
}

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
