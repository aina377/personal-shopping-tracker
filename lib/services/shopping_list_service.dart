import 'package:cloud_firestore/cloud_firestore.dart';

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

  /// Planned items ordered oldest first so the list reads in the order the
  /// student added them.
  Stream<List<ShoppingListItem>> watchItems(String studentId) {
    return _itemsReference(studentId).snapshots().map((snapshot) {
      final items = snapshot.docs.map(ShoppingListItem.fromFirestore).toList()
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
    return snapshot.docs.map(ShoppingListItem.fromFirestore).toList();
  }

  /// UCD021.
  Future<String> addItem({
    required String studentId,
    required String itemName,
    required double price,
    required int quantity,
    required ShoppingItemInputMethod inputMethod,
    String? referenceNumber,
    bool isAdjustment = false,
  }) async {
    await _ensureListExists(studentId);

    final document = _itemsReference(studentId).doc();
    await document.set(<String, dynamic>{
      ...ShoppingListItem(
        itemId: document.id,
        itemName: itemName.trim(),
        price: price,
        quantity: quantity,
        inputMethod: inputMethod,
        createdAt: null,
        referenceNumber: referenceNumber,
        isAdjustment: isAdjustment,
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
    String? referenceNumber,
  }) {
    return _itemsReference(studentId).doc(itemId).update(<String, dynamic>{
      'itemName': itemName.trim(),
      'price': price,
      'quantity': quantity,
      'referenceNumber': referenceNumber?.trim().isNotEmpty == true
          ? referenceNumber!.trim()
          : FieldValue.delete(),
    });
  }

  /// UCD023.
  Future<void> deleteItem({required String studentId, required String itemId}) {
    return _itemsReference(studentId).doc(itemId).delete();
  }

  /// UCD023 alternative course: "Reset" clears every planned item.
  Future<void> resetList(String studentId) async {
    final snapshot = await _itemsReference(studentId).get();
    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.delete(document.reference);
    }
    await batch.commit();
  }

  /// The list document only records who owns the list and when it was
  /// started. Totals are not stored: the screen always works them out from
  /// the items and the active budget.
  Future<void> _ensureListExists(String studentId) async {
    final snapshot = await _listReference(studentId).get();
    if (snapshot.exists) return;

    await _listReference(studentId).set(<String, dynamic>{
      'studentId': studentId,
      'createdAt': FieldValue.serverTimestamp(),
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
