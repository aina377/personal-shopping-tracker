import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';

/// OCR lines of the TikTok Shop "Order summary" screenshot used as the fixture
/// for the Check Purchase Budget scan.
const List<String> _tiktokOrderSummary = <String>[
  '9:47',
  'Order summary',
  'NIK AINA NASHUHA · (+60)11******38 JC 4408 JALAN MERLIMAU',
  'PERMAI 14, TAMAN MERLIMAU PERMAI 77300, Merlimau, Malacca, ...',
  'Select collection point',
  'TikTok Shop discount Free shipping',
  '- RM26.06',
  'Order summary',
  'Product subtotal RM78.19',
  'Original price RM168.60',
  'Product discount - RM64.35',
  'TikTok Shop vouchers - RM26.06',
  'Shipping subtotal RM0.00',
  'Shipping fee RM4.90',
  'Shipping discount - RM4.90',
  'Payment method discount - RM7.81',
  'Total RM70.38',
  'SST included, where applicable.',
  "Congrats! You're saving RM103.12 on this order.",
  'Total (3 items) RM70.38',
  'Activate to Pay',
  'Voucher expires in 00:59:12 | Free shipping',
];

void main() {
  group('single item scan of a checkout screenshot', () {
    test('price is the total payable, not the original price', () {
      final item = parseSingleItemFromLines(_tiktokOrderSummary);
      expect(item.price, 70.38);
    });

    test('name is never taken from the address', () {
      final item = parseSingleItemFromLines(_tiktokOrderSummary);
      expect(item.itemName, isEmpty);
      expect(item.itemName.toLowerCase(), isNot(contains('permai')));
      expect(item.alternatives, isEmpty);
    });

    test('total on its own line is paired with the next line', () {
      final item = parseSingleItemFromLines(<String>[
        'Original price RM168.60',
        'Total',
        'RM70.38',
      ]);
      expect(item.price, 70.38);
    });

    test('Total Paid beats a plain Total', () {
      final item = parseSingleItemFromLines(<String>[
        'Subtotal RM80.00',
        'Total RM75.00',
        'Total Paid RM70.00',
      ]);
      expect(item.price, 70.0);
    });
  });

  group('single item scan of a price tag', () {
    test('uses the single price and the product line', () {
      final item = parseSingleItemFromLines(<String>[
        'MAGGI CURRY 5 PACK',
        'HARGA RM 6.90',
      ]);
      expect(item.itemName, 'MAGGI CURRY 5 PACK');
      expect(item.price, 6.90);
    });

    test('ignores an address line when choosing the name', () {
      final item = parseSingleItemFromLines(<String>[
        'NO 12 JALAN UNIVERSITI 77300',
        'BUKU LATIHAN A4',
        'RM 4.90',
      ]);
      expect(item.itemName, 'BUKU LATIHAN A4');
      expect(item.price, 4.90);
    });

    test('does not use a discounted or original figure as the price', () {
      final item = parseSingleItemFromLines(<String>[
        'SHAMPOO 200ML',
        'Original price RM25.00',
        'Discount - RM5.00',
        'RM 20.00',
      ]);
      expect(item.price, 20.0);
    });

    test('several items are offered, not added together', () {
      final item = parseSingleItemFromLines(<String>[
        'NASI LEMAK 5.00',
        'TEH AIS 2.50',
      ]);
      expect(item.alternatives, hasLength(2));
      expect(item.alternatives.map((i) => i.price), [5.0, 2.5]);
    });
  });
}
