import 'package:cloud_firestore/cloud_firestore.dart';

import 'fixed_expense.dart';

/// How the expense was recorded (SDD table 3.4). A fixed expense is recorded
/// by the app itself on each due date.
enum ExpenseSource {
  manual,
  receipt,
  fixed;

  String get storageValue => name;

  String get label => switch (this) {
    ExpenseSource.manual => 'Manual',
    ExpenseSource.receipt => 'Receipt',
    ExpenseSource.fixed => 'Fixed',
  };

  static ExpenseSource fromStorageValue(Object? value) {
    final text = value?.toString();
    for (final source in ExpenseSource.values) {
      if (source.storageValue == text) return source;
    }
    return ExpenseSource.manual;
  }
}

class Expense {
  const Expense({
    required this.id,
    required this.studentId,
    required this.itemName,
    required this.price,
    required this.quantity,
    required this.categoryId,
    required this.categoryName,
    required this.dateTime,
    required this.source,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.hasTime = true,
    this.receiptId,
    this.adjustment = 0,
    this.fixedExpenseId,
    this.fixedFrequency,
    this.referenceNumber,
    this.otherReferences = const <String>[],
  });

  final String id;
  final String studentId;
  final String itemName;

  /// Price of one unit, in RM.
  final double price;
  final int quantity;
  final String categoryId;
  final String categoryName;

  /// Purchase date, and the purchase time when [hasTime] is true. When the
  /// time was not recorded, this holds midnight of the purchase day and the
  /// time must not be shown (it is not "00:00").
  final DateTime dateTime;

  /// False when the student or the receipt gave a date without a time.
  /// Documents saved before this field existed always had a time, so a missing
  /// field reads as true.
  final bool hasTime;
  final ExpenseSource source;
  final String note;

  /// The `receipts/{id}` document holding the photo of the receipt this expense
  /// was scanned from, or null for an expense typed in by hand (or whose photo
  /// could not be stored). Every line of one receipt shares the same id.
  final String? receiptId;

  /// The fixed expense that recorded this payment, and how often it is paid.
  /// Both are null for an expense the student entered or scanned.
  final String? fixedExpenseId;
  final FixedFrequency? fixedFrequency;

  /// The receipt, invoice or order number of the document this expense comes
  /// from, typed or read from the photo. Null when there is none.
  final String? referenceNumber;

  /// The other numbers read from the same document (its order number beside
  /// the invoice number, the reference of the payment). A second photo of the
  /// document may read another of them well, so every one is compared.
  final List<String> otherReferences;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// This line's share of the vouchers, discounts and delivery fee of its
  /// receipt, in RM. Negative when the student paid less than the printed
  /// price, and 0 for most expenses.
  final double adjustment;

  /// Amount actually spent on this line: price x quantity (SDD 5.4.2.6), less
  /// any voucher or discount.
  double get totalAmount => price * quantity + adjustment;

  /// The adjustment that still applies after an edit. A share worked out for
  /// the old price or quantity does not fit new ones.
  double adjustmentFor(double newPrice, int newQuantity) =>
      newPrice == price && newQuantity == quantity ? adjustment : 0;

  /// Splits [net] over the receipt [lines] in proportion to their amounts, in
  /// whole sen, so the shares add up to [net] exactly. Nothing is split when it
  /// would leave nothing to pay.
  static List<double> shareAdjustment(List<double> lines, double net) {
    final cents = [for (final line in lines) (line * 100).round()];
    final total = cents.fold<int>(0, (running, value) => running + value);
    final netCents = (net * 100).round();
    if (netCents == 0 || total <= 0 || total + netCents <= 0) {
      return List<double>.filled(lines.length, 0);
    }

    final shares = [
      for (final value in cents) (netCents * value / total).round(),
    ];
    // Rounding can leave a sen over, which goes to the largest line.
    var largest = 0;
    for (var index = 1; index < cents.length; index++) {
      if (cents[index] > cents[largest]) largest = index;
    }
    shares[largest] += netCents - shares.fold<int>(0, (a, b) => a + b);
    return [for (final share in shares) share / 100];
  }

  factory Expense.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return Expense(
      id: document.id,
      studentId: (data['studentId'] ?? data['userId'])?.toString() ?? '',
      itemName: data['itemName']?.toString() ?? 'Unnamed item',
      price: _asDouble(data['price']),
      quantity: _asInt(data['quantity'], fallback: 1),
      categoryId: data['categoryId']?.toString() ?? '',
      categoryName:
          (data['categoryNameSnapshot'] ??
                  data['categoryName'] ??
                  data['category'])
              ?.toString() ??
          'Uncategorized',
      dateTime: _asDate(data['dateTime'] ?? data['date']),
      hasTime: data['hasTime'] is bool ? data['hasTime'] as bool : true,
      source: ExpenseSource.fromStorageValue(data['source']),
      note: data['note']?.toString() ?? '',
      receiptId: data['receiptId']?.toString(),
      adjustment: _asDouble(data['adjustment']),
      referenceNumber: _asReference(data['referenceNumber']),
      otherReferences: _asReferences(data['otherReferences']),
      fixedExpenseId: data['fixedExpenseId']?.toString(),
      fixedFrequency: data['fixedFrequency'] == null
          ? null
          : FixedFrequency.fromStorageValue(data['fixedFrequency']),
      createdAt: _asDate(data['createdAt'] ?? data['dateTime'] ?? data['date']),
      updatedAt: _asDate(data['updatedAt'] ?? data['dateTime'] ?? data['date']),
    );
  }

  static List<String> _asReferences(Object? value) {
    if (value is! Iterable) return const <String>[];
    return [
      for (final item in value)
        if (item != null && item.toString().trim().isNotEmpty)
          item.toString().trim(),
    ];
  }

  static String? _asReference(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int _asInt(Object? value, {required int fallback}) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  /// Always local wall-clock time. `Timestamp.toDate()` is already local; a
  /// stored ISO string ending in `Z` parses as UTC and is converted here so its
  /// hour is never shown in UTC.
  static DateTime _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value.toLocal();
    if (value is String) {
      return DateTime.tryParse(value)?.toLocal() ?? DateTime(1970);
    }
    return DateTime(1970);
  }

  /// The purchase day without its time, used by budgets, filters and reports
  /// so they behave the same whether or not a time was recorded.
  DateTime get purchaseDay =>
      DateTime(dateTime.year, dateTime.month, dateTime.day);

  /// Newest purchase first. An expense without a time is stored at midnight,
  /// so it sorts after the timed expenses of the same day. Expenses with the
  /// same date and time (typically several untimed ones on one day) fall back
  /// to when they were saved, newest first, then to the document ID so the
  /// order never changes between rebuilds.
  static int compareNewestFirst(Expense first, Expense second) {
    final byDate = second.dateTime.compareTo(first.dateTime);
    if (byDate != 0) return byDate;
    final bySaved = second.createdAt.compareTo(first.createdAt);
    if (bySaved != 0) return bySaved;
    return second.id.compareTo(first.id);
  }

  /// Total spent across a set of expenses, honouring quantity.
  static double totalOf(Iterable<Expense> expenses) {
    return expenses.fold<double>(
      0,
      (total, expense) => total + expense.totalAmount,
    );
  }
}
