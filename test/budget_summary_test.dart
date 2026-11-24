import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/services/budget_summary.dart';
import 'package:personal_shopping_tracker/utils/expense_format.dart';

void main() {
  group('BudgetSummary', () {
    test('below the warning threshold is Safe', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 50);

      expect(summary.status, SpendingStatus.safe);
      expect(summary.remaining, 50);
      expect(summary.percentUsed, 50);
      expect(summary.roundedPercentUsed, 50);
      expect(summary.progress, 0.5);
      expect(summary.isOverBudget, isFalse);
      expect(summary.statusColor, spendingStatusColor(SpendingStatus.safe));
    });

    test('in the warning band is Warning', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 85);

      expect(summary.status, SpendingStatus.warning);
      expect(summary.remaining, 15);
      expect(summary.roundedPercentUsed, 85);
      expect(summary.statusColor, spendingStatusColor(SpendingStatus.warning));
    });

    test('exactly at the budget is still Warning, not Exceeded', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 100);

      expect(summary.status, SpendingStatus.warning);
      expect(summary.remaining, 0);
      expect(summary.percentUsed, 100);
      expect(summary.progress, 1);
      expect(summary.isOverBudget, isFalse);
    });

    test('exceeded keeps the real percentage and a negative remaining', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 115);

      expect(summary.status, SpendingStatus.exceeded);
      expect(summary.percentUsed, closeTo(115, 0.0001));
      expect(summary.roundedPercentUsed, 115);
      expect(summary.remaining, closeTo(-15, 0.0001));
      expect(summary.isOverBudget, isTrue);
      // The bar is clamped, the number is not.
      expect(summary.progress, 1);
      expect(summary.statusColor, spendingStatusColor(SpendingStatus.exceeded));
    });

    test('of() counts only expenses inside the budget period', () {
      final budget = _budget(amount: 100);
      final summary = BudgetSummary.of(budget, <Expense>[
        _expense(price: 30, date: DateTime(2026, 11, 16, 9)),
        // Untimed expense stored at midnight on the last day still counts.
        _expense(price: 20, date: DateTime(2026, 11, 22), hasTime: false),
        // Outside the week.
        _expense(price: 99, date: DateTime(2026, 11, 23, 0, 1)),
      ]);

      expect(summary.totalSpent, 50);
      expect(summary.status, SpendingStatus.safe);
    });
  });

  group('budgetDaysLeftLabel', () {
    final budget = _budget(amount: 100);

    test('counts the whole days left', () {
      expect(
        budgetDaysLeftLabel(budget, DateTime(2026, 11, 19, 23)),
        '3 days left',
      );
      expect(budgetDaysLeftLabel(budget, DateTime(2026, 11, 21)), '1 day left');
    });

    test('reports the last day and a finished period', () {
      expect(
        budgetDaysLeftLabel(budget, DateTime(2026, 11, 22, 8)),
        'Ends today',
      );
      expect(
        budgetDaysLeftLabel(budget, DateTime(2026, 11, 23)),
        'Period ended',
      );
    });
  });

  group('status message', () {
    test('Safe is a friendly sentence with the real figures', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 40);
      expect(
        summary.statusMessage(BudgetPeriod.weekly),
        'You are on track. You have used 40% of your weekly budget '
        '(RM40.00 of RM100.00).',
      );
    });

    test('Warning uses the real percentage and amounts', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 92);
      expect(
        summary.statusMessage(BudgetPeriod.weekly),
        'You have used 92% of your weekly budget (RM92.00 of RM100.00).',
      );
    });

    test('Exceeded states the amount over and the real percentage', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 115);
      expect(
        summary.statusMessage(BudgetPeriod.weekly),
        'You have exceeded your weekly budget by RM15.00 (115% used).',
      );
    });

    test('the monthly period label is used', () {
      const summary = BudgetSummary(budgetAmount: 500, totalSpent: 410);
      expect(
        summary.statusMessage(BudgetPeriod.monthly),
        'You have used 82% of your monthly budget (RM410.00 of RM500.00).',
      );
    });

    test('amounts with decimals keep two decimal places', () {
      const safe = BudgetSummary(budgetAmount: 99.9, totalSpent: 33.333);
      expect(
        safe.statusMessage(BudgetPeriod.monthly),
        'You are on track. You have used 33% of your monthly budget '
        '(RM33.33 of RM99.90).',
      );

      const over = BudgetSummary(budgetAmount: 80, totalSpent: 112.5);
      expect(
        over.statusMessage(BudgetPeriod.weekly),
        'You have exceeded your weekly budget by RM32.50 (141% used).',
      );
    });

    test('exactly at the budget is Warning, 100% used', () {
      const summary = BudgetSummary(budgetAmount: 100, totalSpent: 100);
      expect(
        summary.statusMessage(BudgetPeriod.weekly),
        'You have used 100% of your weekly budget (RM100.00 of RM100.00).',
      );
    });
  });

  group('12-hour time format', () {
    test('shows AM and PM without a leading zero on the hour', () {
      expect(formatClock12(19, 23), '7:23 PM');
      expect(formatClock12(9, 5), '9:05 AM');
    });

    test('midnight and noon read 12', () {
      expect(formatClock12(0, 0), '12:00 AM');
      expect(formatClock12(0, 5), '12:05 AM');
      expect(formatClock12(12, 0), '12:00 PM');
      expect(formatClock12(23, 59), '11:59 PM');
    });
  });

  group('Expense ordering', () {
    test('same day without a time is ordered by save time, newest first', () {
      final older = _expense(
        id: 'a',
        price: 1,
        date: DateTime(2026, 11, 18),
        hasTime: false,
        createdAt: DateTime(2026, 11, 18, 9),
      );
      final newer = _expense(
        id: 'b',
        price: 1,
        date: DateTime(2026, 11, 18),
        hasTime: false,
        createdAt: DateTime(2026, 11, 18, 21),
      );
      final timed = _expense(
        id: 'c',
        price: 1,
        date: DateTime(2026, 11, 18, 12),
        createdAt: DateTime(2026, 11, 18, 12),
      );

      final sorted = [older, timed, newer]..sort(Expense.compareNewestFirst);
      expect(sorted.map((e) => e.id), ['c', 'b', 'a']);
    });
  });
}

/// Monday 16 to Sunday 22 November 2026.
Budget _budget({required double amount}) {
  return Budget(
    id: 'budget',
    studentId: 'student',
    amount: amount,
    period: BudgetPeriod.weekly,
    startDate: DateTime(2026, 11, 16),
    endDate: DateTime(2026, 11, 22),
    createdAt: DateTime(2026, 11, 16),
    updatedAt: DateTime(2026, 11, 16),
  );
}

Expense _expense({
  required double price,
  required DateTime date,
  String id = 'expense',
  bool hasTime = true,
  DateTime? createdAt,
}) {
  return Expense(
    id: id,
    studentId: 'student',
    itemName: 'Item',
    price: price,
    quantity: 1,
    categoryId: 'food-beverages',
    categoryName: 'Food & Beverages',
    dateTime: date,
    hasTime: hasTime,
    source: ExpenseSource.manual,
    note: '',
    receiptImageUrl: null,
    createdAt: createdAt ?? date,
    updatedAt: createdAt ?? date,
  );
}
