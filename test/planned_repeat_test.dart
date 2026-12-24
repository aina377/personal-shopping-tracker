import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/budget_settings.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/shopping_list.dart';
import 'package:personal_shopping_tracker/ocr/product_code.dart';
import 'package:personal_shopping_tracker/services/duplicate_guard.dart';
import 'package:personal_shopping_tracker/shopping/shopping_list_screen.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

final _now = DateTime.now();

ShoppingListItem planned(
  String id,
  String name,
  double price, {
  int qty = 1,
  String? reference,
  bool adjustment = false,
}) => ShoppingListItem(
  itemId: id,
  itemName: name,
  price: price,
  quantity: qty,
  inputMethod: ShoppingItemInputMethod.manual,
  createdAt: _now,
  referenceNumber: reference,
  isAdjustment: adjustment,
);

Expense recorded(
  String name,
  double price, {
  ExpenseSource? source,
  String? reference,
}) {
  final day = DateTime(_now.year, _now.month, _now.day, 12);
  return Expense(
    id: 'e_$name',
    studentId: 'u1',
    itemName: name,
    price: price,
    quantity: 1,
    categoryId: '',
    categoryName: 'Food',
    dateTime: day,
    source: source ?? ExpenseSource.manual,
    note: '',
    createdAt: _now,
    updatedAt: _now,
    referenceNumber: reference,
  );
}

Budget monthly() {
  final range = BudgetRange.forPeriod(BudgetPeriod.monthly, _now);
  return Budget(
    id: 'm',
    studentId: 'u1',
    amount: 500,
    period: BudgetPeriod.monthly,
    startDate: range.start,
    endDate: range.end,
    createdAt: _now,
    updatedAt: _now,
  );
}

