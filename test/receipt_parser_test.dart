import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';

void main() {
  group('receipt adjustments', () {
    test('discount and voucher are read as separate negative lines', () {
      final result = parseReceiptLines(<String>[
        'NASI AYAM 10.00',
        'TEH AIS 5.00',
        'Discount 2.00',
        'Voucher RM3.00',
        'Total Paid 10.00',
      ]);

      expect(result.items.map((i) => i.itemName), ['NASI AYAM', 'TEH AIS']);
      final kinds = result.adjustments.map((a) => a.kind).toList();
      expect(kinds, [
        ReceiptAdjustmentKind.discount,
        ReceiptAdjustmentKind.voucher,
      ]);
      expect(result.adjustments.map((a) => a.amount), [-2.0, -3.0]);
      expect(result.adjustmentsTotal, -5.0);
      expect(result.totalPaid, 10.0);
    });

    test('shipping fee and shipping discount cancel each other', () {
      final result = parseReceiptLines(<String>[
        'LIPSTICK MATTE 20.00',
        'Shipping Fee 5.00',
        'Shipping Discount 5.00',
        'Total Paid 20.00',
      ]);

      expect(result.items, hasLength(1));
      expect(result.adjustments, hasLength(2));
      expect(result.adjustmentsTotal, 0.0);
      expect(
        result.items.single.price! + result.adjustmentsTotal,
        result.totalPaid,
      );
    });

    test('Total Paid wins over subtotal and a plain total', () {
      final result = parseReceiptLines(<String>[
        'BUKU NOTA 4.90',
        'Subtotal 4.90',
        'Total 4.90',
        'Total Paid 5.00',
      ]);

      expect(result.totalPaid, 5.0);
      expect(result.items, hasLength(1));
    });

    test('a receipt without Total Paid reports null', () {
      final result = parseReceiptLines(<String>['SHAMPOO 12.90']);
      expect(result.totalPaid, isNull);
      expect(result.adjustments, isEmpty);
    });
  });

  group('online order receipt with a Variation column', () {
    // The rows ML Kit produces for a Shopee (Scommerce) order receipt. A
    // variation printed on two lines ("Dark" / "Chocolate") and a product name
    // that wraps ("...(12g x" / "20s)") land on rows of their own, above and
    // below the row that carries the price.
    final lines = <String>[
      'Scommerce',
      'SCOMMERCE TRADING MALAYSIA SDN. BHD. 201801022237 (1284256-H)',
      'ORDER RECEIPT',
      'Customer Name: AHMAD ALI Receipt Number: SPWMS2026110437445',
      'Receipt Date: 13/11/2026',
      'Order Paid Date: 10/11/2026',
      'Payment Method: SPayLater',
      'Order Details',
      'No. Product Variation Net Product Price Qty Subtotal',
      'Dark',
      "1 Munchy's Oat Krunch Biscuit (390g) 12.00 1 12.00",
      'Chocolate',
      "Jack 'n Jill Cloud 9 Party Pack - Classic (12g x",
      '2 Classic 8.63 1 8.63',
      '20s)',
      "3 Apollo Choc Layer 3020M 8's Chocolate 4.09 1 4.09",
      'Subtotal RM 24.72',
      'Total Quantity (Active) 3 items',
      'Merchandise Subtotal 24.72',
      'Shipping Fee 4.90',
      'Shipping Discount Subtotal -4.90',
      'Total Paid RM 24.72',
    ];

    test('reads the product names without prices, quantities or variations', () {
      final names = parseReceiptLines(lines).items.map((i) => i.itemName);

      expect(names, <String>[
        "Munchy's Oat Krunch Biscuit (390g)",
        "Jack 'n Jill Cloud 9 Party Pack - Classic (12g x 20s)",
        "Apollo Choc Layer 3020M 8's Chocolate",
      ]);
    });

    test('suggests a category for every line', () {
      final categories = parseReceiptLines(
        lines,
      ).items.map((i) => i.suggestedCategoryId);

      expect(categories, everyElement('groceries'));
    });

    test('keeps the unit prices, the total and the paid date', () {
      final result = parseReceiptLines(lines);

      expect(result.items.map((i) => i.price), <double>[12.00, 8.63, 4.09]);
      expect(result.items.map((i) => i.quantity), <int>[1, 1, 1]);
      expect(result.totalPaid, 24.72);
      expect(result.purchaseDate, DateTime(2026, 11, 10));
    });

    test('a wrapped name joined to its variation on the price row', () {
      final items = parseReceiptLines(<String>[
        'No. Product Variation Price Qty Subtotal',
        'Super Long Product Name For Testing (500ml x',
        '2 6s) Blue 3.00 2 6.00',
      ]).items;

      expect(items.single.itemName, 'Super Long Product Name For Testing (500ml x 6s) Blue');
      expect(items.single.price, 3.00);
      expect(items.single.quantity, 2);
    });
  });

  group('unit price and quantity columns', () {
    test('a quantity above one gives the unit price', () {
      final item = parseReceiptLines(<String>[
        'Item Price Qty Amount',
        'MILO 3IN1 5.50 2 11.00',
      ]).items.single;

      expect(item.itemName, 'MILO 3IN1');
      expect(item.price, 5.50);
      expect(item.quantity, 2);
    });

    test('columns that do not multiply out keep the line amount', () {
      final item = parseReceiptLines(<String>[
        'TEH TARIK 2.50 3 9.00',
      ]).items.single;

      expect(item.itemName, 'TEH TARIK');
      expect(item.price, 9.00);
      expect(item.quantity, 1);
    });

    test('a short name on a plain receipt is never replaced', () {
      final items = parseReceiptLines(<String>[
        'KEDAI RUNCIT AHMAD BIN ALI SDN BHD',
        'MILO 2.50',
        'ROTI 1.20',
      ]).items;

      expect(items.map((i) => i.itemName), <String>['MILO', 'ROTI']);
    });
  });
}
