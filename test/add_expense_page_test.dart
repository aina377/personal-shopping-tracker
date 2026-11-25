import 'package:flutter/cupertino.dart' show CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/add_expense_page.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/widgets/purchase_date_time_field.dart';

/// The moment from the bug report: 19/11/2026 at 3:54 AM local time.
DateTime fakeNow() => DateTime(2026, 11, 19, 3, 54);

/// What the administrator has stored: the defaults plus one new category.
Future<List<Category>> storedCatalogue() async => <Category>[
  Category(
    categoryId: 'pets',
    adminId: 'admin',
    categoryName: 'Pets',
    description: 'Food and care for pets',
    icon: 'pets',
    createdAt: null,
    updatedAt: null,
  ),
  ...Category.defaultCategories,
];

Future<void> openForm(WidgetTester tester, {Expense? existing}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: AddExpensePage(
        studentId: 'student',
        existingExpense: existing,
        clock: fakeNow,
        categoryLoader: storedCatalogue,
      ),
    ),
  );
  await tester.scrollUntilVisible(
    find.byType(PurchaseDateTimeField),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a category the administrator added is offered to the student', (
    tester,
  ) async {
    await openForm(tester);
    await tester.scrollUntilVisible(
      find.text('Select a category'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    // Lays out the scrolled position before tapping it.
    await tester.pump();
    await tester.tap(find.text('Select a category'));
    await tester.pumpAndSettle();

    // The new category and its icon appear next to the seeded ones.
    expect(find.text('Pets'), findsOneWidget);
    expect(find.byIcon(Icons.pets_outlined), findsOneWidget);
    expect(find.text('Food & Beverages'), findsWidgets);
  });

  testWidgets('Edit Expense shows the category that was saved', (tester) async {
    await openForm(tester, existing: _expense(DateTime(2026, 11, 17, 19, 23)));
    await tester.scrollUntilVisible(
      find.text('Food & Beverages'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Food & Beverages'), findsOneWidget);
  });

  testWidgets('a new expense starts at the current date and time, time on', (
    tester,
  ) async {
    await openForm(tester);

    expect(find.text('19/11/2026'), findsOneWidget);
    expect(find.text('3:54 AM'), findsOneWidget);
    expect(
      find.byTooltip(PurchaseDateTimeField.removeTimeLabel),
      findsOneWidget,
    );
  });

  testWidgets('time can be turned off and on again with the icon', (
    tester,
  ) async {
    await openForm(tester);

    await tester.tap(find.byTooltip(PurchaseDateTimeField.removeTimeLabel));
    await tester.pumpAndSettle();
    expect(find.text('Time not recorded'), findsOneWidget);

    await tester.tap(find.byTooltip(PurchaseDateTimeField.addTimeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('3:54 AM'), findsOneWidget);
  });

  testWidgets('Edit Expense shows the saved date and time', (tester) async {
    await openForm(tester, existing: _expense(DateTime(2026, 11, 17, 19, 23)));

    expect(find.text('17/11/2026'), findsOneWidget);
    expect(find.text('7:23 PM'), findsOneWidget);
    expect(
      find.byTooltip(PurchaseDateTimeField.removeTimeLabel),
      findsOneWidget,
    );
  });

  testWidgets('Edit Expense without a time shows "Time not recorded"', (
    tester,
  ) async {
    await openForm(
      tester,
      existing: _expense(DateTime(2026, 11, 17), hasTime: false),
    );

    expect(find.text('17/11/2026'), findsOneWidget);
    expect(find.text('Time not recorded'), findsOneWidget);
    expect(find.byTooltip(PurchaseDateTimeField.addTimeLabel), findsOneWidget);
  });
}

Expense _expense(DateTime when, {bool hasTime = true}) {
  return Expense(
    id: 'expense',
    studentId: 'student',
    itemName: 'Nasi lemak',
    price: 6.5,
    quantity: 1,
    categoryId: 'food-beverages',
    categoryName: 'Food & Beverages',
    dateTime: when,
    hasTime: hasTime,
    source: ExpenseSource.manual,
    note: '',
    createdAt: when,
    updatedAt: when,
  );
}
