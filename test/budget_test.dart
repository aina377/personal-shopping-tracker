import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';

void main() {
  test('weekly budget range starts on Monday and ends on Sunday', () {
    final range = BudgetRange.forPeriod(
      BudgetPeriod.weekly,
      DateTime(2026, 10, 20),
    );

    expect(range.start, DateTime(2026, 10, 19));
    expect(range.end, DateTime(2026, 10, 25));
    expect(range.contains(DateTime(2026, 10, 25, 23, 59)), isTrue);
    expect(range.contains(DateTime(2026, 10, 26)), isFalse);
  });

  test('monthly budget range includes the complete calendar month', () {
    final range = BudgetRange.forPeriod(
      BudgetPeriod.monthly,
      DateTime(2026, 2, 12),
    );

    expect(range.start, DateTime(2026, 2, 1));
    expect(range.end, DateTime(2026, 2, 28));
    expect(range.contains(DateTime(2026, 2, 28, 23, 59)), isTrue);
    expect(range.contains(DateTime(2026, 3, 1)), isFalse);
  });

  group('report period navigation', () {
    test('offset 0 is the period containing the reference date', () {
      final range = BudgetRange.forPeriodOffset(
        BudgetPeriod.monthly,
        0,
        from: DateTime(2026, 11, 10),
      );

      expect(range.start, DateTime(2026, 11, 1));
      expect(range.end, DateTime(2026, 11, 30));
    });

    test('stepping back from January lands in the previous December', () {
      final range = BudgetRange.forPeriodOffset(
        BudgetPeriod.monthly,
        -1,
        from: DateTime(2027, 1, 15),
      );

      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2026, 12, 31));
    });

    test('stepping back from the 31st does not skip a month', () {
      final range = BudgetRange.forPeriodOffset(
        BudgetPeriod.monthly,
        -1,
        from: DateTime(2026, 3, 31),
      );

      expect(range.start, DateTime(2026, 2, 1));
      expect(range.end, DateTime(2026, 2, 28));
    });

    test('stepping back two weeks keeps Monday to Sunday', () {
      final range = BudgetRange.forPeriodOffset(
        BudgetPeriod.weekly,
        -2,
        from: DateTime(2026, 11, 10),
      );

      expect(range.start, DateTime(2026, 10, 26));
      expect(range.end, DateTime(2026, 11, 1));
    });
  });

  test('multiple active budgets require an explicit selection', () {
    final date = DateTime(2026, 10, 20);
    final weekly = _budget(
      id: 'weekly',
      period: BudgetPeriod.weekly,
      start: DateTime(2026, 10, 19),
      end: DateTime(2026, 10, 25),
      updatedAt: DateTime(2026, 10, 19),
    );
    final monthly = _budget(
      id: 'monthly',
      period: BudgetPeriod.monthly,
      start: DateTime(2026, 10, 1),
      end: DateTime(2026, 10, 31),
      updatedAt: DateTime(2026, 10, 20),
    );

    expect(Budget.activeBudgetFor([weekly, monthly], date), isNull);
    expect(
      Budget.activeBudgetFor(
        [weekly, monthly],
        date,
        activeBudgetId: 'monthly',
      )?.id,
      'monthly',
    );
  });
}

Budget _budget({
  required String id,
  required BudgetPeriod period,
  required DateTime start,
  required DateTime end,
  required DateTime updatedAt,
}) {
  return Budget(
    id: id,
    studentId: 'student-1',
    amount: 100,
    period: period,
    startDate: start,
    endDate: end,
    createdAt: updatedAt,
    updatedAt: updatedAt,
  );
}
