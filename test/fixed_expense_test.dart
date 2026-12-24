import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/fixed_expense.dart';
import 'package:personal_shopping_tracker/services/budget_rules.dart';
import 'package:personal_shopping_tracker/services/budget_summary.dart';
import 'package:personal_shopping_tracker/services/fixed_expense_service.dart';
import 'package:personal_shopping_tracker/services/spending_report.dart';

FixedExpense fixed({
  String id = 'f1',
  String name = 'Rent',
  double amount = 100,
  FixedFrequency frequency = FixedFrequency.monthly,
  required DateTime start,
  required DateTime end,
  DateTime? recordedThrough,
}) {
  return FixedExpense(
    id: id,
    studentId: 'student',
    name: name,
    categoryId: 'cat',
    categoryName: 'Housing',
    amount: amount,
    frequency: frequency,
    startDate: start,
    endDate: end,
    recordedThrough: recordedThrough,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

Budget budget(BudgetPeriod period, double amount, DateTime day) {
  final range = BudgetRange.forPeriod(period, day);
  return Budget(
    id: period.name,
    studentId: 'student',
    amount: amount,
    period: period,
    startDate: range.start,
    endDate: range.end,
    createdAt: day,
    updatedAt: day,
  );
}

void main() {
  group('weeks in a month (calendar rows, Monday first)', () {
    test('matches the calendar for every month of 2026', () {
      final weeks = [
        for (var month = 1; month <= 12; month++)
          BudgetRules.weeksInMonth(2026, month),
      ];
      expect(weeks, [5, 5, 6, 5, 5, 5, 5, 6, 5, 5, 6, 5]);
    });

    test('February 2027 is exactly four weeks', () {
      expect(BudgetRules.weeksInMonth(2027, 2), 4);
    });

    test('a week shared by two months counts in both', () {
      // 28 Dec 2026 - 3 Jan 2027 is in December's last row and January's first.
      expect(BudgetRules.weeksInMonth(2026, 12), 5);
      expect(BudgetRules.weeksInMonth(2027, 1), 5);
    });

    test('a leap February can need five rows', () {
      expect(BudgetRules.weeksInMonth(2024, 2), 5);
    });
  });

  group('due dates', () {
    test('weekly payments fall every seven days and include the end day', () {
      final laundry = fixed(
        frequency: FixedFrequency.weekly,
        start: DateTime(2027, 1, 4),
        end: DateTime(2027, 1, 25),
      );
      expect(laundry.dueDatesBetween(DateTime(2027), DateTime(2027, 12, 31)), [
        DateTime(2027, 1, 4),
        DateTime(2027, 1, 11),
        DateTime(2027, 1, 18),
        DateTime(2027, 1, 25),
      ]);
    });

    test('monthly payments on the 31st use the last day of short months', () {
      final rent = fixed(
        start: DateTime(2027, 1, 31),
        end: DateTime(2027, 5, 31),
      );
      expect(rent.dueDatesBetween(DateTime(2027), DateTime(2027, 12, 31)), [
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 31),
        DateTime(2027, 4, 30),
        DateTime(2027, 5, 31),
      ]);
    });

    test('monthly payments roll into the next year', () {
      final phone = fixed(
        start: DateTime(2026, 11, 15),
        end: DateTime(2027, 2, 15),
      );
      expect(phone.dueDatesBetween(DateTime(2026), DateTime(2028)), [
        DateTime(2026, 11, 15),
        DateTime(2026, 12, 15),
        DateTime(2027, 1, 15),
        DateTime(2027, 2, 15),
      ]);
    });

    test('nothing is due after the end date', () {
      final rent = fixed(
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 3, 20),
      );
      expect(
        rent.dueDatesBetween(DateTime(2027, 4), DateTime(2027, 12)),
        isEmpty,
      );
      expect(rent.nextDueOnOrAfter(DateTime(2027, 3, 2)), isNull);
      expect(rent.nextDueOnOrAfter(DateTime(2027, 2, 2)), DateTime(2027, 3, 1));
      expect(rent.isFinishedOn(DateTime(2027, 3, 20)), isFalse);
      expect(rent.isFinishedOn(DateTime(2027, 3, 21)), isTrue);
    });

    test('a payment has the same document id every time', () {
      expect(
        FixedExpenseService.paymentId('abc', DateTime(2027, 2, 3)),
        'fx_abc_20270203',
      );
    });
  });

  group('minimum weekly budget', () {
    final now = DateTime(2027, 2, 10);

    test('is the total of the fixed expenses paid every week', () {
      final minimum = BudgetRules.weeklyMinimum(
        now: now,
        fixedExpenses: [
          fixed(
            id: 'a',
            name: 'Laundry',
            amount: 3,
            frequency: FixedFrequency.weekly,
            start: DateTime(2027, 1, 4),
            end: DateTime(2027, 12, 27),
          ),
          fixed(
            id: 'b',
            name: 'Van',
            amount: 25,
            frequency: FixedFrequency.weekly,
            start: DateTime(2027, 1, 5),
            end: DateTime(2027, 12, 28),
          ),
          fixed(
            id: 'c',
            name: 'Rent',
            amount: 133.33,
            start: DateTime(2027, 1, 1),
            end: DateTime(2027, 12, 1),
          ),
        ],
      );
      expect(minimum.amount, 28);
      expect(minimum.lines.map((line) => line.label), ['Laundry', 'Van']);
    });

    test('ignores a weekly expense that has ended', () {
      final minimum = BudgetRules.weeklyMinimum(
        now: now,
        fixedExpenses: [
          fixed(
            amount: 3,
            frequency: FixedFrequency.weekly,
            start: DateTime(2027, 1, 4),
            end: DateTime(2027, 1, 25),
          ),
        ],
      );
      expect(minimum.applies, isFalse);
    });
  });

  group('minimum monthly budget', () {
    final now = DateTime(2027, 2, 10);
    final monthly = [
      fixed(
        id: '1',
        name: 'SPayLater',
        amount: 100,
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 12, 1),
      ),
      fixed(
        id: '2',
        name: 'TikTok PayLater',
        amount: 9.80,
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 12, 1),
      ),
      fixed(
        id: '3',
        name: 'TikTok PayLater 2',
        amount: 8.70,
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 12, 1),
      ),
      fixed(
        id: '4',
        name: 'Rent',
        amount: 133.33,
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 12, 1),
      ),
      fixed(
        id: '5',
        name: 'Phone',
        amount: 60.50,
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 12, 1),
      ),
      fixed(
        id: '6',
        name: 'Internet',
        amount: 30,
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 12, 1),
      ),
    ];
    final laundry = fixed(
      id: '7',
      name: 'Laundry',
      amount: 100,
      frequency: FixedFrequency.weekly,
      start: DateTime(2027, 1, 4),
      end: DateTime(2027, 12, 27),
    );

    test('with no fixed expense and no weekly budget nothing is forced', () {
      expect(
        BudgetRules.monthlyMinimum(fixedExpenses: const [], now: now).applies,
        isFalse,
      );
    });

    test('is the weekly budget times the weeks of the month', () {
      final minimum = BudgetRules.monthlyMinimum(
        fixedExpenses: const [],
        now: now,
        weeklyBudget: 80,
      );
      expect(minimum.amount, 320);
      expect(minimum.lines.single.label, 'Weekly budget RM 80.00 x 4 weeks');
    });

    test('adds the monthly fixed expenses to the weekly budget', () {
      final minimum = BudgetRules.monthlyMinimum(
        fixedExpenses: [...monthly, laundry],
        now: now,
        weeklyBudget: 80,
      );
      // 80 x 4 weeks + 342.33. The weekly fixed expense sits inside the 80.
      expect(minimum.amount, 662.33);
    });

    test(
      'without a weekly budget counts every weekly payment of the month',
      () {
        final minimum = BudgetRules.monthlyMinimum(
          fixedExpenses: [...monthly, laundry],
          now: now,
        );
        // Mondays 1, 8, 15 and 22 February: 4 x 100 + 342.33.
        expect(minimum.amount, 742.33);
      },
    );

    test('a month with five weeks needs five weeks of the weekly budget', () {
      final march = DateTime(2027, 3, 10);
      expect(
        BudgetRules.monthlyMinimum(
          fixedExpenses: const [],
          now: march,
          weeklyBudget: 80,
        ).amount,
        400,
      );
    });

    test('a fixed expense that ends before the month is not counted', () {
      final ended = fixed(
        start: DateTime(2026, 6, 1),
        end: DateTime(2027, 1, 31),
      );
      expect(
        BudgetRules.monthlyMinimum(fixedExpenses: [ended], now: now).applies,
        isFalse,
      );
    });

    test(
      'whole sen: three payments of 33.33 are 99.99, not 99.99000000000001',
      () {
        final minimum = BudgetRules.monthlyMinimum(
          now: now,
          fixedExpenses: [
            fixed(
              amount: 33.33,
              frequency: FixedFrequency.weekly,
              start: DateTime(2027, 2, 1),
              end: DateTime(2027, 2, 15),
            ),
          ],
        );
        expect(minimum.amount, 99.99);
      },
    );
  });

  group('budgets that fall below a new minimum', () {
    final now = DateTime(2027, 2, 10);
    final fixedExpenses = [
      fixed(
        id: 'w',
        name: 'Laundry',
        amount: 100,
        frequency: FixedFrequency.weekly,
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 12, 27),
      ),
      fixed(
        id: 'm',
        name: 'Rent',
        amount: 150,
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 12, 1),
      ),
    ];

    test('lists the weekly budget first, then the monthly one', () {
      final result = BudgetRules.shortfalls(
        now: now,
        fixedExpenses: fixedExpenses,
        budgets: [
          budget(BudgetPeriod.weekly, 80, now),
          budget(BudgetPeriod.monthly, 300, now),
        ],
      );

      expect(result.map((item) => item.budget.period), [
        BudgetPeriod.weekly,
        BudgetPeriod.monthly,
      ]);
      expect(result[0].minimum.amount, 100);
      // The weekly budget counts as the raised RM 100: 100 x 4 + 150.
      expect(result[1].minimum.amount, 550);
    });

    test('reports nothing when both budgets are high enough', () {
      expect(
        BudgetRules.shortfalls(
          now: now,
          fixedExpenses: fixedExpenses,
          budgets: [
            budget(BudgetPeriod.weekly, 150, now),
            budget(BudgetPeriod.monthly, 800, now),
          ],
        ),
        isEmpty,
      );
    });
  });

  group('budget summary and fixed expenses', () {
    Expense payment(FixedFrequency frequency, DateTime day, double amount) {
      return Expense(
        id: '${frequency.name}-${day.day}',
        studentId: 'student',
        itemName: 'Fixed',
        price: amount,
        quantity: 1,
        categoryId: 'cat',
        categoryName: 'Housing',
        dateTime: day,
        hasTime: false,
        source: ExpenseSource.fixed,
        note: '',
        createdAt: day,
        updatedAt: day,
        fixedExpenseId: 'f',
        fixedFrequency: frequency,
      );
    }

    final day = DateTime(2027, 2, 10);
    final expenses = [
      payment(FixedFrequency.monthly, DateTime(2027, 2, 10), 133.33),
      payment(FixedFrequency.weekly, DateTime(2027, 2, 10), 3),
    ];

    test('a weekly budget leaves out the monthly commitment', () {
      final summary = BudgetSummary.of(
        budget(BudgetPeriod.weekly, 100, day),
        expenses,
      );
      expect(summary.totalSpent, 3);
    });

    test('a weekly report keeps monthly commitments out of the budget', () {
      final report = SpendingReport.build(
        period: BudgetPeriod.weekly,
        range: BudgetRange.forPeriod(BudgetPeriod.weekly, day),
        allExpenses: expenses,
        budgetAmount: 100,
      );
      expect(report.total, closeTo(136.33, 0.001));
      expect(report.setAsideFromBudget, closeTo(133.33, 0.001));
      expect(report.spentAgainstBudget, closeTo(3, 0.001));
    });

    test('a monthly report counts everything against the budget', () {
      final report = SpendingReport.build(
        period: BudgetPeriod.monthly,
        range: BudgetRange.forPeriod(BudgetPeriod.monthly, day),
        allExpenses: expenses,
        budgetAmount: 500,
      );
      expect(report.setAsideFromBudget, 0);
      expect(report.spentAgainstBudget, report.total);
    });

    test('a monthly budget counts both', () {
      final summary = BudgetSummary.of(
        budget(BudgetPeriod.monthly, 500, day),
        expenses,
      );
      expect(summary.totalSpent, closeTo(136.33, 0.001));
    });
  });
}
