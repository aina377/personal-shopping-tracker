import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/add_expense_page.dart';
import 'package:personal_shopping_tracker/budget_page.dart';
import 'package:personal_shopping_tracker/expense_list_page.dart';
import 'package:personal_shopping_tracker/fixed_expense_form.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/fixed_expense.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

final _now = DateTime.now();

FixedExpense _rent() {
  return FixedExpense(
    id: 'rent',
    studentId: 'u1',
    name: 'Rent',
    categoryId: '',
    categoryName: 'Housing',
    amount: 133.33,
    frequency: FixedFrequency.monthly,
    // Due on the 1st of every month, from last year to well ahead.
    startDate: DateTime(_now.year - 1, 1, 1),
    endDate: DateTime(_now.year + 2, 12, 1),
    createdAt: _now,
    updatedAt: _now,
  );
}

Expense _expense({
  required String id,
  required String name,
  required double price,
  ExpenseSource source = ExpenseSource.manual,
  FixedFrequency? frequency,
}) {
  final day = DateTime(_now.year, _now.month, _now.day, 12);
  return Expense(
    id: id,
    studentId: 'u1',
    itemName: name,
    price: price,
    quantity: 1,
    categoryId: '',
    categoryName: source == ExpenseSource.fixed ? 'Housing' : 'Food',
    dateTime: day,
    hasTime: source != ExpenseSource.fixed,
    source: source,
    note: '',
    createdAt: _now,
    updatedAt: _now,
    fixedExpenseId: source == ExpenseSource.fixed ? 'rent' : null,
    fixedFrequency: frequency,
  );
}

