import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/expense.dart';
import '../models/fixed_expense.dart';
import '../theme/app_theme.dart';

/// Shared budget figures for one budget period (SDD 5.5.2.6).
///
/// The dashboard, the Budget page, the budget alert and Check Purchase Budget
/// all build their numbers from this one class, so they can never disagree.
/// The Safe / Warning / Exceeded thresholds themselves stay in
/// [SpendingStatus.evaluate].
class BudgetSummary {
  const BudgetSummary({required this.budgetAmount, required this.totalSpent});

  /// Spending recorded inside [budget]'s period, compared with its amount.
  ///
  /// Expenses are matched by purchase day only, so an expense without a
  /// recorded time still counts on the right day. A monthly fixed expense is
  /// left out of a weekly budget.
  factory BudgetSummary.of(Budget budget, Iterable<Expense> expenses) {
    return BudgetSummary(
      budgetAmount: budget.amount,
      totalSpent: Expense.totalOf(expensesInPeriod(budget, expenses)),
    );
  }

  final double budgetAmount;
  final double totalSpent;

  /// Negative when the budget is exceeded.
  double get remaining => budgetAmount - totalSpent;

  bool get isOverBudget => remaining < 0;

  /// Share of the budget used, as a percentage. Not clamped, so it reads 115
  /// when spending is 15% over the budget. A zero budget (never allowed by the
  /// budget form) reads 0 with no spending and 100 with any spending, so the
  /// value is never infinite.
  double get percentUsed {
    if (budgetAmount <= 0) return totalSpent > 0 ? 100 : 0;
    return totalSpent / budgetAmount * 100;
  }

  /// [percentUsed] as a whole number for display, for example "85% used".
  int get roundedPercentUsed => percentUsed.round();

  /// Progress bar value, clamped to the 0..1 range a bar can draw.
  double get progress => (percentUsed / 100).clamp(0.0, 1.0);

  SpendingStatus get status => SpendingStatus.evaluate(
    totalSpending: totalSpent,
    budgetAmount: budgetAmount,
  );

  Color get statusColor => spendingStatusColor(status);

  /// One sentence about this budget, built from the real figures. The
  /// dashboard banner, the stored Warning / Exceeded notification and the
  /// device push all use this method, so their wording and numbers always
  /// match. For example:
  ///
  /// * Safe: "You are on track. You have used 40% of your weekly budget
  ///   (RM40.00 of RM100.00)." (dashboard only; Safe never notifies)
  /// * Warning: "You have used 92% of your weekly budget (RM92.00 of
  ///   RM100.00)."
  /// * Exceeded: "You have exceeded your weekly budget by RM15.00 (115%
  ///   used)."
  String statusMessage(BudgetPeriod period) {
    final periodName = period.label.toLowerCase();
    final percent = roundedPercentUsed;
    return switch (status) {
      SpendingStatus.safe =>
        'You are on track. You have used $percent% of your $periodName '
            'budget (${_amount(totalSpent)} of ${_amount(budgetAmount)}).',
      SpendingStatus.warning =>
        'You have used $percent% of your $periodName budget '
            '(${_amount(totalSpent)} of ${_amount(budgetAmount)}).',
      SpendingStatus.exceeded =>
        'You have exceeded your $periodName budget by '
            '${_amount(-remaining)} ($percent% used).',
    };
  }

  static String _amount(double value) => 'RM${value.toStringAsFixed(2)}';

  static Iterable<Expense> expensesInPeriod(
    Budget budget,
    Iterable<Expense> expenses,
  ) {
    return expenses.where((expense) {
      if (!budget.isActiveOn(expense.purchaseDay)) return false;

      // A weekly budget carries only the commitments paid every week. A
      // monthly one, such as rent, belongs to the monthly budget.
      return !(budget.period == BudgetPeriod.weekly &&
          expense.fixedFrequency == FixedFrequency.monthly);
    });
  }
}

/// One colour per status, used by every screen that shows a status. Lighter
/// in the dark appearance, where it is drawn on navy cards.
Color spendingStatusColor(SpendingStatus status) {
  final dark = AppColors.isDark;
  return switch (status) {
    SpendingStatus.safe => AppColors.safe,
    SpendingStatus.warning =>
      dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
    SpendingStatus.exceeded =>
      dark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
  };
}

/// The status in words about the budget, for the month-by-month chart:
/// "Within budget" is Safe, "Approaching budget" is Warning and "Over budget"
/// is Exceeded. The thresholds are the ones in [SpendingStatus.evaluate].
String spendingStatusBudgetLabel(SpendingStatus status) {
  return switch (status) {
    SpendingStatus.safe => 'Within budget',
    SpendingStatus.warning => 'Approaching budget',
    SpendingStatus.exceeded => 'Over budget',
  };
}

/// Two-colour gradient for each status, for rings, bars and icon tiles.
List<Color> spendingStatusGradient(SpendingStatus status) {
  return switch (status) {
    SpendingStatus.safe => const [Color(0xFF818CF8), Color(0xFF4F46E5)],
    SpendingStatus.warning => const [Color(0xFFFCD34D), Color(0xFFEA580C)],
    SpendingStatus.exceeded => const [Color(0xFFFB7185), Color(0xFFE11D48)],
  };
}

IconData spendingStatusIcon(SpendingStatus status) {
  return switch (status) {
    SpendingStatus.safe => Icons.verified_rounded,
    SpendingStatus.warning => Icons.warning_amber_rounded,
    SpendingStatus.exceeded => Icons.error_outline_rounded,
  };
}

/// Plain-English meaning of each status, built from the real threshold so the
/// explanation always matches [SpendingStatus.evaluate].
String spendingStatusExplanation(SpendingStatus status) {
  final warningPercent = (SpendingStatus.warningRatio * 100).round();
  return switch (status) {
    SpendingStatus.safe =>
      'You have used less than $warningPercent% of your budget. Your spending '
          'is within your budget and well below the limit.',
    SpendingStatus.warning =>
      'You have used $warningPercent% or more of your budget, up to the full '
          'amount. You are close to your budget limit.',
    SpendingStatus.exceeded =>
      'You have spent more than your budget amount (over 100%).',
  };
}

/// "3 days left", "Ends today", "Period ended" or "Starts on ..." for the
/// budget period, counted in whole calendar days.
String budgetDaysLeftLabel(Budget budget, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final start = DateTime(
    budget.startDate.year,
    budget.startDate.month,
    budget.startDate.day,
  );
  final end = DateTime(
    budget.endDate.year,
    budget.endDate.month,
    budget.endDate.day,
  );

  if (today.isAfter(end)) return 'Period ended';
  if (today.isBefore(start)) return 'Not started yet';

  // Counting with UTC dates avoids a daylight-saving hour turning 3 days into
  // 2.96 days on devices that use such a time zone.
  final daysLeft = DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  if (daysLeft == 0) return 'Ends today';
  return daysLeft == 1 ? '1 day left' : '$daysLeft days left';
}

/// Formats a ringgit amount, for example "RM 12.50".
String formatRinggit(double amount) => 'RM ${amount.toStringAsFixed(2)}';

/// Brighter gradient for each status, for rings drawn on the dark aurora.
List<Color> spendingStatusHeroGradient(SpendingStatus status) {
  return switch (status) {
    SpendingStatus.safe => const [AppColors.lilac, AppColors.spark],
    SpendingStatus.warning => const [Color(0xFFFDE68A), Color(0xFFF59E0B)],
    SpendingStatus.exceeded => const [Color(0xFFFDA4AF), Color(0xFFF43F5E)],
  };
}
