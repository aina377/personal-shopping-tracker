import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_category.dart';
import '../models/expense.dart';
import '../models/fixed_expense.dart';

/// Stores the student's fixed expenses and records each payment as an expense
/// on its due date.
///
/// There is no server job, so the payments are recorded by the app: whenever
/// the student opens it (and right after a fixed expense is saved), every due
/// date that has arrived since the last time is recorded, with the due date as
/// the purchase date. A student who stays away for a month finds the payments
/// of that month waiting, on the correct days.
class FixedExpenseService {
  FixedExpenseService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// A write batch holds at most 500 operations; one is kept for the fixed
  /// expense itself.
  static const int _batchSize = 400;

  CollectionReference<Map<String, dynamic>> get _fixedExpenses =>
      _firestore.collection('fixedExpenses');

  CollectionReference<Map<String, dynamic>> get _expenses =>
      _firestore.collection('expenses');

  Stream<List<FixedExpense>> watchStudentFixedExpenses(String studentId) {
    return _fixedExpenses
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map(
          (snapshot) => _sorted(snapshot.docs.map(FixedExpense.fromFirestore)),
        );
  }

  Future<List<FixedExpense>> fetchStudentFixedExpenses(String studentId) async {
    final snapshot = await _fixedExpenses
        .where('studentId', isEqualTo: studentId)
        .get();
    return _sorted(snapshot.docs.map(FixedExpense.fromFirestore));
  }

  /// Running commitments first, then the finished ones, each by name.
  static List<FixedExpense> _sorted(Iterable<FixedExpense> items) {
    final today = DateTime.now();
    return items.toList()..sort((first, second) {
      final byState = (first.isFinishedOn(today) ? 1 : 0).compareTo(
        second.isFinishedOn(today) ? 1 : 0,
      );
      if (byState != 0) return byState;
      return first.name.toLowerCase().compareTo(second.name.toLowerCase());
    });
  }

  Future<String> createFixedExpense({
    required String studentId,
    required Category category,
    required String name,
    required double amount,
    required FixedFrequency frequency,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    final document = _fixedExpenses.doc();
    await document.set(<String, dynamic>{
      ..._data(
        studentId: studentId,
        category: category,
        name: name,
        amount: amount,
        frequency: frequency,
        startDate: startDate,
        endDate: endDate,
      ),
      'recordedThrough': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return document.id;
  }

  /// Changes apply from the next payment on. Payments already recorded keep
  /// the amount they were recorded with.
  Future<void> updateFixedExpense({
    required FixedExpense existing,
    required Category category,
    required String name,
    required double amount,
    required FixedFrequency frequency,
    required DateTime startDate,
    DateTime? endDate,
  }) {
    return _fixedExpenses
        .doc(existing.id)
        .update(
          _data(
            studentId: existing.studentId,
            category: category,
            name: name,
            amount: amount,
            frequency: frequency,
            startDate: startDate,
            endDate: endDate,
          ),
        );
  }

  /// Stops all future payments. The payments already recorded stay in the
  /// student's expenses, so their history and reports do not change.
  Future<void> deleteFixedExpense(FixedExpense fixedExpense) {
    return _fixedExpenses.doc(fixedExpense.id).delete();
  }

  /// Used when a student deletes their account (UCD005).
  Future<void> deleteFixedExpensesForStudent(String studentId) async {
    final snapshot = await _fixedExpenses
        .where('studentId', isEqualTo: studentId)
        .get();
    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.delete(document.reference);
    }
    await batch.commit();
  }

  /// Records every due date up to [today] that is not recorded yet and
  /// returns how many payments were recorded.
  ///
  /// Safe to call as often as needed: a fixed expense remembers the last due
  /// date it recorded, and each payment has a fixed document id, so a payment
  /// can never be recorded twice, even by two phones at once.
  Future<int> recordDue(String studentId, {DateTime? today}) async {
    final now = _dateOnly(today ?? DateTime.now());
    final fixedExpenses = await fetchStudentFixedExpenses(studentId);
    var recorded = 0;

    for (final fixed in fixedExpenses) {
      final last = fixed.recordedThrough;
      final from = last == null
          ? fixed.startDate
          : DateTime(last.year, last.month, last.day + 1);
      final dueDates = fixed.dueDatesBetween(from, now);
      if (dueDates.isEmpty) continue;

      for (var offset = 0; offset < dueDates.length; offset += _batchSize) {
        final chunk = dueDates.sublist(
          offset,
          math.min(dueDates.length, offset + _batchSize),
        );
        final batch = _firestore.batch();

        for (final due in chunk) {
          batch.set(
            _expenses.doc(paymentId(fixed.id, due)),
            _paymentData(fixed, due),
          );
        }
        batch.update(_fixedExpenses.doc(fixed.id), <String, dynamic>{
          'recordedThrough': Timestamp.fromDate(chunk.last),
        });
        await batch.commit();
      }
      recorded += dueDates.length;
    }

    return recorded;
  }

  /// The id of the expense that records [fixedId] on [due]. Fixed, so writing
  /// the same payment twice writes the same document.
  static String paymentId(String fixedId, DateTime due) {
    final month = due.month.toString().padLeft(2, '0');
    final day = due.day.toString().padLeft(2, '0');
    return 'fx_${fixedId}_${due.year}$month$day';
  }

  Map<String, dynamic> _paymentData(FixedExpense fixed, DateTime due) {
    return <String, dynamic>{
      'studentId': fixed.studentId,
      'categoryId': fixed.categoryId,
      'categoryNameSnapshot': fixed.categoryName,
      'itemName': fixed.name,
      'price': fixed.amount,
      'quantity': 1,
      'adjustment': 0,
      'note': '',
      // The due date, with no time of day.
      'dateTime': Timestamp.fromDate(_dateOnly(due)),
      'hasTime': false,
      'source': ExpenseSource.fixed.storageValue,
      'receiptId': null,
      'fixedExpenseId': fixed.id,
      'fixedFrequency': fixed.frequency.storageValue,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> _data({
    required String studentId,
    required Category category,
    required String name,
    required double amount,
    required FixedFrequency frequency,
    required DateTime startDate,
    DateTime? endDate,
  }) {
    return <String, dynamic>{
      'studentId': studentId,
      'name': name.trim(),
      'categoryId': category.categoryId,
      'categoryNameSnapshot': category.categoryName,
      'amount': amount,
      'frequency': frequency.storageValue,
      'startDate': Timestamp.fromDate(_dateOnly(startDate)),
      'endDate': endDate == null
          ? null
          : Timestamp.fromDate(_dateOnly(endDate)),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);
}
