import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';
import 'package:personal_shopping_tracker/ocr/reference_number.dart';

/// A receipt that prints each item's quantity, unit price, discount and
/// amount on a row below the item name.
const _header = ['KILANG ROTI FLORIDA SDN. BHD.', 'Cash Sale'];

void main() {
  group('quantity on its own row', () {
    test('reads the unit price and quantity of a joined row', () {
      final result = parseReceiptLines([
        ..._header,
        'LITTLE M FUN GUMMY 12\'S',
        '1 * 5.00 0.00 5.00',
        'MISTER POTATO CRISPS ORI 125G BOTOL',
        '3 * 4.50 0.00 13.50',
        'ROTI MANIS',
        '3 * 1.70 0.00 5.10',
        'BIJI LABU',
        '1 * 2.60 0.00 2.60',
        'Sub Total 26.20',
        'Total (RM): 26.20',
      ]);

      final bread = result.items.firstWhere((i) => i.itemName == 'ROTI MANIS');
      expect(bread.quantity, 3);
      expect(bread.price, 1.70);

      final crisps = result.items.firstWhere(
        (i) => i.itemName.startsWith('MISTER POTATO'),
      );
      expect(crisps.quantity, 3);
      expect(crisps.price, 4.50);
      expect(result.items, hasLength(4));
    });

    test('reads a quantity the scanner put on a line of its own', () {
      final result = parseReceiptLines([
        ..._header,
        'ROTI MANIS',
        '3 *',
        '1.70 0.00 5.10',
        'BIJI LABU',
        '1 *',
        '2.60 0.00 2.60',
        'Sub Total 7.70',
        'Total (RM): 7.70',
      ]);

      final bread = result.items.firstWhere((i) => i.itemName == 'ROTI MANIS');
      expect(bread.quantity, 3);
      expect(bread.price, 1.70);
      expect(result.items, hasLength(2));
    });

    test('a quantity that does not fit the amount is not trusted', () {
      final result = parseReceiptLines([
        ..._header,
        'ROTI MANIS',
        '3 * 1.70 0.00 9.99',
        'Total (RM): 9.99',
      ]);
      expect(result.items.single.quantity, 1);
      expect(result.items.single.price, 9.99);
    });
  });

  group('document number beside or apart from its label', () {
    test('reads it on the same row', () {
      expect(
        findReferenceNumber([
          'Document No. : CASHIER021397951',
          'Date : 23/12/2026 09:03:27 PM',
        ]),
        'CASHIER021397951',
      );
    });

    test('reads it when the scanner separates labels and values', () {
      expect(
        findReferenceNumber([
          'Document No. :',
          'Date :',
          'Terminal :',
          'Cashier :',
          'CASHIER021397951',
          '23/12/2026 09:03:27 PM',
          'CASHIER02',
          'ADMIN',
        ]),
        'CASHIER021397951',
      );
    });
  });
}
