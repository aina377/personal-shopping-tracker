import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/budget.dart';
import '../models/budget_settings.dart';

class BudgetService {
  BudgetService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Stream<List<Budget>> watchStudentBudgets(String studentId) {
    return _firestore
        .collection('budgets')
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map(Budget.fromFirestore).toList();
        });
  }

  Future<List<Budget>> fetchStudentBudgets(String studentId) async {
    final snapshot = await _firestore
        .collection('budgets')
        .where('studentId', isEqualTo: studentId)
        .get();
    return snapshot.docs.map(Budget.fromFirestore).toList();
  }

  Stream<BudgetSettings?> watchStudentBudgetSettings(String studentId) {
    return _firestore
        .collection('users')
        .doc(studentId)
        .collection('settings')
        .doc('budget')
        .snapshots()
        .map((snapshot) {
          return snapshot.exists
              ? BudgetSettings.fromFirestore(snapshot)
              : null;
        });
  }

  Future<BudgetSettings?> fetchStudentBudgetSettings(String studentId) async {
    final snapshot = await _firestore
        .collection('users')
        .doc(studentId)
        .collection('settings')
        .doc('budget')
        .get();
    return snapshot.exists ? BudgetSettings.fromFirestore(snapshot) : null;
  }

  Future<void> saveCurrentPeriodBudget({
    required String studentId,
    required double amount,
    required BudgetPeriod period,
    Budget? existingBudget,

    /// False when the app raises a budget by itself, so the budget the
    /// dashboard follows does not change behind the student's back.
    bool makeActive = true,
  }) async {
    final now = DateTime.now();
    final range = BudgetRange.forPeriod(period, now);
    final budgetReference = existingBudget == null
        ? _firestore.collection('budgets').doc()
        : _firestore.collection('budgets').doc(existingBudget.id);
    final settingsReference = _firestore
        .collection('users')
        .doc(studentId)
        .collection('settings')
        .doc('budget');
    final data = <String, dynamic>{
      'studentId': studentId,
      'amount': amount,
      'period': period.storageValue,
      'startDate': Timestamp.fromDate(range.start),
      'endDate': Timestamp.fromDate(range.end),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final batch = _firestore.batch();

    if (existingBudget == null) {
      data['createdAt'] = FieldValue.serverTimestamp();
      batch.set(budgetReference, data);
    } else {
      batch.update(budgetReference, data);
    }

    if (makeActive) {
      batch.set(settingsReference, <String, dynamic>{
        'activeBudgetId': budgetReference.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  /// Chooses which budget the dashboard, reports, shopping list check and
  /// budget alerts follow. Only the selection changes; no budget is edited.
  Future<void> setActiveBudget(Budget budget) {
    return _firestore
        .collection('users')
        .doc(budget.studentId)
        .collection('settings')
        .doc('budget')
        .set(<String, dynamic>{
          'activeBudgetId': budget.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
  }

  Future<void> deleteBudget(Budget budget, {BudgetSettings? settings}) async {
    final batch = _firestore.batch();
    batch.delete(_firestore.collection('budgets').doc(budget.id));

    if (settings?.activeBudgetId == budget.id) {
      batch.delete(
        _firestore
            .collection('users')
            .doc(budget.studentId)
            .collection('settings')
            .doc('budget'),
      );
    }

    await batch.commit();
  }
}
