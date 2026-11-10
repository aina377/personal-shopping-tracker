import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/shopping_list.dart';

void main() {
  group('SpendingStatus thresholds', () {
    test('stays Safe below 80% of the budget', () {
      expect(
        SpendingStatus.evaluate(totalSpending: 79.99, budgetAmount: 100),
        SpendingStatus.safe,
      );
    });

    test('warns from exactly 80% of the budget', () {
      expect(
        SpendingStatus.evaluate(totalSpending: 80, budgetAmount: 100),
        SpendingStatus.warning,
      );
    });

    test('is still Warning when spending equals the budget', () {
      expect(
        SpendingStatus.evaluate(totalSpending: 100, budgetAmount: 100),
        SpendingStatus.warning,
      );
    });

    test('is Exceeded only above the budget', () {
      expect(
        SpendingStatus.evaluate(totalSpending: 100.01, budgetAmount: 100),
        SpendingStatus.exceeded,
      );
    });

    test('a zero budget never divides by zero', () {
      expect(
        SpendingStatus.evaluate(totalSpending: 0, budgetAmount: 0),
        SpendingStatus.safe,
      );
      expect(
        SpendingStatus.evaluate(totalSpending: 1, budgetAmount: 0),
        SpendingStatus.exceeded,
      );
    });
  });

  group('Expense totals', () {
    test('a line total multiplies price by quantity', () {
      expect(_expense(price: 4.50, quantity: 3).totalAmount, 13.50);
    });

    test('totalOf sums line totals, not unit prices', () {
      final expenses = <Expense>[
        _expense(price: 4.50, quantity: 3),
        _expense(price: 10, quantity: 1),
      ];

      expect(Expense.totalOf(expenses), 23.50);
    });
  });

  group('PurchaseBudgetEstimate', () {
    test('adds planned items to spending already recorded', () {
      final estimate = PurchaseBudgetEstimate.calculate(
        budgetAmount: 200,
        totalSpending: 50,
        items: <ShoppingListItem>[
          _item(price: 20, quantity: 2),
          _item(price: 10, quantity: 1),
        ],
      );

      expect(estimate.potentialTotal, 50);
      expect(estimate.projectedTotal, 100);
      expect(estimate.remainingBudget, 100);
      expect(estimate.status, SpendingStatus.safe);
    });

    test('reports Exceeded when the plan goes over the budget', () {
      final estimate = PurchaseBudgetEstimate.calculate(
        budgetAmount: 100,
        totalSpending: 90,
        items: <ShoppingListItem>[_item(price: 11, quantity: 1)],
      );

      expect(estimate.status, SpendingStatus.exceeded);
      expect(estimate.remainingBudget, closeTo(-1, 0.0001));
    });

    test('an empty list leaves the current status unchanged', () {
      final estimate = PurchaseBudgetEstimate.calculate(
        budgetAmount: 100,
        totalSpending: 85,
        items: const <ShoppingListItem>[],
      );

      expect(estimate.potentialTotal, 0);
      expect(estimate.status, SpendingStatus.warning);
    });
  });
}

Expense _expense({required double price, required int quantity}) {
  return Expense(
    id: 'expense',
    studentId: 'student',
    itemName: 'Item',
    price: price,
    quantity: quantity,
    categoryId: 'food-beverages',
    categoryName: 'Food & Beverages',
    dateTime: DateTime(2026, 11, 10),
    source: ExpenseSource.manual,
    note: '',
    receiptImageUrl: null,
    createdAt: DateTime(2026, 11, 10),
    updatedAt: DateTime(2026, 11, 10),
  );
}

ShoppingListItem _item({required double price, required int quantity}) {
  return ShoppingListItem(
    itemId: 'item',
    listId: 'student',
    itemName: 'Planned item',
    price: price,
    quantity: quantity,
    inputMethod: ShoppingItemInputMethod.manual,
    imageUrl: null,
    createdAt: DateTime(2026, 11, 10),
  );
}