void main() {
  group('planned purchases', () {
    test('the same name is already on the list', () {
      expect(
        DuplicateGuard.plannedOnList(
          name: ' notebook ',
          items: [planned('a', 'Notebook', 4)],
        ),
        isNotNull,
      );
    });

    test('another price or quantity is still the same item', () {
      expect(
        DuplicateGuard.plannedOnList(
          name: 'Milk',
          items: [planned('a', 'Milk', 6, qty: 2)],
        ),
        isNotNull,
      );
    });

    test('another name is not on the list', () {
      expect(
        DuplicateGuard.plannedOnList(
          name: 'Notebook SMO',
          items: [planned('a', 'Notebook', 4)],
        ),
        isNull,
      );
    });

    test('shipping and fees are never an item to repeat', () {
      expect(
        DuplicateGuard.plannedOnList(
          name: 'Shipping and fees',
          items: [planned('a', 'Shipping and fees', 5, adjustment: true)],
        ),
        isNull,
      );
    });

    test('the same name as a recorded expense is found, any price', () {
      expect(
        DuplicateGuard.plannedRecorded(
          name: 'Notebook',
          expenses: [recorded('notebook', 4)],
        ),
        isNotNull,
      );
      expect(
        DuplicateGuard.plannedRecorded(
          name: 'Notebook SMO',
          expenses: [recorded('notebook', 4)],
        ),
        isNull,
      );
    });

    test('items with the same item code are found', () {
      final items = [
        planned('a', 'Cable', 12, reference: 'SKU-998877'),
        planned('b', 'Mouse', 30),
      ];
      final found = DuplicateGuard.plannedWithCode(
        code: 'sku998877',
        items: items,
      );
      expect(found.map((i) => i.itemId), ['a']);
    });

    test('a short code never matches', () {
      expect(
        DuplicateGuard.plannedWithCode(
          code: '123',
          items: [planned('a', 'Cable', 12, reference: '123')],
        ),
        isEmpty,
      );
    });

    test('an item with another code is another product', () {
      expect(
        DuplicateGuard.plannedOnList(
          name: 'Milk',
          items: [planned('a', 'Milk', 6, reference: '9555123456789')],
          reference: '9555999999999',
        ),
        isNull,
      );
      expect(
        DuplicateGuard.plannedOnList(
          name: 'Milk',
          items: [planned('a', 'Milk', 6, reference: '9555123456789')],
        ),
        isNotNull,
      );
    });

    test('the code is kept when an item is stored', () {
      expect(
        planned('a', 'Cable', 12, reference: 'ORD-111111').toData(),
        containsPair('referenceNumber', 'ORD-111111'),
      );
      expect(
        planned('a', 'Cable', 12).toData().containsKey('referenceNumber'),
        isFalse,
      );
    });

    test('a payment recorded for a fixed expense is left out', () {
      expect(
        DuplicateGuard.plannedRecorded(
          name: 'Rent',
          expenses: [recorded('Rent', 100, source: ExpenseSource.fixed)],
        ),
        isNull,
      );
    });
  });

  group('findProductCode', () {
    test('reads the digits printed under a barcode', () {
      expect(
        findProductCode(['MILO 3IN1', '9 555123 456789', 'RM 12.90']),
        '9555123456789',
      );
      expect(findProductCode(['036000291452']), '036000291452');
    });

    test('reads a labelled code', () {
      expect(findProductCode(['Item Code: AB12345']), 'AB12345');
      expect(findProductCode(['SKU 0012345', 'RM 5.00']), '0012345');
      expect(findProductCode(['Barcode: 9555123456789']), '9555123456789');
    });

    test('ignores a price, a date, a phone number and a short number', () {
      expect(
        findProductCode(['RM 12.90', '15/08/2026', '012-3456789']),
        isNull,
      );
      expect(findProductCode(['SKU: 123']), isNull);
      expect(findProductCode(['Item Code: 15/08/2026']), isNull);
    });
  });

  group('Check Purchase Budget screen', () {
    Future<void> open(
      WidgetTester tester, {
      List<ShoppingListItem> items = const [],
      List<Expense> expenses = const [],
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => AppPaletteScope(child: child!),
          home: ShoppingListScreen(
            studentId: 'u1',
            budgetsStream: Stream.value([monthly()]),
            budgetSettingsStream: Stream.value(
              BudgetSettings(activeBudgetId: 'm', updatedAt: _now),
            ),
            expensesStream: Stream.value(expenses),
            itemsStream: Stream.value(items),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> typeItem(
      WidgetTester tester,
      String name,
      String price, {
      String? code,
    }) async {
      await tester.tap(find.text('Add item'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Item name'),
        name,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Price per item (RM)'),
        price,
      );
      if (code != null) {
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Item code (optional)'),
          code,
        );
      }
      await tester.ensureVisible(find.text('Add to list'));
      await tester.tap(find.text('Add to list'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    testWidgets('an item already on the list is asked about', (tester) async {
      await open(tester, items: [planned('a', 'Notebook', 4)]);
      await typeItem(tester, 'notebook', '4');

      expect(find.text('Already on your list'), findsOneWidget);
      expect(find.text("Yes, don't add"), findsOneWidget);
      expect(find.text('No, add it'), findsOneWidget);

      await tester.tap(find.text("Yes, don't add"));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Nothing was added.'), findsOneWidget);
    });

    testWidgets('the same item code is asked about whatever the name', (
      tester,
    ) async {
      await open(
        tester,
        items: [planned('a', 'Milo 3in1', 12.9, reference: '9555123456789')],
      );
      await typeItem(
        tester,
        'Chocolate malt drink',
        '14',
        code: '9555123456789',
      );

      expect(find.text('Already on your list'), findsOneWidget);
      expect(find.textContaining('9555123456789'), findsOneWidget);
      expect(find.textContaining('Milo 3in1'), findsOneWidget);
    });

    testWidgets('an item already recorded as an expense is asked about', (
      tester,
    ) async {
      await open(tester, expenses: [recorded('Notebook', 4)]);
      await typeItem(tester, 'Notebook', '4');

      expect(find.text('Already recorded'), findsOneWidget);
      expect(find.textContaining('counts in your budget'), findsOneWidget);
    });

    testWidgets('the same name at another price is still asked about', (
      tester,
    ) async {
      await open(tester, items: [planned('a', 'Milo', 12.9)]);
      await typeItem(tester, 'Milo', '15');

      expect(find.text('Already on your list'), findsOneWidget);
      expect(
        find.textContaining('is already on your list at RM 12.90'),
        findsOneWidget,
      );
    });

    testWidgets('renaming an item into another one is asked about', (
      tester,
    ) async {
      await open(
        tester,
        items: [planned('a', 'Milo', 12.9), planned('b', 'Notebook', 4)],
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.tap(find.text('Notebook'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Item name'),
        'milo',
      );
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }

      expect(find.text('Already on your list'), findsOneWidget);
      expect(find.text("Yes, don't add"), findsOneWidget);
      expect(find.text('No, add it'), findsOneWidget);
      expect(find.textContaining('Is this the same item?'), findsOneWidget);
    });

    testWidgets('shipping and fees sit apart from the items', (tester) async {
      await open(
        tester,
        items: [
          planned('a', 'Cable', 12),
          planned('b', 'Shipping and fees', 5, adjustment: true),
        ],
      );

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }

      expect(find.textContaining('1 item  ·'), findsOneWidget);
      expect(find.textContaining('2 items'), findsNothing);
      expect(find.text('Shipping and fees'), findsOneWidget);
      expect(
        find.text('Not an item. Added to the total only.'),
        findsOneWidget,
      );
    });
  });
}
