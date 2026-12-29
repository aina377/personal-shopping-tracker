import '../models/budget.dart';
import '../models/fixed_expense.dart';

/// One line of the explanation of a minimum budget, for example
/// "Weekly budget RM 80.00 x 5 weeks".
class MinimumLine {
  const MinimumLine(this.label, this.amount);

  final String label;
  final double amount;
}

/// The least a budget may be, and why.
class BudgetMinimum {
  const BudgetMinimum({
    required this.period,
    required this.amount,
    required this.lines,
  });

  final BudgetPeriod period;
  final double amount;
  final List<MinimumLine> lines;

  /// False when nothing forces a minimum, so any amount above RM 0 is fine.
  bool get applies => amount > 0;
}

/// A budget that is now lower than its minimum.
class BudgetShortfall {
  const BudgetShortfall({required this.budget, required this.minimum});

  final Budget budget;
  final BudgetMinimum minimum;
}

/// The rules a budget must follow:
///
/// * A weekly budget cannot be lower than the fixed expenses paid every week.
/// * A monthly budget cannot be lower than the weekly budget times the number
///   of weeks in that month, plus the fixed expenses paid once a month. Without
///   a weekly budget, the fixed expenses paid every week are counted for each
///   payment that falls in the month instead.
class BudgetRules {
  const BudgetRules._();

  /// The quick amounts offered in the budget form: four, none of them below
  /// [minimum].
  ///
  /// With no minimum these are the usual amounts. With one, the first is the
  /// minimum itself, then the usual amounts above it, then round amounts above
  /// those until there are four, so a student can pick the lowest allowed
  /// budget or something higher in one tap and never sees one that would be
  /// refused.
  static List<double> suggestedAmounts(
    BudgetPeriod period,
    BudgetMinimum minimum,
  ) {
    final usual = period == BudgetPeriod.weekly
        ? const [50.0, 100.0, 150.0, 200.0]
        : const [200.0, 300.0, 500.0, 800.0];
    if (!minimum.applies) return usual;

    // The step used to fill up the list once the usual amounts run out.
    final step = period == BudgetPeriod.weekly ? 50.0 : 100.0;
    final amounts = <double>[
      minimum.amount,
      ...usual.where((amount) => amount > minimum.amount),
    ];
    while (amounts.length < usual.length) {
      amounts.add((amounts.last ~/ step + 1) * step);
    }
    return amounts.take(usual.length).toList();
  }

  /// The number of weeks a calendar month spans.
  ///
  /// Counted as the rows of the month in a calendar whose week starts on
  /// Monday, like the one in the phone and the app's own weeks. A week that
  /// overlaps two months is counted in both, so the whole weekly budget is
  /// covered in each month's minimum. This is the only place that decides it.
  static int weeksInMonth(int year, int month) {
    final firstDayOffset = DateTime(year, month).weekday - DateTime.monday;
    final days = DateTime(year, month + 1, 0).day;
    return ((firstDayOffset + days) / 7).ceil();
  }

  /// The minimum of the weekly budget for the week containing [now].
  static BudgetMinimum weeklyMinimum({
    required Iterable<FixedExpense> fixedExpenses,
    required DateTime now,
  }) {
    final week = BudgetRange.forPeriod(BudgetPeriod.weekly, now);
    final lines = <MinimumLine>[];

    for (final fixed in fixedExpenses) {
      if (fixed.frequency != FixedFrequency.weekly) continue;
      if (fixed.dueCountBetween(week.start, week.end) == 0) continue;
      lines.add(MinimumLine(fixed.name, fixed.amount));
    }

    return BudgetMinimum(
      period: BudgetPeriod.weekly,
      amount: _sum(lines),
      lines: lines,
    );
  }

  /// The minimum of the monthly budget for the month containing [now].
  /// [weeklyBudget] is the amount of this week's weekly budget, if there is
  /// one.
  static BudgetMinimum monthlyMinimum({
    required Iterable<FixedExpense> fixedExpenses,
    required DateTime now,
    double? weeklyBudget,
  }) {
    final month = BudgetRange.forPeriod(BudgetPeriod.monthly, now);
    final lines = <MinimumLine>[];

    if (weeklyBudget != null && weeklyBudget > 0) {
      final weeks = weeksInMonth(now.year, now.month);
      lines.add(
        MinimumLine(
          'Weekly budget RM ${weeklyBudget.toStringAsFixed(2)} x $weeks weeks',
          _round(weeklyBudget * weeks),
        ),
      );
    }

    for (final fixed in fixedExpenses) {
      final payments = fixed.dueCountBetween(month.start, month.end);
      if (payments == 0) continue;

      if (fixed.frequency == FixedFrequency.monthly) {
        lines.add(MinimumLine(fixed.name, fixed.amount));
      } else if (weeklyBudget == null || weeklyBudget <= 0) {
        // The weekly budget already holds the weekly commitments.
        lines.add(
          MinimumLine(
            '${fixed.name} x $payments weeks',
            _round(fixed.amount * payments),
          ),
        );
      }
    }

    return BudgetMinimum(
      period: BudgetPeriod.monthly,
      amount: _sum(lines),
      lines: lines,
    );
  }

  /// The current budgets that are lower than their minimum, weekly first.
  ///
  /// The monthly minimum is worked out with the weekly budget as it will be
  /// once raised, so raising both in this order always satisfies both.
  static List<BudgetShortfall> shortfalls({
    required Iterable<Budget> budgets,
    required Iterable<FixedExpense> fixedExpenses,
    required DateTime now,
    String? activeBudgetId,
  }) {
    final result = <BudgetShortfall>[];

    Budget? current(BudgetPeriod period) => Budget.budgetForRange(
      budgets,
      period,
      BudgetRange.forPeriod(period, now),
      activeBudgetId: activeBudgetId,
    );

    final weekly = current(BudgetPeriod.weekly);
    double? weeklyAmount = weekly?.amount;

    if (weekly != null) {
      final minimum = weeklyMinimum(fixedExpenses: fixedExpenses, now: now);
      if (weekly.amount < minimum.amount) {
        result.add(BudgetShortfall(budget: weekly, minimum: minimum));
        weeklyAmount = minimum.amount;
      }
    }

    final monthly = current(BudgetPeriod.monthly);
    if (monthly != null) {
      final minimum = monthlyMinimum(
        fixedExpenses: fixedExpenses,
        now: now,
        weeklyBudget: weeklyAmount,
      );
      if (monthly.amount < minimum.amount) {
        result.add(BudgetShortfall(budget: monthly, minimum: minimum));
      }
    }

    return result;
  }

  static double _sum(Iterable<MinimumLine> lines) =>
      _round(lines.fold<double>(0, (total, line) => total + line.amount));

  /// Whole sen, so 3 x RM 33.33 never shows as RM 99.99000000000001.
  static double _round(double value) => (value * 100).round() / 100;
}
