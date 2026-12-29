import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/services/budget_rules.dart';

BudgetMinimum _minimum(BudgetPeriod period, double amount) =>
    BudgetMinimum(period: period, amount: amount, lines: const []);

void main() {
  group('suggested budget amounts', () {
    test('with no minimum they are the usual amounts', () {
      expect(
        BudgetRules.suggestedAmounts(
          BudgetPeriod.monthly,
          _minimum(BudgetPeriod.monthly, 0),
        ),
        [200, 300, 500, 800],
      );
      expect(
        BudgetRules.suggestedAmounts(
          BudgetPeriod.weekly,
          _minimum(BudgetPeriod.weekly, 0),
        ),
        [50, 100, 150, 200],
      );
    });

    test('the minimum comes first, then the usual amounts above it', () {
      expect(
        BudgetRules.suggestedAmounts(
          BudgetPeriod.monthly,
          _minimum(BudgetPeriod.monthly, 350),
        ),
        [350, 500, 800, 900],
      );
    });

    test('none is ever below the minimum', () {
      for (final minimum in [1.0, 199.0, 250.5, 480.0, 799.99, 2500.0]) {
        final amounts = BudgetRules.suggestedAmounts(
          BudgetPeriod.monthly,
          _minimum(BudgetPeriod.monthly, minimum),
        );
        expect(amounts, hasLength(4));
        expect(amounts.first, minimum);
        expect(amounts.every((amount) => amount >= minimum), isTrue);
        // Strictly rising, so no amount is offered twice.
        for (var i = 1; i < amounts.length; i++) {
          expect(amounts[i], greaterThan(amounts[i - 1]));
        }
      }
    });

    test('an amount that equals a usual one is not listed twice', () {
      expect(
        BudgetRules.suggestedAmounts(
          BudgetPeriod.monthly,
          _minimum(BudgetPeriod.monthly, 300),
        ),
        [300, 500, 800, 900],
      );
    });

    test('a weekly minimum fills up in steps of RM 50', () {
      expect(
        BudgetRules.suggestedAmounts(
          BudgetPeriod.weekly,
          _minimum(BudgetPeriod.weekly, 180),
        ),
        [180, 200, 250, 300],
      );
    });

    test('a minimum above every usual amount rises in round steps', () {
      expect(
        BudgetRules.suggestedAmounts(
          BudgetPeriod.monthly,
          _minimum(BudgetPeriod.monthly, 1234.5),
        ),
        [1234.5, 1300, 1400, 1500],
      );
    });
  });
}
