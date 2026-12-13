import 'package:cloud_firestore/cloud_firestore.dart';

enum BudgetPeriod {
  weekly,
  monthly;

  String get storageValue => name;

  String get label => switch (this) {
    BudgetPeriod.weekly => 'Weekly',
    BudgetPeriod.monthly => 'Monthly',
  };

  static BudgetPeriod fromStorageValue(Object? value) {
    return value == BudgetPeriod.weekly.storageValue
        ? BudgetPeriod.weekly
        : BudgetPeriod.monthly;
  }
}

/// The three documented spending levels (SRS UCD015 notes, SDD 5.5.2.6).
///
/// Keeping the thresholds in one place guarantees the dashboard, the budget
/// page and the pre-purchase check never disagree about a student's status.
enum SpendingStatus {
  safe('Safe'),
  warning('Warning'),
  exceeded('Exceeded');

  const SpendingStatus(this.label);

  final String label;

  /// Share of the budget at which Warning starts (80%). Read by the status
  /// explanation shown to students, so the wording never drifts from the rule.
  static const double warningRatio = 0.8;

  /// Warning is reached at 80% of the budget, Exceeded above 100%.
  static SpendingStatus evaluate({
    required double totalSpending,
    required double budgetAmount,
  }) {
    if (totalSpending > budgetAmount) return SpendingStatus.exceeded;
    if (budgetAmount <= 0) return SpendingStatus.safe;
    if (totalSpending / budgetAmount >= warningRatio) {
      return SpendingStatus.warning;
    }
    return SpendingStatus.safe;
  }

  static SpendingStatus fromStorageValue(Object? value) {
    final text = value?.toString();
    for (final status in SpendingStatus.values) {
      if (status.label == text) return status;
    }
    return SpendingStatus.safe;
  }
}

class BudgetRange {
  const BudgetRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  factory BudgetRange.forPeriod(BudgetPeriod period, DateTime date) {
    final day = _dateOnly(date);

    if (period == BudgetPeriod.weekly) {
      final start = day.subtract(Duration(days: day.weekday - DateTime.monday));
      return BudgetRange(start: start, end: start.add(const Duration(days: 6)));
    }

    return BudgetRange(
      start: DateTime(day.year, day.month),
      end: DateTime(day.year, day.month + 1).subtract(const Duration(days: 1)),
    );
  }

  /// The period [offset] steps away from [from]: 0 is the period containing
  /// [from], -1 the one before it, and so on.
  ///
  /// Month arithmetic is done on the first of the month so stepping back from
  /// the 31st never slips into the wrong month, and so January steps back into
  /// December of the previous year.
  factory BudgetRange.forPeriodOffset(
    BudgetPeriod period,
    int offset, {
    DateTime? from,
  }) {
    final reference = from ?? DateTime.now();

    if (period == BudgetPeriod.weekly) {
      return BudgetRange.forPeriod(
        period,
        reference.add(Duration(days: 7 * offset)),
      );
    }

    return BudgetRange.forPeriod(
      period,
      DateTime(reference.year, reference.month + offset),
    );
  }

  bool contains(DateTime date) {
    final day = _dateOnly(date);
    return !day.isBefore(_dateOnly(start)) && !day.isAfter(_dateOnly(end));
  }

  static DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }
}

class Budget {
  const Budget({
    required this.id,
    required this.studentId,
    required this.amount,
    required this.period,
    required this.startDate,
    required this.endDate,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String studentId;
  final double amount;
  final BudgetPeriod period;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  BudgetRange get range => BudgetRange(start: startDate, end: endDate);

  bool isActiveOn(DateTime date) => range.contains(date);

  factory Budget.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return Budget(
      id: document.id,
      studentId: data['studentId']?.toString() ?? '',
      amount: _asDouble(data['amount']),
      period: BudgetPeriod.fromStorageValue(data['period']),
      startDate: _asDate(data['startDate']),
      endDate: _asDate(data['endDate']),
      createdAt: _asDate(data['createdAt']),
      updatedAt: _asDate(data['updatedAt']),
    );
  }

  static Budget? activeBudgetFor(
    Iterable<Budget> budgets,
    DateTime date, {
    String? activeBudgetId,
  }) {
    final active = budgets.where((budget) => budget.isActiveOn(date)).toList();

    if (activeBudgetId != null && activeBudgetId.isNotEmpty) {
      for (final budget in active) {
        if (budget.id == activeBudgetId) return budget;
      }
      return null;
    }

    // A legacy account with exactly one current target remains readable before
    // it selects an explicit active budget. Ambiguous data is not selected by
    // update time because that is not an approved business rule.
    return active.length == 1 ? active.single : null;
  }

  /// The [period] budget that covers the report [range], whether or not it is
  /// the one shown on the dashboard. The dashboard choice only settles a tie.
  static Budget? budgetForRange(
    Iterable<Budget> budgets,
    BudgetPeriod period,
    BudgetRange range, {
    String? activeBudgetId,
  }) {
    final matching = budgets
        .where((b) => b.period == period && b.isActiveOn(range.start))
        .toList();

    for (final budget in matching) {
      if (budget.id == activeBudgetId) return budget;
    }
    return matching.length == 1 ? matching.single : null;
  }

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value.toLocal();
    if (value is String) {
      return DateTime.tryParse(value)?.toLocal() ?? DateTime(1970);
    }
    return DateTime(1970);
  }
}