Future<void> _open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: const Scaffold(),
    ),
  );
  navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 4; frame++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  group('Add Expense', () {
    testWidgets('switches between Additional and Fixed', (tester) async {
      await _open(
        tester,
        AddExpensePage(
          studentId: 'u1',
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );

      expect(find.text('Additional'), findsOneWidget);
      expect(find.text('Fixed'), findsOneWidget);
      expect(find.text('Item name'), findsOneWidget);

      await tester.tap(find.text('Fixed'));
      await _settle(tester);

      expect(find.text('COMMITMENT DETAILS'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Start date'), findsOneWidget);
      expect(find.text('End date'), findsOneWidget);
      expect(find.text('Item name'), findsNothing);

      await tester.tap(find.text('Additional'));
      await _settle(tester);
      expect(find.text('Item name'), findsOneWidget);
    });

    testWidgets('editing a fixed expense offers Delete, a new one does not', (
      tester,
    ) async {
      await _open(
        tester,
        FixedExpenseForm(
          studentId: 'u1',
          existing: _rent(),
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );
      await tester.ensureVisible(find.text('Delete this fixed expense'));
      expect(find.text('Delete this fixed expense'), findsOneWidget);

      await _open(
        tester,
        FixedExpenseForm(
          studentId: 'u1',
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );
      expect(find.text('Delete this fixed expense'), findsNothing);
    });

    testWidgets('opens on Fixed when asked to', (tester) async {
      await _open(
        tester,
        AddExpensePage(
          studentId: 'u1',
          initialKind: ExpenseKind.fixed,
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );

      expect(find.text('COMMITMENT DETAILS'), findsOneWidget);
    });

    testWidgets('a fixed expense can have no end date', (tester) async {
      await _open(
        tester,
        AddExpensePage(
          studentId: 'u1',
          initialKind: ExpenseKind.fixed,
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );

      expect(find.text('Select a date'), findsNWidgets(2));
      await tester.scrollUntilVisible(
        find.text('No end date'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.byType(Switch));
      await _settle(tester);

      expect(find.text('Select a date'), findsOneWidget);
    });

    testWidgets('a fixed expense needs a name, an amount and both dates', (
      tester,
    ) async {
      await _open(
        tester,
        AddExpensePage(
          studentId: 'u1',
          initialKind: ExpenseKind.fixed,
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );

      await tester.tap(find.text('Save Expense'));
      await _settle(tester);

      expect(find.text('Please enter the name'), findsOneWidget);
      expect(find.text('Please enter the amount'), findsOneWidget);
      expect(find.text('Please select a category'), findsOneWidget);
      expect(find.text('Please choose the start date'), findsOneWidget);
      expect(find.text('Please choose the end date'), findsOneWidget);
    });

    testWidgets('the preview follows the amount and the frequency', (
      tester,
    ) async {
      await _open(
        tester,
        AddExpensePage(
          studentId: 'u1',
          initialKind: ExpenseKind.fixed,
          clock: () => DateTime(2026, 12, 21, 9),
          categoryLoader: () async => Category.defaultCategories,
        ),
      );

      // The scan card makes the header taller, so the screen is made taller
      // to keep the frequency tabs in view.
      tester.view.physicalSize = const Size(1080, 3400);
      await tester.pump();

      await tester.enterText(find.byType(TextFormField).at(0), 'Rent');
      await tester.enterText(find.byType(TextFormField).at(1), '133.33');
      await _settle(tester);

      expect(find.text('RM 133.33'), findsOneWidget);
      expect(find.text('every month'), findsOneWidget);

      await tester.tap(find.text('Weekly'));
      await _settle(tester);
      expect(find.text('every week'), findsOneWidget);
    });
  });

  group('Expenses', () {
    final rentPayment = _expense(
      id: 'p1',
      name: 'Rent',
      price: 133.33,
      source: ExpenseSource.fixed,
      frequency: FixedFrequency.monthly,
    );
    final lunch = _expense(id: 'a', name: 'Nasi lemak', price: 8.5);

    testWidgets('Additional leaves out the payments of fixed expenses', (
      tester,
    ) async {
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value([lunch, rentPayment]),
          fixedExpensesStream: Stream.value([_rent()]),
        ),
      );

      expect(find.text('Nasi lemak'), findsOneWidget);
      expect(find.text('Rent'), findsNothing);
    });

    testWidgets('Fixed lists the commitments and the payments recorded', (
      tester,
    ) async {
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value([lunch, rentPayment]),
          fixedExpensesStream: Stream.value([_rent()]),
        ),
      );

      await tester.tap(find.text('Fixed'));
      await _settle(tester);

      expect(find.text('MONTHLY'), findsOneWidget);
      expect(find.text('WEEKLY'), findsNothing);
      expect(find.text('PAYMENTS RECORDED'), findsOneWidget);
      expect(find.text('Rent'), findsNWidgets(2));
      expect(find.text('per month'), findsOneWidget);
      expect(find.text('Nasi lemak'), findsNothing);
    });

    testWidgets('Fixed keeps weekly and monthly commitments apart', (
      tester,
    ) async {
      final laundry = FixedExpense(
        id: 'laundry',
        studentId: 'u1',
        name: 'Laundry',
        categoryId: '',
        categoryName: 'Personal Care',
        amount: 3,
        frequency: FixedFrequency.weekly,
        startDate: DateTime(_now.year - 1, 1, 1),
        createdAt: _now,
        updatedAt: _now,
      );
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value([lunch]),
          fixedExpensesStream: Stream.value([_rent(), laundry]),
        ),
      );

      await tester.tap(find.text('Fixed'));
      await _settle(tester);

      expect(find.text('WEEKLY'), findsOneWidget);
      expect(find.text('MONTHLY'), findsOneWidget);
      expect(find.text('RM 3.00 a week'), findsOneWidget);
      expect(find.textContaining('no end date'), findsOneWidget);
    });

    testWidgets('Fixed says so when there is nothing yet', (tester) async {
      await _open(
        tester,
        ExpenseListPage(studentId: 'u1', expensesStream: Stream.value([lunch])),
      );

      await tester.tap(find.text('Fixed'));
      await _settle(tester);

      expect(find.text('No fixed expenses yet.'), findsOneWidget);
    });

    testWidgets('deleting a commitment asks first', (tester) async {
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value([rentPayment]),
          fixedExpensesStream: Stream.value([_rent()]),
        ),
      );

      await tester.tap(find.text('Fixed'));
      await _settle(tester);
      await tester.tap(find.byTooltip('More'));
      await _settle(tester);
      await tester.tap(find.text('Delete'));
      await _settle(tester);

      expect(find.text('Delete fixed expense?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(find.text('Delete fixed expense?'), findsNothing);
    });
  });

  group('Budget minimum', () {
    BudgetPage page({List<Budget> budgets = const []}) {
      return BudgetPage(
        studentId: 'u1',
        budgetsStream: Stream.value(budgets),
        budgetSettingsStream: Stream.value(null),
        expensesStream: Stream.value(const <Expense>[]),
        fixedExpensesStream: Stream.value([_rent()]),
      );
    }

    testWidgets('tells the student the minimum before an amount is typed', (
      tester,
    ) async {
      await _open(tester, page());

      await tester.tap(find.text('Add a monthly target'));
      await _settle(tester);

      expect(find.textContaining('Minimum for'), findsOneWidget);
      expect(find.text('Rent'), findsOneWidget);
      expect(find.text('RM 133.33'), findsWidgets);
    });

    testWidgets('an amount below the minimum is refused with a popup', (
      tester,
    ) async {
      await _open(tester, page());

      await tester.tap(find.text('Add a monthly target'));
      await _settle(tester);
      await tester.enterText(find.byType(TextFormField), '100');
      await tester.tap(find.text('Save budget'));
      await _settle(tester);

      expect(find.text('Budget too low'), findsOneWidget);
      expect(find.text('Use RM 133.33'), findsOneWidget);

      await tester.tap(find.text('Change amount'));
      await _settle(tester);
      expect(find.text('Budget too low'), findsNothing);
    });

    testWidgets(
      'a weekly budget has no minimum without weekly fixed expenses',
      (tester) async {
        await _open(tester, page());

        await tester.tap(find.text('Add a weekly target'));
        await _settle(tester);

        expect(find.textContaining('Minimum for'), findsNothing);
      },
    );
  });
}
