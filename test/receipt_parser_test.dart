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
}
