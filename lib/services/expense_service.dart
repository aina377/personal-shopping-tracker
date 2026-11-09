import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/expense.dart';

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

  Stream<List<Expense>> watchStudentExpenses(String studentId) {
    return _firestore
        .collection('expenses')
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map((snapshot) {
          final expenses = snapshot.docs.map(Expense.fromFirestore).toList()
            ..sort((first, second) => second.dateTime.compareTo(first.dateTime));
          return expenses;
        });
  }

  Future<void> deleteExpense(String expenseId) {
    return _firestore.collection('expenses').doc(expenseId).delete();
  }
}
