import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/category_keywords.dart';

void main() {
  test('everyday items are given their category', () {
    const expected = <String, List<String>>{
      'food-beverages': [
        'Chocolate Donut',
        'Chicken Slice & Cheese Bun',
        'Thick Chicken Floss Bun (Spicy)',
        'Nasi Goreng Ayam',
        'Milo Ais',
        '100Plus 500ml',
        'Mineral Water 1.5L',
        'Spaghetti Carbonara',
      ],
      'groceries': [
        '666 RICHOCO NABATI BITES WF',
        "Munchy's Oat Krunch Biscuit (390g)",
        'Minyak Goreng 1kg',
        'Telur Gred A',
        'Detergent Powder',
      ],
      'personal-care': [
        'NANO WHITE Fresh Clarifying Whip Foam Cleanser 100ml',
        'LUX Magical Orchid Body Wash 900ml',
        "L'Oreal Paris Elseve Hyaluron Conditioner 375ml",
        'Strawberry Milkshake Body Lotion',
        'REV PWD BLUSH 004 ROSY RENDEZ',
      ],
      'transportation': ['Blaze 95 Pump 05', 'RON95', 'Grab ride'],
      'education': ['Kertas A4', 'Ball Point Pen', 'Buku Nota'],
      'clothing': ['Black Blazer', 'Tudung Bawal', 'Handbag'],
      'health': ['Panadol Actifast', 'Minyak Angin'],
    };
    for (final entry in expected.entries) {
      for (final name in entry.value) {
        expect(matchCategoryId(name), entry.key, reason: name);
      }
    }
  });

  test('a drink is a beverage whatever its flavour', () {
    for (final name in <String>[
      'Double Choc Chip Frappe',
      'Iced Chocolate Latte',
      'Cocoa Milkshake',
    ]) {
      expect(matchCategoryId(name), 'food-beverages', reason: name);
    }
    expect(matchCategoryId('Choc Chip Cookies'), 'groceries');
  });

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
