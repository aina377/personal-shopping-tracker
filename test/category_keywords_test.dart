import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/category_keywords.dart';

void main() {
  group('matchCategoryId cosmetics', () {
    test('Sea Makeup Setting Spray is personal care', () {
      expect(matchCategoryId('Sea Makeup Setting Spray'), 'personal-care');
    });

    test('other cosmetic keywords are personal care', () {
      for (final name in <String>[
        'Maybelline Lipstick',
        'Foundation Matte',
        'Volume Mascara',
        'Rose Blush',
        'Kosmetik Set',
        'Cosmetic Bag',
      ]) {
        expect(matchCategoryId(name), 'personal-care', reason: name);
      }
    });
  });
}
