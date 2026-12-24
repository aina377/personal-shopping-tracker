import '../models/budget.dart';
import '../models/expense.dart';
import '../models/fixed_expense.dart';

/// Spending in one category for a report period.
class CategoryTotal {
  const CategoryTotal({
    required this.categoryName,
    required this.total,
    required this.count,
  });

  final String categoryName;
  final double total;
  final int count;

  /// Share of [reportTotal], 0 to 100.
  double percentOf(double reportTotal) {
    return reportTotal <= 0 ? 0 : total / reportTotal * 100;
  }
}

/// Spending in one day (weekly report) or one week (monthly report), used by
/// the trend chart.
class SpendingBucket {
  const SpendingBucket({
    required this.label,
    required this.start,
    required this.end,
    required this.total,
  });

  final String label;
  final DateTime start;
  final DateTime end;
  final double total;
}

/// UCD024 View Reports: the figures for one weekly or monthly period.
///
/// The Reports screen and the PDF / Excel export both read this object, so
/// the screen and the exported file always show the same numbers. Expenses
/// are matched by purchase day, so an expense without a recorded time is
/// counted on the right day.
class SpendingReport {
  const SpendingReport({
    required this.period,
    required this.range,
    required this.expenses,
    required this.categoryTotals,
    required this.buckets,
    required this.budgetAmount,
  });

  factory SpendingReport.build({
    required BudgetPeriod period,
    required BudgetRange range,
    required Iterable<Expense> allExpenses,
    double? budgetAmount,
  }) {
    final expenses =
        allExpenses
            .where((expense) => range.contains(expense.purchaseDay))
            .toList()
          ..sort(Expense.compareNewestFirst);

    final totals = <String, double>{};
    final counts = <String, int>{};
    for (final expense in expenses) {
      totals.update(
        expense.categoryName,
        (value) => value + expense.totalAmount,
        ifAbsent: () => expense.totalAmount,
      );
      counts.update(
        expense.categoryName,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
    }
    final categoryTotals =
        totals.entries
            .map(
              (entry) => CategoryTotal(
                categoryName: entry.key,
                total: entry.value,
                count: counts[entry.key] ?? 0,
              ),
            )
            .toList()
          ..sort((first, second) {
            final byTotal = second.total.compareTo(first.total);
            return byTotal != 0
                ? byTotal
                : first.categoryName.compareTo(second.categoryName);
          });

    return SpendingReport(
      period: period,
      range: range,
      expenses: List<Expense>.unmodifiable(expenses),
      categoryTotals: List<CategoryTotal>.unmodifiable(categoryTotals),
      buckets: List<SpendingBucket>.unmodifiable(
        _buckets(period, range, expenses),
      ),
      budgetAmount: budgetAmount,
    );
  }

  final BudgetPeriod period;
  final BudgetRange range;

  /// Newest first.
  final List<Expense> expenses;

  /// Highest total first.
  final List<CategoryTotal> categoryTotals;

  /// Days of the week (weekly) or weeks of the month (monthly).
  final List<SpendingBucket> buckets;

  /// The active budget amount, only when the report shows exactly that
  /// budget's period.
  final double? budgetAmount;

  double get total => Expense.totalOf(expenses);

  /// Monthly commitments such as rent belong to the monthly budget, so a
  /// weekly report leaves them out when it is compared with a budget. Nothing
  /// is left out of a monthly report.
  double get setAsideFromBudget => period == BudgetPeriod.weekly
      ? Expense.totalOf(
          expenses.where(
            (expense) => expense.fixedFrequency == FixedFrequency.monthly,
          ),
        )
      : 0;

  /// What counts against [budgetAmount].
  double get spentAgainstBudget => total - setAsideFromBudget;

  int get numberOfExpenses => expenses.length;

  /// Average spent per recorded expense.
  double get averagePerExpense =>
      expenses.isEmpty ? 0 : total / expenses.length;

  CategoryTotal? get highestCategory =>
      categoryTotals.isEmpty ? null : categoryTotals.first;

  bool get isEmpty => expenses.isEmpty;

  static List<SpendingBucket> _buckets(
    BudgetPeriod period,
    BudgetRange range,
    List<Expense> expenses,
  ) {
    final start = DateTime(
      range.start.year,
      range.start.month,
      range.start.day,
    );
    final end = DateTime(range.end.year, range.end.month, range.end.day);

    final buckets = <SpendingBucket>[];
    if (period == BudgetPeriod.weekly) {
      const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      for (var offset = 0; offset < 7; offset++) {
        final day = DateTime(start.year, start.month, start.day + offset);
        if (day.isAfter(end)) break;
        buckets.add(
          SpendingBucket(
            label: names[day.weekday - 1],
            start: day,
            end: day,
            total: _totalBetween(expenses, day, day),
          ),
        );
      }
      return buckets;
    }

    // Monthly: weeks of seven days from the 1st (1-7, 8-14, ...), so every
    // bar covers the same number of days except the last.
    var weekStart = start;
    var number = 1;
    while (!weekStart.isAfter(end)) {
      var weekEnd = DateTime(
        weekStart.year,
        weekStart.month,
        weekStart.day + 6,
      );
      if (weekEnd.isAfter(end)) weekEnd = end;
      buckets.add(
        SpendingBucket(
          label: 'W$number',
          start: weekStart,
          end: weekEnd,
          total: _totalBetween(expenses, weekStart, weekEnd),
        ),
      );
      weekStart = DateTime(weekEnd.year, weekEnd.month, weekEnd.day + 1);
      number++;
    }
    return buckets;
  }

  static double _totalBetween(
    List<Expense> expenses,
    DateTime first,
    DateTime last,
  ) {
    return Expense.totalOf(
      expenses.where(
        (expense) =>
            !expense.purchaseDay.isBefore(first) &&
            !expense.purchaseDay.isAfter(last),
      ),
    );
  }
}
