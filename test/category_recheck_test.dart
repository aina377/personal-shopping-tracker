import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/category_catalogue.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/services/category_recheck.dart';
import 'package:personal_shopping_tracker/widgets/category_recheck_sheet.dart';

Expense saved(
  String id,
  String name,
  String categoryId, {
  double price = 10,
  ExpenseSource source = ExpenseSource.manual,
}) {
  final day = DateTime(2027, 1, 20);
  return Expense(
    id: id,
    studentId: 's',
    itemName: name,
    price: price,
    quantity: 1,
    categoryId: categoryId,
    categoryName: categoryId,
    dateTime: day,
    hasTime: false,
    source: source,
    note: '',
    createdAt: day,
    updatedAt: day,
  );
}

Category admin(String id, String name, List<String> keywords) => Category(
  categoryId: id,
  adminId: 'admin',
  categoryName: name,
  description: '',
  icon: 'pets',
  keywords: keywords,
  createdAt: null,
  updatedAt: null,
);

void main() {
  final catalogue = CategoryCatalogue([
    ...Category.defaultCategories,
    admin('derma', 'Derma & Zakat', ['zakat', 'derma', 'sedekah']),
    admin('pets', 'Pets', ['kucing', 'makanan kucing', 'pasir kucing']),
  ]);

  final expenses = [
    saved('1', 'Bayar zakat', 'entertainment'),
    saved('2', 'Derma masjid', 'entertainment'),
    saved('3', 'Makanan kucing', 'groceries'),
    saved('4', 'Syampu kucing', 'personal-care'),
    saved('5', 'Nasi lemak', 'food-beverages'),
    saved('6', 'Zakat fitrah', 'derma'),
    saved('7', 'Zakat', 'entertainment', source: ExpenseSource.fixed),
  ];

  group('CategoryRecheck.find', () {
    test('offers the expenses the administrator\'s work now fits better', () {
      final moves = CategoryRecheck.find(
        expenses: expenses,
        catalogue: catalogue,
      );
      final byId = {
        for (final move in moves) move.expense.id: move.target.categoryId,
      };
      expect(byId, {'1': 'derma', '2': 'derma', '3': 'pets', '4': 'pets'});
    });

    test('groups by the new category', () {
      final moves = CategoryRecheck.find(
        expenses: expenses,
        catalogue: catalogue,
      );
      expect(moves.map((move) => move.target.categoryId).toList(), [
        'derma',
        'derma',
        'pets',
        'pets',
      ]);
    });

    test('offers nothing before the administrator adds anything', () {
      expect(
        CategoryRecheck.find(
          expenses: expenses,
          catalogue: CategoryCatalogue(Category.defaultCategories),
        ),
        isEmpty,
      );
    });

    test('leaves out expenses the student chose to keep', () {
      final moves = CategoryRecheck.find(
        expenses: expenses,
        catalogue: catalogue,
        declined: {CategoryRecheck.declineKey(expenses[3], 'pets')},
      );
      expect(moves.map((move) => move.expense.id), isNot(contains('4')));
      expect(moves, hasLength(3));
    });

    test('a keyword added to a built-in category counts too', () {
      final withKeyword = CategoryCatalogue([
        for (final category in Category.defaultCategories)
          category.categoryId == 'health'
              ? admin('health', category.categoryName, ['zorbix forte'])
              : category,
      ]);
      final moves = CategoryRecheck.find(
        expenses: [saved('9', 'Zorbix forte', 'groceries')],
        catalogue: withKeyword,
      );
      expect(moves.single.target.categoryId, 'health');
    });
  });

  group('the sheet', () {
    Future<Set<String>?> Function() open(WidgetTester tester) {
      Set<String>? result;
      var done = false;
      return () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await showCategoryRecheckSheet(
                      context,
                      moves: CategoryRecheck.find(
                        expenses: expenses,
                        catalogue: catalogue,
                      ),
                      catalogue: catalogue,
                    );
                    done = true;
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(done, isFalse);
        return result;
      };
    }

    testWidgets('lists the groups with everything ticked', (tester) async {
      await open(tester)();
      expect(find.text('Some past expenses fit better'), findsOneWidget);
      expect(find.text('DERMA & ZAKAT  (2)'), findsOneWidget);
      expect(find.text('PETS  (2)'), findsOneWidget);
      expect(find.text('Move 4 selected'), findsOneWidget);
      expect(find.text('Nasi lemak'), findsNothing);
    });

    testWidgets('each row says where the expense will go', (tester) async {
      await open(tester)();
      // "entertainment  →  Derma & Zakat" is one line of rich text.
      expect(
        find.textContaining(
          'entertainment  →  Derma & Zakat',
          findRichText: true,
        ),
        findsNWidgets(2),
      );
      expect(
        find.textContaining('personal-care  →  Pets', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('an unticked expense is not moved', (tester) async {
      await open(tester)();
      await tester.tap(find.text('Syampu kucing'));
      await tester.pump();
      expect(find.text('Move 3 selected'), findsOneWidget);
    });

    testWidgets('Not now closes the sheet', (tester) async {
      await open(tester)();
      await tester.scrollUntilVisible(
        find.text('Not now'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Not now'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Some past expenses fit better'), findsNothing);
    });
  });
}
