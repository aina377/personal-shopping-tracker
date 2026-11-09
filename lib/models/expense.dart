import 'package:cloud_firestore/cloud_firestore.dart';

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
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String studentId;
  final String itemName;
  final double price;
  final int quantity;
  final String categoryId;
  final String categoryName;
  final DateTime dateTime;
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;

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
      source: data['source']?.toString() ?? 'manual',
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

  static DateTime _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime(1970);
    return DateTime(1970);
  }
}
