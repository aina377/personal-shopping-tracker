import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';

/// Rows ML Kit produces for a Shopee checkout: the item list.
const List<String> itemsScreenshot = <String>[
  '5:41 4G 31',
  'Checkout',
  'NIK AINA NASHUHA BINTI... (+60) 11-6109 1238',
  '4408, Jalan Merlimau Permai 14, Taman Merlimau',
  'Permai',
  'Jasin, Melaka, 77300',
  'Mall Watsons Malaysia',
  "watsons OFFICIAL STORE L'Oreal Paris Elseve Hyaluron Night Cream 15...",
  'ELSEVE',
  'HYALURON',
  'RM14.31 RM17.90 x1',
  'Allergy Care RM2.00 x1',
  'Protect yourself against allergies and side-effects! Learn more',
  'watsons OFFICIAL STORE FEBREZE Multisurface Spray Mystique 370ML',
  'FABRIC REFRESHER',
  'RM11.40 RM14.25 x1',
  'Shop Voucher Select or enter code',
  'Message for Seller Please leave a message',
  'Shipping Option View All',
  'Get by 27 Nov RM5.19',
  'Doorstep Delivery',
  'Lockers Free',
  'Total RM30.90 Place Order',
  'Saved RM6.44',
];

/// Rows of the same checkout scrolled to the payment details.
const List<String> paymentScreenshot = <String>[
  'Checkout',
  'NIK AINA NASHUHA BINTI... 4408, Jalan Merlimau Per...',
  'Redeem 2 Shopee Coins',
  'Payment Methods View All',
  'ShopeePay',
  'SPayLater (RM2,982.19)',
  'RM30.90 x 1 mth Recommended RM10.30 x 3 mth',
  '1 Month, 0% 0% Instalment',
  'RM5.61 x 6 mth RM3.03 x 12 mth',
  '1.5%/month 1.5%/month',
  'ShopeePay Balance (RM10.00) Top Up',
  'Credit / Debit Card Add Card',
  'Payment Details',
  'Merchandise Subtotal RM32.15',
  'Shipping Subtotal (excl. sst) RM4.90',
  'Shipping Fee SST RM0.29',
  'Promo Discount Subtotal -RM6.44',
  'Total Payment RM30.90',
  'Sales Tax on LVG included, where applicable',
  'Total RM30.90 Place Order',
  'Saved RM6.44',
];

void main() {
  group('checkout screenshots', () {
    test('the item list gives every product with its price and quantity', () {
      final result = parseCheckoutLines(itemsScreenshot);

      expect(result.items.map((i) => i.itemName), <String>[
        "L'Oreal Paris Elseve Hyaluron Night Cream 15",
        'FEBREZE Multisurface Spray Mystique 370ML',
      ]);
      expect(result.items.map((i) => i.price), <double>[14.31, 11.40]);
      expect(result.items.map((i) => i.quantity), <int>[1, 1]);
    });

    test('the payment screenshot gives the total and no items', () {
      final result = parseCheckoutLines(paymentScreenshot);

      expect(result.items, isEmpty);
      expect(result.totalPayable, 30.90);
    });

    test('both screenshots together: items, total and the difference', () {
      final merged = CheckoutScanResult.merge([
        parseCheckoutLines(itemsScreenshot),
        parseCheckoutLines(paymentScreenshot),
      ]);

      expect(merged.items, hasLength(2));
      expect(merged.totalPayable, 30.90);
      expect(merged.itemsTotal, closeTo(25.71, 0.001));
      // The RM5.19 shipping is what the list is missing.
      expect(merged.totalPayable! - merged.itemsTotal, closeTo(5.19, 0.001));
    });

    test('the same screenshot twice does not double the items', () {
      final merged = CheckoutScanResult.merge([
        parseCheckoutLines(itemsScreenshot),
        parseCheckoutLines(itemsScreenshot),
      ]);

      expect(merged.items, hasLength(2));
    });

    test('a quantity above one is read', () {
      final result = parseCheckoutLines(<String>[
        'Milo 3in1 Activ-Go Catch-Up 18 sticks',
        'RM15.90 x2',
      ]);

      expect(result.items.single.quantity, 2);
      expect(result.items.single.price, 15.90);
    });

    test('a price tag without a quantity marker is not a checkout item', () {
      final result = parseCheckoutLines(<String>['MILO 1KG', 'RM 25.90']);

      expect(result.items, isEmpty);
    });
  });
}
