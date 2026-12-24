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
    required this.itemName,
    required this.price,
    required this.quantity,
    required this.inputMethod,
    required this.createdAt,
    this.referenceNumber,
    this.isAdjustment = false,
  });

  final String itemId;
  final String itemName;
  final double price;
  final int quantity;
  final ShoppingItemInputMethod inputMethod;
  final DateTime? createdAt;

  /// The receipt or order number of the scanned document the item came from,
  /// so scanning the same document again is noticed.
  final String? referenceNumber;

  /// True for a shipping fee, a voucher or a discount read from a checkout. It
  /// is not something to buy, so the list shows it apart from the items and
  /// leaves it out of the item count, but it still counts in the estimate. A
  /// discount has a negative [price].
  final bool isAdjustment;

  double get total => price * quantity;

  factory ShoppingListItem.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return ShoppingListItem(
      itemId: document.id,
      itemName: data['itemName']?.toString() ?? '',
      price: asFirestoreDouble(data['price']),
      quantity: asFirestoreInt(data['quantity'], fallback: 1),
      inputMethod: ShoppingItemInputMethod.fromStorageValue(
        data['inputMethod'],
      ),
      createdAt: asFirestoreDate(data['createdAt']),
      referenceNumber: data['referenceNumber']?.toString(),
      isAdjustment: data['isAdjustment'] == true,
    );
  }

  Map<String, dynamic> toData() {
    return <String, dynamic>{
      'itemName': itemName,
      'price': price,
      'quantity': quantity,
      'inputMethod': inputMethod.storageValue,
      if (referenceNumber != null) 'referenceNumber': referenceNumber,
      if (isAdjustment) 'isAdjustment': true,
    };
  }

  ShoppingListItem copyWith({String? itemName, double? price, int? quantity}) {
    return ShoppingListItem(
      itemId: itemId,
      itemName: itemName ?? this.itemName,
      price: price ?? this.price,
      quantity: quantity ?? this.quantity,
      inputMethod: inputMethod,
      createdAt: createdAt,
      referenceNumber: referenceNumber,
      isAdjustment: isAdjustment,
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
