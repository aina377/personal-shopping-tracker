import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/category_catalogue.dart';
import 'package:personal_shopping_tracker/widgets/category_badge.dart';
import 'package:personal_shopping_tracker/widgets/category_catalogue_builder.dart';

Category _category(String id, String name, String icon) => Category(
  categoryId: id,
  adminId: 'admin',
  categoryName: name,
  description: '',
  icon: icon,
  createdAt: null,
  updatedAt: null,
);

void main() {
  group('CategoryCatalogue', () {
    test('an empty stored catalogue falls back to the 13 defaults', () {
      final catalogue = CategoryCatalogue.fromStored(const <Category>[]);

      expect(catalogue.categories, hasLength(13));
      expect(catalogue.contains('food-beverages'), isTrue);
    });

    test('a stored catalogue replaces the defaults', () {
      final catalogue = CategoryCatalogue.fromStored([
        _category('pets', 'Pets', 'pets'),
      ]);

      expect(catalogue.categories, hasLength(1));
      expect(catalogue.contains('food-beverages'), isFalse);
    });

    test('the icon follows the identifier, so a renamed category keeps it', () {
      final catalogue = CategoryCatalogue.fromStored([
        _category('food-beverages', 'Meals', 'pets'),
      ]);

      expect(
        catalogue.iconNameFor(
          categoryId: 'food-beverages',
          categoryName: 'Food & Beverages',
        ),
        'pets',
      );
    });

    test('an old expense is matched by name when it has no identifier', () {
      final catalogue = CategoryCatalogue.defaults;

      expect(
        catalogue.iconNameFor(categoryId: '', categoryName: 'food & beverages'),
        'restaurant',
      );
    });

    test('an unknown category gets the generic icon', () {
      final icon = CategoryCatalogue.defaults.iconNameFor(
        categoryId: 'gone',
        categoryName: 'Gone',
      );

      expect(icon, CategoryIcons.fallbackName);
    });

    test('an icon has the same colour wherever it is shown', () {
      expect(
        categoryToneFor('restaurant').background,
        categoryToneFor('restaurant').background,
      );
      expect(categoryToneFor('not-an-icon'), isNotNull);
    });
  });

  group('automatic category suggestion', () {
    final pets = Category(
      categoryId: 'pets',
      adminId: 'admin',
      categoryName: 'Pets',
      description: 'Food and care for pets',
      icon: 'pets',
      keywords: const ['cat food', 'litter', 'vet'],
      createdAt: null,
      updatedAt: null,
    );
    final gifts = _category('gifts', 'Gifts & Souvenirs', 'card_giftcard');
    final catalogue = CategoryCatalogue([
      ...Category.defaultCategories,
      pets,
      gifts,
    ]);

    test('a default category is suggested exactly as before', () {
      expect(catalogue.suggest('Nasi lemak'), 'food-beverages');
      expect(catalogue.suggest('UBAT GIGI COLGATE'), 'personal-care');
      expect(
        CategoryCatalogue.defaults.suggest('TIKET BAS KL'),
        'transportation',
      );
      expect(catalogue.suggest('XYZ123'), isNull);
    });

    test('the name of a new category matches, singular or plural', () {
      expect(catalogue.suggest('Pet bed'), 'pets');
      expect(catalogue.suggest('Pets toy'), 'pets');
      expect(catalogue.suggest('Souvenir keychain'), 'gifts');
    });

    test('the keywords the administrator listed match', () {
      expect(catalogue.suggest('Cat Food Whiskas 1kg'), 'pets');
      expect(catalogue.suggest('Cat litter 5L'), 'pets');
      expect(catalogue.suggest('Vet checkup'), 'pets');
    });

    test('the longest keyword wins over a shorter one', () {
      // "cat food" (8) beats the default word "food" (4).
      expect(catalogue.suggest('cat food'), 'pets');

      // A category the administrator made is the specialist: "pet" decides
      // even though "shampoo" is a longer Personal Care word.
      expect(catalogue.suggest('Pet shampoo'), 'pets');
      expect(catalogue.suggest('Syampu kucing'), isNot('pets'));
      final claimed = CategoryCatalogue([
        ...Category.defaultCategories,
        Category(
          categoryId: 'pets',
          adminId: 'admin',
          categoryName: 'Pets',
          description: '',
          icon: 'pets',
          keywords: const ['pet shampoo'],
          createdAt: null,
          updatedAt: null,
        ),
      ]);
      expect(claimed.suggest('Pet shampoo'), 'pets');
    });

    test('a deleted default category is never suggested', () {
      final withoutFood = CategoryCatalogue([
        for (final category in Category.defaultCategories)
          if (category.categoryId != 'food-beverages') category,
      ]);

      expect(withoutFood.suggest('Nasi lemak'), isNot('food-beverages'));
    });

    test('keywords typed by the administrator are cleaned', () {
      expect(Category.parseKeywords(' Cat Food, litter ,, LITTER;vet\nToy '), [
        'cat food',
        'litter',
        'vet',
        'toy',
      ]);
      expect(Category.parseKeywords(''), isEmpty);
    });
  });

  testWidgets('the builder shows what the administrator saves', (tester) async {
    final names = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: CategoryCatalogueBuilder(
          stream: Stream.value([_category('pets', 'Pets', 'pets')]),
          builder: (context, catalogue) {
            names
              ..clear()
              ..addAll(catalogue.categories.map((c) => c.categoryName));
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();

    expect(names, ['Pets']);
  });
}
