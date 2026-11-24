import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/budget.dart';
import '../models/shopping_list.dart';

/// Data access for the temporary shopping list (SDD ShoppingListDA).
///
/// The list document ID is the student UID because the data dictionary states
/// one list per student. Nothing written here ever reaches `expenses`, and the
/// student's budget document is only read, never modified (SRS UCD020).
class ShoppingListService {
  ShoppingListService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _listReference(String studentId) =>
      _firestore.collection('shoppingLists').doc(studentId);

  CollectionReference<Map<String, dynamic>> _itemsReference(String studentId) =>
      _listReference(studentId).collection('items');

  Stream<ShoppingList> watchList(String studentId) {
    return _listReference(studentId).snapshots().map((snapshot) {
      return snapshot.exists
          ? ShoppingList.fromFirestore(snapshot)
          : ShoppingList.empty(studentId);
    });
  }

  /// Planned items ordered oldest first so the list reads in the order the
  /// student added them.
  Stream<List<ShoppingListItem>> watchItems(String studentId) {
    return _itemsReference(studentId).snapshots().map((snapshot) {
      final items = snapshot.docs
          .map((document) => ShoppingListItem.fromFirestore(document, studentId))
          .toList()
        ..sort((first, second) {
          final firstDate = first.createdAt;
          final secondDate = second.createdAt;
          if (firstDate == null || secondDate == null) return 0;
          return firstDate.compareTo(secondDate);
        });
      return items;
    });
  }

  Future<List<ShoppingListItem>> fetchItems(String studentId) async {
    final snapshot = await _itemsReference(studentId).get();
    return snapshot.docs
        .map((document) => ShoppingListItem.fromFirestore(document, studentId))
        .toList();
  }

  /// UCD021.
  Future<String> addItem({
    required String studentId,
    required String itemName,
    required double price,
    required int quantity,
    required ShoppingItemInputMethod inputMethod,
  }) async {
    await _ensureListExists(studentId);

    final document = _itemsReference(studentId).doc();
    await document.set(<String, dynamic>{
      ...ShoppingListItem(
        itemId: document.id,
        listId: studentId,
        itemName: itemName.trim(),
        price: price,
        quantity: quantity,
        inputMethod: inputMethod,
        imageUrl: null,
        createdAt: null,
      ).toData(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return document.id;
  }

  /// UCD022.
  Future<void> updateItem({
    required String studentId,
    required String itemId,
    required String itemName,
    required double price,
    required int quantity,
  }) {
    return _itemsReference(studentId).doc(itemId).update(<String, dynamic>{
      'itemName': itemName.trim(),
      'price': price,
      'quantity': quantity,
    });
  }

  /// UCD023.
  Future<void> deleteItem({
    required String studentId,
    required String itemId,
  }) {
    return _itemsReference(studentId).doc(itemId).delete();
  }

  /// UCD023 alternative course: "Reset" clears every planned item.
  Future<void> resetList(String studentId) async {
    final snapshot = await _itemsReference(studentId).get();
    if (snapshot.docs.isEmpty) {
      await _saveEstimate(studentId: studentId, estimate: null);
      return;
    }

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.delete(document.reference);
    }
    await batch.commit();
    await _saveEstimate(studentId: studentId, estimate: null);
  }

  /// Stores the latest projection so the list document mirrors the documented
  /// `totalAmount`, `remainingBudget` and `budgetStatus` fields (SDD 3.6).
  Future<void> saveEstimate({
    required String studentId,
    required PurchaseBudgetEstimate estimate,
  }) {
    return _saveEstimate(studentId: studentId, estimate: estimate);
  }

  Future<void> _saveEstimate({
    required String studentId,
    required PurchaseBudgetEstimate? estimate,
  }) async {
    // A merge write alone would create the list without `createdAt`.
    await _ensureListExists(studentId);
    await _listReference(studentId).set(<String, dynamic>{
      'studentId': studentId,
      'totalAmount': estimate?.potentialTotal ?? 0,
      'remainingBudget': estimate?.remainingBudget ?? 0,
      'budgetStatus': (estimate?.status ?? SpendingStatus.safe).label,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _ensureListExists(String studentId) async {
    final snapshot = await _listReference(studentId).get();
    if (snapshot.exists) return;

    await _listReference(studentId).set(<String, dynamic>{
      'studentId': studentId,
      'totalAmount': 0,
      'remainingBudget': 0,
      'budgetStatus': SpendingStatus.safe.label,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Removes the list and every planned item, used when a student deletes
  /// their account (UCD005).
  Future<void> deleteListForStudent(String studentId) async {
    final items = await _itemsReference(studentId).get();
    final batch = _firestore.batch();
    for (final document in items.docs) {
      batch.delete(document.reference);
    }
    batch.delete(_listReference(studentId));
    await batch.commit();
  }
}
