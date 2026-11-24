import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';

/// Shopee-style "Order Details" screen. Every date is labelled; the purchase
/// is the order time, not the ship or completed time.
const List<String> _shopeeOrderDetails = <String>[
  'Order Completed',
  'Order ID 250528KJ7XQ2PM',
  'Lip Tint Velvet Matte RM15.90',
  'Order Total RM15.90',
  'Order Time 28-05-2026 14:32',
  'Payment Time 28-05-2026 14:33',
  'Ship Time 29-05-2026 10:05',
  'Completed Time 02-06-2026 18:20',
];

void main() {
  group('purchase date ranking', () {
    test('Order Paid Date wins over an earlier Receipt Date', () {
      final result = parseReceiptLines(<String>[
        'KEDAI BUKU SEMESTA',
        'Receipt Date: 02/06/2026',
        'BUKU NOTA A4 4.90',
        'Order Paid Date: 28/05/2026',
        'Total Paid 4.90',
      ]);

      expect(result.purchaseDate, DateTime(2026, 5, 28));
      // No time was printed, so none is invented.
      expect(result.purchaseDateHasTime, isFalse);
      expect(result.items.single.itemName, 'BUKU NOTA A4');
    });

    test('Order Paid Date wins when it is printed first', () {
      final date = findPurchaseDateDetail(<String>[
        'Order Paid Date: 28/05/2026',
        'Receipt Date: 02/06/2026',
      ]);

      expect(date!.date, DateTime(2026, 5, 28));
    });

    test('Shopee-style Order Time is the purchase date and time', () {
      final date = findPurchaseDateDetail(_shopeeOrderDetails);

      expect(date!.date, DateTime(2026, 5, 28, 14, 32));
      expect(date.hasTime, isTrue);
      expect(
        parseReceiptLines(_shopeeOrderDetails).purchaseDate,
        DateTime(2026, 5, 28, 14, 32),
      );
    });

    test('a label on the line above the date is used', () {
      final date = findPurchaseDateDetail(<String>[
        'Receipt Date',
        '02/06/2026',
        'Order Paid Date',
        '28/05/2026',
      ]);

      expect(date!.date, DateTime(2026, 5, 28));
    });

    test('an unlabelled date beats a receipt or delivery date', () {
      final date = findPurchaseDateDetail(<String>[
        'Delivery Date 03/06/2026',
        '27/05/2026 13:10',
      ]);

      expect(date!.date, DateTime(2026, 5, 27, 13, 10));
    });

    test('without labels the first valid date is kept', () {
      final date = findPurchaseDateDetail(<String>[
        'DATE: 12/03/2024 13:45',
        '15/03/2024',
      ]);

      expect(date!.date, DateTime(2024, 3, 12, 13, 45));
      expect(date.hasTime, isTrue);
    });

    test('only a receipt date is still used as a fallback', () {
      final date = findPurchaseDateDetail(<String>['Receipt Date: 02/06/2026']);

      expect(date!.date, DateTime(2026, 6, 2));
    });

    test('a date in the future is rejected even with a purchase label', () {
      final future = DateTime.now().add(const Duration(days: 30));
      final text =
          '${future.day.toString().padLeft(2, '0')}/'
          '${future.month.toString().padLeft(2, '0')}/${future.year}';
      final date = findPurchaseDateDetail(<String>[
        'Order Date $text',
        'Receipt Date: 02/06/2026',
      ]);

      expect(date!.date, DateTime(2026, 6, 2));
    });

    test('a 12-hour time is read as 24-hour time', () {
      expect(
        findPurchaseDateDetail(<String>['Paid 28/05/2026 2:32 PM'])!.date,
        DateTime(2026, 5, 28, 14, 32),
      );
      expect(
        findPurchaseDateDetail(<String>['Paid 28/05/2026 12:05 AM'])!.date,
        DateTime(2026, 5, 28, 0, 5),
      );
    });

    test('findPurchaseDate keeps returning only the date', () {
      expect(findPurchaseDate(<String>['05/01/2024']), DateTime(2024, 1, 5));
      expect(findPurchaseDate(<String>['45/45/2024']), isNull);
    });
  });
}
