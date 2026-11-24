import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/services/category_service.dart';

void main() {
  group('sameCategoryName', () {
    test('ignores letter case', () {
      expect(CategoryService.sameCategoryName('Pets', 'pets'), isTrue);
      expect(CategoryService.sameCategoryName('PETS', 'Pets'), isTrue);
    });

    test('ignores surrounding and repeated spaces', () {
      expect(CategoryService.sameCategoryName(' Pet  Care ', 'pet care'), isTrue);
    });

    test('different names are different', () {
      expect(CategoryService.sameCategoryName('Pets', 'Pet Care'), isFalse);
      expect(CategoryService.sameCategoryName('Food', 'Foods'), isFalse);
    });
  });
}
