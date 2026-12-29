import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_category.dart';
import '../models/expense.dart';
import 'receipt_service.dart';

/// Canonical expense access uses Firebase Auth UID stored as `studentId`.
///
/// `Expense.fromFirestore` retains field-level legacy compatibility for the
/// approved migration. Queries intentionally use only the canonical field: the
/// production app must not be deployed with this code until the approved
/// `userId` -> `studentId` backfill has completed.
class ExpenseService {
  ExpenseService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  late final ReceiptService _receiptService = ReceiptService(
    firestore: _firestore,
  );

  CollectionReference<Map<String, dynamic>> get _expenses =>
      _firestore.collection('expenses');

  Stream<List<Expense>> watchStudentExpenses(String studentId) {
    return _expenses.where('studentId', isEqualTo: studentId).snapshots().map((
      snapshot,
    ) {
      final expenses = snapshot.docs.map(Expense.fromFirestore).toList()
        ..sort(Expense.compareNewestFirst);
      return expenses;
    });
  }

  /// One-shot read used by the budget alert check after an expense changes.
  Future<List<Expense>> fetchStudentExpenses(String studentId) async {
    final snapshot = await _expenses
        .where('studentId', isEqualTo: studentId)
        .get();
    return snapshot.docs.map(Expense.fromFirestore).toList()
      ..sort(Expense.compareNewestFirst);
  }

