import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/category_catalogue.dart';
import 'package:personal_shopping_tracker/models/category_memory.dart';
import 'package:personal_shopping_tracker/models/expense.dart';

Expense saved(String name, String categoryId, {int daysAgo = 0}) {
  final day = DateTime(2027, 1, 20).subtract(Duration(days: daysAgo));
  return Expense(
    id: '$name$daysAgo',
    studentId: 's',
    itemName: name,
    price: 5,
    quantity: 1,
    categoryId: categoryId,
    categoryName: categoryId,
    dateTime: day,
    hasTime: false,
    source: ExpenseSource.manual,
    note: '',
    createdAt: day,
    updatedAt: day,
  );
}

void main() {
  adminCategoryTests();
  final catalogue = CategoryCatalogue(Category.defaultCategories);

  test('a name chosen before keeps its category, whatever the table says', () {
    final memory = CategoryMemory.fromExpenses([
      saved('Sukiya food', 'entertainment'),
    ]);
    expect(catalogue.suggest('sukiya  FOOD'), 'food-beverages');
    expect(catalogue.suggest('sukiya  FOOD', memory: memory), 'entertainment');
  });

  test('the newest choice for a name wins', () {
    final memory = CategoryMemory.fromExpenses([
      saved('Zorbix', 'health', daysAgo: 10),
      saved('Zorbix', 'clothing', daysAgo: 1),
    ]);
    expect(memory.exact('zorbix'), 'clothing');
  });

  test('an unknown word is learned after it was seen twice', () {
    expect(catalogue.suggest('Zorbix refill'), isNull);

    final once = CategoryMemory.fromExpenses([saved('Zorbix pro', 'health')]);
    expect(catalogue.suggest('Zorbix refill', memory: once), isNull);

    final twice = CategoryMemory.fromExpenses([
      saved('Zorbix pro', 'health'),
      saved('Zorbix mini', 'health', daysAgo: 2),
    ]);
    expect(catalogue.suggest('Zorbix refill', memory: twice), 'health');
  });

  test('a word that points to different categories decides nothing', () {
    final memory = CategoryMemory.fromExpenses([
      saved('Zorbix pro', 'health'),
      saved('Zorbix mini', 'clothing', daysAgo: 2),
    ]);
    expect(catalogue.suggest('Zorbix refill', memory: memory), isNull);
  });

  test('the keyword table still comes before single words', () {
    final memory = CategoryMemory.fromExpenses([
      saved('Nasi special', 'clothing'),
      saved('Nasi special 2', 'clothing', daysAgo: 1),
    ]);
    expect(catalogue.suggest('Nasi lemak', memory: memory), 'food-beverages');
  });

  test('a category that no longer exists is not suggested', () {
    final memory = CategoryMemory.fromExpenses([saved('Zorbix', 'deleted')]);
    expect(catalogue.suggest('Zorbix', memory: memory), isNull);
  });

  test('uncategorised expenses teach nothing', () {
    final memory = CategoryMemory.fromExpenses([
      saved('Zorbix', 'uncategorized'),
    ]);
    expect(memory.exact('Zorbix'), isNull);
  });
}

void adminCategoryTests() {
  final donations = Category(
    categoryId: 'derma',
    adminId: 'admin',
    categoryName: 'Derma & Zakat',
    description: 'Donations',
    icon: 'volunteer_activism',
    keywords: const ['zakat', 'derma', 'sedekah'],
    createdAt: null,
    updatedAt: null,
  );
  final withDonations = CategoryCatalogue([
    ...Category.defaultCategories,
    donations,
  ]);
  final without = CategoryCatalogue(Category.defaultCategories);

  group('a category the administrator adds later', () {
    test('takes over the items that fit it better', () {
      expect(without.suggest('Bayar zakat'), isNot('derma'));
      expect(withDonations.suggest('Bayar zakat'), 'derma');
      expect(withDonations.suggest('Derma masjid'), 'derma');
    });

    test('also beats what the student chose before it existed', () {
      final memory = CategoryMemory.fromExpenses([
        saved('Bayar zakat', 'entertainment'),
      ]);
      expect(without.suggest('Bayar zakat', memory: memory), 'entertainment');
      expect(withDonations.suggest('Bayar zakat', memory: memory), 'derma');
    });

    test('a word of the new category decides, not the length of words', () {
      final pets = Category(
        categoryId: 'pets',
        adminId: 'admin',
        categoryName: 'Pets',
        description: '',
        icon: 'pets',
        keywords: const ['kucing'],
        createdAt: null,
        updatedAt: null,
      );
      final catalogue = CategoryCatalogue([
        ...Category.defaultCategories,
        pets,
      ]);
      expect(catalogue.suggest('Syampu kucing'), 'pets');
      expect(catalogue.suggest('Syampu'), 'personal-care');
    });

    test('leaves unrelated items alone', () {
      expect(withDonations.suggest('Nasi lemak'), 'food-beverages');
    });
  });
}
