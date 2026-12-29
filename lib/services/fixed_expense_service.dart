import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_category.dart';
import '../models/expense.dart';
import '../models/fixed_expense.dart';
import 'duplicate_guard.dart';

/// A payment that fell due while an expense that looks like it was already
/// added: the app asks the student before it records the payment again.
class DueQuestion {
  const DueQuestion({
    required this.fixed,
    required this.due,
    required this.expense,
  });

  final FixedExpense fixed;
  final DateTime due;

  /// The expense the student already has that may be this payment.
  final Expense expense;
}

/// What recording the due payments found.
class DueRecording {
  const DueRecording({required this.recorded, required this.questions});

  final int recorded;

  /// At most one per fixed expense; its later payments wait for the answer.
  final List<DueQuestion> questions;
}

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

  /// Like [recordDue], but a payment is not recorded when the student already
  /// has an expense that looks like it, paid before the due date. The first
  /// such payment of each fixed expense comes back as a [DueQuestion], and the
  /// payments after it wait until it is answered with [answerDueQuestion].
  Future<DueRecording> recordDueAsking(
    String studentId, {
    DateTime? today,
  }) async {
    final now = _dateOnly(today ?? DateTime.now());
    final fixedExpenses = await fetchStudentFixedExpenses(studentId);
    List<Expense>? expenses;
    var recorded = 0;
    final questions = <DueQuestion>[];

    for (final fixed in fixedExpenses) {
      final last = fixed.recordedThrough;
      final from = last == null
          ? fixed.startDate
          : DateTime(last.year, last.month, last.day + 1);
      final dueDates = fixed.dueDatesBetween(from, now);
      if (dueDates.isEmpty) continue;

      expenses ??= await _loadExpenses(studentId);
      final toRecord = <DateTime>[];
      for (final due in dueDates) {
        final early = DuplicateGuard.earlyPaymentFor(
          fixed: fixed,
          due: due,
          expenses: expenses,
          today: now,
        );
        if (early != null) {
          questions.add(DueQuestion(fixed: fixed, due: due, expense: early));
          break;
        }
        toRecord.add(due);
      }
      await _recordDates(fixed, toRecord);
      recorded += toRecord.length;
    }
    return DueRecording(recorded: recorded, questions: questions);
  }

  Future<List<Expense>> _loadExpenses(String studentId) async {
    final snapshot = await _expenses
        .where('studentId', isEqualTo: studentId)
        .get();
    return snapshot.docs.map(Expense.fromFirestore).toList();
  }

  Future<void> _recordDates(FixedExpense fixed, List<DateTime> dueDates) async {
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
  }

  /// The student's answer to a [DueQuestion]. When the expense they already
  /// have is this payment, it stands in for it: it is tied to the fixed
  /// expense and the due date is not recorded again. Otherwise the due date is
  /// recorded as usual.
  Future<void> answerDueQuestion(
    DueQuestion question, {
    required bool alreadyPaid,
  }) async {
    final fixed = question.fixed;
    if (!alreadyPaid) {
      await _recordDates(fixed, [question.due]);
      return;
    }
    final batch = _firestore.batch();
    batch.update(_expenses.doc(question.expense.id), <String, dynamic>{
      'fixedExpenseId': fixed.id,
      'fixedFrequency': fixed.frequency.storageValue,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(_fixedExpenses.doc(fixed.id), <String, dynamic>{
      'recordedThrough': Timestamp.fromDate(question.due),
    });
    await batch.commit();
  }

  /// The student paid [count] payments of [fixed] ahead of their due dates, on
  /// [paidOn]. One payment is recorded on the day it was paid (so it falls in
  /// the right week and month), at [amount] when the bill came to something
  /// else. Several are recorded as one expense on that day. Either way the due
  /// dates they cover are not recorded again. Returns the covered due dates.
  ///
  /// [due] names the payment the student means. When it has already fallen due
  /// the app records it first, so it is corrected here (its amount, and its day
  /// when the student paid before it fell due) instead of covering a later one.
  Future<List<DateTime>> payAhead({
    required FixedExpense fixed,
    required int count,
    required DateTime paidOn,
    double? amount,
    DateTime? due,
  }) async {
    // Payments that fell due before now are recorded first, so the ones
    // covered here are really the next ones.
    await recordDue(fixed.studentId);

    final named = due == null ? null : _dateOnly(due);
    if (named != null && !named.isAfter(_dateOnly(DateTime.now()))) {
      final paid = _dateOnly(paidOn);
      await _expenses.doc(paymentId(fixed.id, named)).update(<String, dynamic>{
        'price': amount ?? fixed.amount,
        if (paid.isBefore(named)) 'dateTime': Timestamp.fromDate(paid),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return [named];
    }
    final snapshot = await _fixedExpenses.doc(fixed.id).get();
    if (!snapshot.exists) throw StateError('This fixed expense is gone.');
    final current = FixedExpense.fromFirestore(snapshot);

    final covered = current.openDues(count);
    if (covered.isEmpty) {
      throw StateError('There is no payment left to pay ahead.');
    }
    final each = amount ?? current.amount;
    final paid = _dateOnly(paidOn);

    final batch = _firestore.batch();
    if (covered.length == 1) {
      batch.set(
        _expenses.doc(paymentId(current.id, covered.first)),
        <String, dynamic>{
          ..._paymentData(current, covered.first),
          'dateTime': Timestamp.fromDate(paid),
          'price': each,
        },
      );
    } else {
      final id = 'fxp_${current.id}_${_stamp(paid)}_${covered.length}';
      batch.set(_expenses.doc(id), <String, dynamic>{
        ..._paymentData(current, covered.first),
        'dateTime': Timestamp.fromDate(paid),
        'itemName': '${current.name} (${covered.length} payments)',
        'price': each * covered.length,
        'note':
            'Paid ahead: ${_label(covered.first)} to ${_label(covered.last)}',
      });
    }
    batch.update(_fixedExpenses.doc(current.id), <String, dynamic>{
      'recordedThrough': Timestamp.fromDate(covered.last),
    });
    await batch.commit();
    return covered;
  }

  /// Records an instalment that was already paid before the fixed expense was
  /// added, on the day it was paid. It sits before the fixed expense's first
  /// due date, so the fixed expense never records it again.
  Future<void> recordPaidPart({
    required FixedExpense fixed,
    required int number,
    required int total,
    required double amount,
    required DateTime paidOn,
  }) {
    final paid = _dateOnly(paidOn);
    return _expenses.doc('fxp_${fixed.id}_${_stamp(paid)}_part$number').set(
      <String, dynamic>{
        ..._paymentData(fixed, paid),
        'itemName': '${fixed.name} ($number/$total)',
        'price': amount,
      },
    );
  }

  static String _stamp(DateTime day) =>
      '${day.year}${day.month.toString().padLeft(2, '0')}'
      '${day.day.toString().padLeft(2, '0')}';

  static String _label(DateTime day) =>
      '${day.day.toString().padLeft(2, '0')}/'
      '${day.month.toString().padLeft(2, '0')}/${day.year}';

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
