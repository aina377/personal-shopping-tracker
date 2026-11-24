import 'package:cloud_firestore/cloud_firestore.dart';

/// How the expense was recorded (SDD table 3.4).
enum ExpenseSource {
  manual,
  receipt;

  String get storageValue => name;

  String get label => switch (this) {
    ExpenseSource.manual => 'Manual',
    ExpenseSource.receipt => 'Receipt',
  };

  static ExpenseSource fromStorageValue(Object? value) {
    return value?.toString() == ExpenseSource.receipt.storageValue
        ? ExpenseSource.receipt
        : ExpenseSource.manual;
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
    required this.receiptImageUrl,
    required this.createdAt,
    required this.updatedAt,
    this.hasTime = true,
    this.receiptId,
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

  /// Always null in this build: receipt images are read by OCR but not
  /// uploaded, so no Cloud Storage URL exists (approved deviation from SDD).
  final String? receiptImageUrl;

  /// The `receipts/{id}` document holding the photo of the receipt this expense
  /// was scanned from, or null for an expense typed in by hand (or whose photo
  /// could not be stored). Every line of one receipt shares the same id.
  final String? receiptId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Amount actually spent on this line (SDD 5.4.2.6: price x quantity).
  double get totalAmount => price * quantity;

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
      receiptImageUrl: data['receiptImageUrl']?.toString(),
      receiptId: data['receiptId']?.toString(),
      createdAt: _asDate(data['createdAt'] ?? data['dateTime'] ?? data['date']),
      updatedAt: _asDate(data['updatedAt'] ?? data['dateTime'] ?? data['date']),
    );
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
    return expenses.fold<double>(0, (total, expense) => total + expense.totalAmount);
  }
}