  /// UCD006. The purchase date and time default to now; the student may
  /// correct them, or clear the time ([hasTime] false). [receiptId] links a
  /// receipt photo the student attached, if any.
  Future<String> createExpense({
    required String studentId,
    required Category category,
    required String itemName,
    required double price,
    required int quantity,
    required String note,
    ExpenseSource source = ExpenseSource.manual,
    DateTime? dateTime,
    bool hasTime = true,
    String? receiptId,
    String? referenceNumber,
  }) async {
    final document = _expenses.doc();
    await document.set(<String, dynamic>{
      ..._expenseData(
        studentId: studentId,
        category: category,
        itemName: itemName,
        price: price,
        quantity: quantity,
        note: note,
        source: source,
        dateTime: dateTime ?? DateTime.now(),
        hasTime: hasTime,
        receiptId: receiptId,
        referenceNumber: referenceNumber,
      ),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return document.id;
  }

  /// UCD007. Each reviewed receipt line is stored as its own expense with the
  /// source "receipt". [receiptId] points at the stored photo of the receipt
  /// (see `ReceiptService`), shared by every line.
  Future<List<String>> createExpensesFromReceipt({
    required String studentId,
    required List<ReceiptExpenseDraft> drafts,
    String? receiptId,
    String? referenceNumber,
    List<String> otherReferences = const <String>[],
  }) async {
    if (drafts.isEmpty) return const <String>[];

    final batch = _firestore.batch();
    final ids = <String>[];

    for (final draft in drafts) {
      final document = _expenses.doc();
      ids.add(document.id);
      batch.set(document, <String, dynamic>{
        ..._expenseData(
          studentId: studentId,
          category: draft.category,
          itemName: draft.itemName,
          price: draft.price,
          quantity: draft.quantity,
          note: draft.note,
          source: ExpenseSource.receipt,
          dateTime: draft.dateTime ?? DateTime.now(),
          // Without a detected or chosen date the current date and time are
          // used, so the time is then known.
          hasTime: draft.dateTime == null ? true : draft.hasTime,
          receiptId: receiptId,
          referenceNumber: referenceNumber,
          otherReferences: otherReferences,
          adjustment: draft.adjustment,
        ),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
    return ids;
  }

  /// UCD009. The original purchase date and time are kept unless the student
  /// corrected them ([dateTime] and [hasTime]).
  Future<void> updateExpense({
    required Expense existingExpense,
    required Category category,
    required String itemName,
    required double price,
    required int quantity,
    required String note,
    DateTime? dateTime,
    bool? hasTime,
    required String? receiptId,
    String? referenceNumber,
  }) {
    return _expenses
        .doc(existingExpense.id)
        .update(
          _expenseData(
            studentId: existingExpense.studentId,
            category: category,
            itemName: itemName,
            price: price,
            quantity: quantity,
            note: note,
            source: existingExpense.source,
            dateTime: dateTime ?? existingExpense.dateTime,
            hasTime: hasTime ?? existingExpense.hasTime,
            receiptId: receiptId,
            referenceNumber: referenceNumber,
            adjustment: existingExpense.adjustmentFor(price, quantity),
          ),
        );
  }

  /// Changes what a payment recorded for a fixed expense cost, for a bill that
  /// came to a different amount than the fixed expense says.
  Future<void> updateAmount(Expense expense, double amount) {
    return _expenses.doc(expense.id).update(<String, dynamic>{
      'price': amount,
      'quantity': 1,
      'adjustment': 0,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Moves an expense to the day it was really paid. Only the day changes: a
  /// payment recorded for a fixed expense has no time of day.
  Future<void> moveToDay(Expense expense, DateTime day) {
    return _expenses.doc(expense.id).update(<String, dynamic>{
      'dateTime': Timestamp.fromDate(DateTime(day.year, day.month, day.day)),
      'hasTime': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Moves expenses to other categories, all or none (batches of 400).
  Future<void> moveToCategories(
    Iterable<({Expense expense, Category category})> moves,
  ) async {
    final list = moves.toList();
    for (var offset = 0; offset < list.length; offset += 400) {
      final batch = _firestore.batch();
      for (final move in list.skip(offset).take(400)) {
        batch.update(_expenses.doc(move.expense.id), <String, dynamic>{
          'categoryId': move.category.categoryId,
          'categoryNameSnapshot': move.category.categoryName,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  /// Saves the number of the document that backs an expense that has none.
  Future<void> attachReference(Expense expense, String referenceNumber) {
    return _expenses.doc(expense.id).update(<String, dynamic>{
      'referenceNumber': referenceNumber.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Deletes an expense. When it was the last expense scanned from its
  /// receipt, the stored receipt photo is deleted too, so no photo is left
  /// behind that nothing points at.
  Future<void> deleteExpense(Expense expense) async {
    await _expenses.doc(expense.id).delete();
    await deleteReceiptIfUnused(
      studentId: expense.studentId,
      receiptId: expense.receiptId,
    );
  }

  /// Deletes the receipt photo once no expense points at it any more, after an
  /// expense was deleted or its photo was replaced or removed. One receipt
  /// photo can be shared by every line scanned from it, so it is only removed
  /// with its last expense.
  Future<void> deleteReceiptIfUnused({
    required String studentId,
    required String? receiptId,
  }) async {
    if (receiptId == null || receiptId.isEmpty) return;

    try {
      final others = await _expenses
          .where('studentId', isEqualTo: studentId)
          .where('receiptId', isEqualTo: receiptId)
          .limit(1)
          .get();
      if (others.docs.isEmpty) await _receiptService.deleteReceipt(receiptId);
    } catch (_) {
      // The expense change is already saved. A photo that could not be
      // removed now is harmless and is reported by the data audit tool.
    }
  }

  /// Used when a student deletes their account (UCD005).
  Future<void> deleteExpensesForStudent(String studentId) async {
    await _receiptService.deleteReceiptsForStudent(studentId);
    final snapshot = await _expenses
        .where('studentId', isEqualTo: studentId)
        .get();
    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.delete(document.reference);
    }
    await batch.commit();
  }

  Map<String, dynamic> _expenseData({
    required String studentId,
    required Category category,
    required String itemName,
    required double price,
    required int quantity,
    required String note,
    required ExpenseSource source,
    required DateTime dateTime,
    required bool hasTime,
    required String? receiptId,
    String? referenceNumber,
    List<String> otherReferences = const <String>[],
    double adjustment = 0,
  }) {
    // Without a time only the day is meaningful, so it is stored at local
    // midnight. That keeps budgets, filters and reports (which compare days)
    // correct, and never invents a time of day.
    final storedDateTime = hasTime
        ? dateTime
        : DateTime(dateTime.year, dateTime.month, dateTime.day);
    return <String, dynamic>{
      // Firebase Authentication UID is the canonical ownership field.
      'studentId': studentId,
      'categoryId': category.categoryId,
      'categoryNameSnapshot': category.categoryName,
      'itemName': itemName.trim(),
      'price': price,
      'quantity': quantity,
      'adjustment': adjustment,
      'note': note.trim(),
      // Timestamp stores the instant in UTC; Timestamp.toDate() converts it
      // back to the device's local time, so the wall-clock time is kept.
      'dateTime': Timestamp.fromDate(storedDateTime),
      'hasTime': hasTime,
      'source': source.storageValue,
      // The photo lives in `receipts/{receiptId}`, not Cloud Storage.
      'receiptId': receiptId,
      // Null for an expense with no document number, which also clears a
      // number the student removed while editing.
      'referenceNumber':
          referenceNumber == null || referenceNumber.trim().isEmpty
          ? null
          : referenceNumber.trim(),
      // Only written when there are some, so editing an expense never wipes the
      // numbers it was saved with.
      if (otherReferences.isNotEmpty) 'otherReferences': otherReferences,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

/// One reviewed receipt line, ready to be saved as an expense.
class ReceiptExpenseDraft {
  const ReceiptExpenseDraft({
    required this.itemName,
    required this.price,
    required this.quantity,
    required this.category,
    this.note = '',
    this.dateTime,
    this.hasTime = true,
    this.adjustment = 0,
  });

  final String itemName;
  final double price;
  final int quantity;
  final Category category;
  final String note;

  /// Date read from the receipt. When the OCR could not detect one, the
  /// current date and time are used instead (SRS UCD007 alternative 2.2).
  final DateTime? dateTime;

  /// False when the receipt gave a date but no time and the student did not
  /// set one, so "Time not recorded" is shown instead of an invented time.
  final bool hasTime;

  /// See [Expense.adjustment].
  final double adjustment;
}
