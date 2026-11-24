import 'package:cloud_firestore/cloud_firestore.dart';

import 'budget.dart';

/// How a planned item reached the temporary shopping list (SDD table 3.7).
enum ShoppingItemInputMethod {
  manual,
  image;

  String get storageValue => name;

  static ShoppingItemInputMethod fromStorageValue(Object? value) {
    return value?.toString() == ShoppingItemInputMethod.image.storageValue
        ? ShoppingItemInputMethod.image
        : ShoppingItemInputMethod.manual;
  }
}

double asFirestoreDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int asFirestoreInt(Object? value, {required int fallback}) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

/// Always returns local wall-clock time. A string such as
/// `2026-11-18T12:36:00Z` parses as UTC, so it is converted to local time here
/// instead of showing the UTC hour on screen.
DateTime? asFirestoreDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value.toLocal();
  if (value is String) return DateTime.tryParse(value)?.toLocal();
  return null;
}

/// A single planned purchase (SDD class 207).
///
/// Items live in `shoppingLists/{studentId}/items/{itemId}` and are never
/// written to `expenses`; they only feed the Check Purchase Budget estimate.
class ShoppingListItem {
  const ShoppingListItem({
    required this.itemId,
    required this.listId,
    required this.itemName,
    required this.price,
    required this.quantity,
    required this.inputMethod,
    required this.imageUrl,
    required this.createdAt,
  });

  final String itemId;
  final String listId;
  final String itemName;
  final double price;
  final int quantity;
  final ShoppingItemInputMethod inputMethod;
  final String? imageUrl;
  final DateTime? createdAt;

  double get total => price * quantity;

  factory ShoppingListItem.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
    String listId,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return ShoppingListItem(
      itemId: document.id,
      listId: data['listId']?.toString() ?? listId,
      itemName: data['itemName']?.toString() ?? '',
      price: asFirestoreDouble(data['price']),
      quantity: asFirestoreInt(data['quantity'], fallback: 1),
      inputMethod: ShoppingItemInputMethod.fromStorageValue(
        data['inputMethod'],
      ),
      imageUrl: data['imageUrl']?.toString(),
      createdAt: asFirestoreDate(data['createdAt']),
    );
  }

  Map<String, dynamic> toData() {
    return <String, dynamic>{
      'listId': listId,
      'itemName': itemName,
      'price': price,
      'quantity': quantity,
      'inputMethod': inputMethod.storageValue,
      // Receipt and product images are not uploaded in this build, so the
      // documented URL field stays null (approved deviation from SDD 3.7).
      'imageUrl': imageUrl,
    };
  }

  ShoppingListItem copyWith({
    String? itemName,
    double? price,
    int? quantity,
  }) {
    return ShoppingListItem(
      itemId: itemId,
      listId: listId,
      itemName: itemName ?? this.itemName,
      price: price ?? this.price,
      quantity: quantity ?? this.quantity,
      inputMethod: inputMethod,
      imageUrl: imageUrl,
      createdAt: createdAt,
    );
  }
}

/// The student's single temporary shopping list (SDD class 206).
///
/// The document ID is the student's UID because the data dictionary states one
/// list per student.
class ShoppingList {
  const ShoppingList({
    required this.listId,
    required this.studentId,
    required this.totalAmount,
    required this.remainingBudget,
    required this.budgetStatus,
    required this.createdAt,
  });

  final String listId;
  final String studentId;
  final double totalAmount;
  final double remainingBudget;
  final SpendingStatus budgetStatus;
  final DateTime? createdAt;

  factory ShoppingList.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return ShoppingList(
      listId: document.id,
      studentId: data['studentId']?.toString() ?? document.id,
      totalAmount: asFirestoreDouble(data['totalAmount']),
      remainingBudget: asFirestoreDouble(data['remainingBudget']),
      budgetStatus: SpendingStatus.fromStorageValue(data['budgetStatus']),
      createdAt: asFirestoreDate(data['createdAt']),
    );
  }

  static ShoppingList empty(String studentId) {
    return ShoppingList(
      listId: studentId,
      studentId: studentId,
      totalAmount: 0,
      remainingBudget: 0,
      budgetStatus: SpendingStatus.safe,
      createdAt: null,
    );
  }
}

/// Result of UCD020 Check Purchase Budget.
///
/// This is a read-only projection: it never records an expense and never
/// modifies the stored budget.
class PurchaseBudgetEstimate {
  const PurchaseBudgetEstimate({
    required this.budgetAmount,
    required this.totalSpending,
    required this.potentialTotal,
    required this.status,
  });

  final double budgetAmount;
  final double totalSpending;
  final double potentialTotal;
  final SpendingStatus status;

  double get projectedTotal => totalSpending + potentialTotal;

  double get remainingBudget => budgetAmount - projectedTotal;

  /// Adds the planned items to the current spending and compares the projected
  /// total with the budget (SDD 5.6.2.2).
  factory PurchaseBudgetEstimate.calculate({
    required double budgetAmount,
    required double totalSpending,
    required Iterable<ShoppingListItem> items,
  }) {
    final potentialTotal = items.fold<double>(
      0,
      (total, item) => total + item.total,
    );

    return PurchaseBudgetEstimate(
      budgetAmount: budgetAmount,
      totalSpending: totalSpending,
      potentialTotal: potentialTotal,
      status: SpendingStatus.evaluate(
        totalSpending: totalSpending + potentialTotal,
        budgetAmount: budgetAmount,
      ),
    );
  }
}
