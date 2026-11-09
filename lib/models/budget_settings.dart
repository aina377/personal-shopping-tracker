import 'package:cloud_firestore/cloud_firestore.dart';

import 'budget.dart';

/// Stores the one budget currently selected by a student.
///
/// Historical weekly and monthly budget records may coexist. The active budget
/// ID removes the former "most recently updated" selection rule.
class BudgetSettings {
  const BudgetSettings({
    required this.activeBudgetId,
    required this.activePeriod,
    required this.updatedAt,
  });

  final String activeBudgetId;
  final BudgetPeriod activePeriod;
  final DateTime updatedAt;

  factory BudgetSettings.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};
    final value = data['updatedAt'];

    return BudgetSettings(
      activeBudgetId: data['activeBudgetId']?.toString() ?? '',
      activePeriod: BudgetPeriod.fromStorageValue(data['activePeriod']),
      updatedAt: value is Timestamp
          ? value.toDate()
          : value is DateTime
          ? value
          : DateTime(1970),
    );
  }
}
