import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/category_keywords.dart';

void main() {
  group('matchCategoryId cosmetics', () {
    test('Sea Makeup Setting Spray is personal care', () {
      expect(matchCategoryId('Sea Makeup Setting Spray'), 'personal-care');
    });

    test('the full Sea Makeup product name is personal care', () {
      expect(
        matchCategoryId('Sea Makeup Staypput Glow Fix Setting Spray'),
        'personal-care',
      );
    });

    test('Shipping Fee is online shopping', () {
      expect(matchCategoryId('Shipping Fee'), 'online-shopping');
    });

    test('spray is a whole word and body spray keeps its match', () {
      expect(matchCategoryId('Hair Spray'), 'personal-care');
      expect(matchCategoryId('Body Spray Fresh'), 'personal-care');
      expect(matchCategoryId('Sprayer Nozzle'), isNull);
    });

    test('lip and make up match as words', () {
      expect(matchCategoryId('Lip Tint'), 'personal-care');
      expect(matchCategoryId('Make Up Brush'), 'personal-care');
      expect(matchCategoryId('Eyeliner Pen'), 'personal-care');
    });

    test('lip does not match inside another word', () {
      expect(matchCategoryId('Clipboard'), isNull);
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
