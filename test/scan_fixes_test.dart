import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/category_keywords.dart';
import 'package:personal_shopping_tracker/ocr/document_parser.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';
import 'package:personal_shopping_tracker/ocr/reference_number.dart';

// Every line below is invented; the shapes follow real receipts.
void main() {
  group('which number is the reference', () {
    test('the bill or invoice number wins over the other numbers', () {
      final all = findReferenceNumbers(const [
        'Tealive',
        'Bill No: 4310363531',
        'App Code: 0159450K',
        'TXN Ref: DNQM0026307094',
      ]);
      expect(all.first, '4310363531');
      expect(all, contains('DNQM0026307094'));
    });

    test('a receipt number beats an order number', () {
      final all = findReferenceNumbers(const [
        'Order No: 55512345',
        'Receipt No: 77700123',
      ]);
      expect(all.first, '77700123');
      expect(all, contains('55512345'));
    });

    test('a company registration number is not a reference', () {
      // The label stands alone; the company's number is the first thing
      // printed after it, the real invoice number comes later.
      final all = findReferenceNumbers(const [
        'Invoice No.',
        '0159450K',
        '21519',
      ]);
      expect(all.first, '21519');
    });

    test('a number with no label but the usual shape is found', () {
      final all = findReferenceNumbers(const [
        'OPTICAL SHOP',
        'CR-GMT26000613',
        'Frame 12.00',
      ]);
      expect(all.first, 'CR-GMT26000613');
    });

    test('merging keeps the first list first and drops repeats', () {
      expect(
        mergeReferences(
          const ['A1234567', 'B1234567'],
          const ['B1234567', 'C1234567'],
        ),
        ['A1234567', 'B1234567', 'C1234567'],
      );
    });
  });

  group('the Total Paid and the items', () {
    test('a wallet row under the Total is not mixed up with it', () {
      final result = parseReceiptLines(const [
        'Nasi Lemak 8.00',
        'Teh Ais 4.00',
        'Total',
        '12.00',
        'TNG eWallet',
        '12.00',
      ]);
      expect(result.totalPaid, 12.0);
      expect(result.items, hasLength(2));
    });

    test('the amount on a wallet row is the Total Paid when none is read', () {
      final result = parseReceiptLines(const [
        'Nasi Lemak 8.00',
        'Teh Ais 4.00',
        'Touch n Go eWallet 12.00',
      ]);
      expect(result.totalPaid, 12.0);
    });

    test('cash is not taken as the Total Paid', () {
      final result = parseReceiptLines(const [
        'Nasi Lemak 8.00',
        'Teh Ais 4.00',
        'Cash 20.00',
      ]);
      expect(result.totalPaid, isNot(20.0));
    });

    test('a lost decimal point is restored when the total proves it', () {
      final result = parseReceiptLines(const [
        'Roti Canai 250',
        'Teh Tarik 3.50',
        'Total 6.00',
      ]);
      expect(result.items.map((i) => i.price), [2.50, 3.50]);
      expect(result.totalPaid, 6.0);
    });

    test('a price is left alone when the total does not prove it', () {
      final result = parseReceiptLines(const [
        'Roti Canai 250',
        'Teh Tarik 3.50',
        'Total 99.00',
      ]);
      expect(result.items.first.price, isNot(2.50));
    });
  });

  group('dates and times that the camera damaged', () {
    test('a space after the slash is repaired', () {
      final result = parseReceiptLines(const [
        'Nasi Lemak 8.00',
        '11/12/ 2026 21:27',
        'Total 8.00',
      ]);
      final date = result.purchaseDate!;
      expect([date.year, date.month, date.day], [2026, 12, 11]);
      expect([date.hour, date.minute], [21, 27]);
    });

    test('a lost slash is repaired', () {
      final result = parseReceiptLines(const [
        'Nasi Lemak 8.00',
        '0612/2026 10:05',
        'Total 8.00',
      ]);
      final date = result.purchaseDate!;
      expect([date.year, date.month, date.day], [2026, 12, 6]);
    });

    test('a lost colon in the time is repaired', () {
      final result = parseReceiptLines(const [
        'Nasi Lemak 8.00',
        '07/12/2026 1807:38',
        'Total 8.00',
      ]);
      final date = result.purchaseDate!;
      expect([date.hour, date.minute], [18, 7]);
    });
  });

  group('categories', () {
    String? category(String name) => matchCategoryId(name);

    test('water and root beer are food and drink', () {
      expect(category('Mineral water'), 'food-beverages');
      expect(category('A&W Root Beer'), 'food-beverages');
    });

    test('lenses and frames are not left without a category', () {
      expect(category('R Lens'), 'health');
    });
  });

  group('a name for a payment that has no items', () {
    test('the water bill takes the name of the bill', () {
      expect(
        plainPaymentName(const [
          'SYARIKAT AIR MELAKA BERHAD',
          'BIL AIR',
          'RM15.04',
        ]),
        'Bil Air',
      );
    });

    test('a card slip takes the shop name', () {
      expect(
        plainPaymentName(const [
          'ADAPTIS',
          'TEALIVE',
          'Terminal ID: 80208385',
          'RM11.90',
        ]),
        'Tealive',
      );
    });
  });

  group('documents', () {
    test('MERCHANT COPY is not a payee', () {
      final doc = parseDocumentLines(const [
        'TEALIVE',
        'DuitNow QR',
        'RM11.90',
        'MERCHANT COPY',
        'TXN Ref: DNQM0026307094',
      ]);
      expect(doc.name, isNot(contains('COPY')));
      expect(doc.references, contains('DNQM0026307094'));
    });

    test('a shop receipt with an amount due is not a bill', () {
      final doc = parseDocumentLines(const [
        'OPTICAL SHOP',
        'Receipt No: CR-GMT26000613',
        'Frame 12.00',
        'R Lens 25.00',
        'Amount Due 37.00',
        'Cash 40.00',
        'Change 3.00',
      ]);
      expect(doc.kind, DocumentKind.payment);
    });

    test('an electricity bill with a due date is still a bill', () {
      final doc = parseDocumentLines(const [
        'TENAGA NASIONAL BERHAD',
        'Bil Elektrik',
        'Amount Due RM120.50',
        'Due Date 25/12/2026',
      ], clock: () => DateTime(2026, 12, 1));
      expect(doc.kind, DocumentKind.bill);
    });
  });

  group('other numbers kept for the duplicate check', () {
    test('the receipt keeps every number it found', () {
      final result = parseReceiptLines(const [
        'Tealive',
        'Bill No: 4310363531',
        'TXN Ref: DNQM0026307094',
        'Teh 11.90',
        'Total 11.90',
      ]);
      expect(result.referenceNumber, '4310363531');
      expect(result.otherReferences, contains('DNQM0026307094'));
    });
  });

  group('order screenshots and receipts with a quantity column', () {
    test('a Subtotal with RM is a calculation, never an item', () {
      final result = parseReceiptLines(const [
        'ORAL-B Easy Clean Toothbrush RM9.30',
        'Lalai x1',
        'Order number 587122046807607295',
        'DuitNow QR Total: RM46.57',
        'Subtotal RM49.02',
        'Delivery RM2.90',
      ]);
      expect(result.items.map((i) => i.itemName), [
        'ORAL-B Easy Clean Toothbrush',
      ]);
      expect(result.totalPaid, 46.57);
      expect(result.adjustments.map((a) => a.amount), [2.9]);
    });

    test('plural vouchers take money off, a shipping voucher too', () {
      final result = parseReceiptLines(const [
        'Subtotal RM49.02',
        'Delivery RM2.90',
        'Vouchers - RM2.45',
        'TikTok shipping vouchers - RM2.90',
        'Total: RM46.57',
      ]);
      expect(result.adjustments.map((a) => a.amount), [2.9, -2.45, -2.9]);
    });

    test(
      'a Lazada row "RM17.80 Qty: 1" is an item named by the lines above',
      () {
        final result = parseReceiptLines(const [
          'BIGbox ASIA >',
          'AIK CHEONG Cafe Art 3in1 480g (40g x',
          '12 sachets) - Chocolate',
          'Free Returns',
          'RM17.80 Qty:1',
          'Return/Refund',
          'Order Summary',
          'Subtotal(1 Item) RM17.80',
          'Shipping Fee RM4.90',
          'Item Discount -RM4.60',
          'Shipping Fee Voucher -RM4.90',
          'Coins -RM0.33',
          'Total (inclusive of tax, if any) RM12.87',
        ]);
        expect(result.items, hasLength(1));
        expect(result.items.single.itemName, contains('AIK CHEONG'));
        expect(result.items.single.itemName, contains('sachets'));
        expect(result.items.single.price, 17.80);
        expect(result.totalPaid, 12.87);
        final sum =
            result.items.single.price! +
            result.adjustments.fold<double>(0, (a, b) => a + b.amount);
        expect(sum, closeTo(12.87, 0.005));
      },
    );

    test('"x3" under a product and "RM20.90 RM17.90" is 3 at 17.90', () {
      final result = parseReceiptLines(const [
        'Mall Watsons Malaysia',
        'LUX Magical Orchid Body Wash 900ml',
        'x3',
        'RM20.90 RM17.90',
        'NANO WHITE Fresh Clarifying Whip F..',
        'X3',
        '100m RM20.90 RM14.63',
        'Merchandise Subtotal RM97.59',
        'Order Total: RM97.59',
      ]);
      expect(result.items.map((i) => i.itemName), [
        'LUX Magical Orchid Body Wash 900ml',
        'NANO WHITE Fresh Clarifying Whip F',
      ]);
      expect(result.items.map((i) => i.price), [17.90, 14.63]);
      expect(result.items.map((i) => i.quantity), [3, 3]);
    });

    test('a row with only the old price has no name and is left out', () {
      final result = parseReceiptLines(const [
        'Order Details',
        'RM39.90 RM23.94',
        'Merchandise Subtotal RM23.94',
      ]);
      expect(result.items, isEmpty);
    });

    test('the quantity column is found again from the printed subtotal', () {
      // The quantity column was lost and "53.70" was read as "53.20".
      final result = parseReceiptLines(const [
        'Product Variation Net Product Price Qty Subtotal',
        'LUX Magical Orchid Body Wash 900ml 17.90 53.20',
        'NANO WHITE Fresh Clarifying Whip Foam',
        '14.63 4389',
        'L\'Oreal Paris Elseve Shampoo 620ml',
        '23.94 23.94',
        'Subtotal RM 121.53',
        'Merchandise Subtotal 121.53',
        'Total Paid RM 121.53',
      ]);
      expect(result.items.map((i) => i.price), [17.90, 14.63, 23.94]);
      expect(result.items.map((i) => i.quantity), [3, 3, 1]);
      expect(result.totalPaid, 121.53);
    });

    test('a unit price that does not fit the subtotal is not changed', () {
      final result = parseReceiptLines(const [
        'Product Net Price Qty Subtotal',
        'Soap 17.90 53.20',
        'Merchandise Subtotal 53.20',
        'Total Paid 53.20',
      ]);
      expect(result.items.single.price, 53.20);
      expect(result.items.single.quantity, 1);
    });

    test('pictures of one order are joined without counting a row twice', () {
      const item = ScannedItem(
        itemName: 'LUX Body Wash 900ml',
        price: 17.9,
        quantity: 3,
      );
      final top = const ReceiptScanResult(
        items: [item],
        purchaseDate: null,
        adjustments: [
          ReceiptAdjustment(
            kind: ReceiptAdjustmentKind.shippingFee,
            label: 'Shipping Fee',
            amount: 7,
          ),
        ],
      );
      final bottom = const ReceiptScanResult(
        items: [item],
        purchaseDate: null,
        adjustments: [
          ReceiptAdjustment(
            kind: ReceiptAdjustmentKind.shippingFee,
            label: 'Shipping Fee',
            amount: 7,
          ),
        ],
        totalPaid: 60.7,
        referenceNumber: 'AB12345678',
      );
      final merged = mergeReceiptScans([top, bottom]);
      expect(merged.items, hasLength(1));
      expect(merged.adjustments, hasLength(1));
      expect(merged.totalPaid, 60.7);
      expect(merged.referenceNumber, 'AB12345678');
    });

    test('two equal rows in the same picture both stay', () {
      const item = ScannedItem(itemName: 'Teh Ais', price: 2.5);
      final merged = mergeReceiptScans(const [
        ReceiptScanResult(items: [item, item], purchaseDate: null),
      ]);
      expect(merged.items, hasLength(2));
    });
  });

  group('who a transfer was sent to', () {
    test('Transfer To is the payee, not the item', () {
      final doc = parseDocumentLines(const [
        'BSN',
        'Amount',
        'RM 32.98',
        'Transaction Status',
        'Successful',
        'Reference ID',
        'QR202612160217239',
        'Date',
        '16 December 2026, 11:16 AM',
        'Transfer To',
        'AHMAD BIN ALI',
      ]);
      expect(doc.payee, 'AHMAD BIN ALI');
      expect(doc.nameIsPayee, isTrue);
    });

    test('Recipient Name is the payee', () {
      final doc = parseDocumentLines(const [
        'Maybank',
        'Scan & Pay',
        'Reference ID',
        '364721699Q',
        'Recipient Name',
        'AHMAD BIN ALI',
        'Amount',
        'RM 21.73',
      ]);
      expect(doc.payee, 'AHMAD BIN ALI');
      expect(doc.nameIsPayee, isTrue);
    });

    test('a shop is still the name, not a payee', () {
      final doc = parseDocumentLines(const [
        'DuitNow QR',
        'Amount',
        'RM 5.00',
        'Merchant',
        'GRAB Malaysia',
        'Reference ID',
        '261211090045934943167',
      ]);
      expect(doc.name, 'GRAB Malaysia');
      expect(doc.payee, isNull);
      expect(doc.nameIsPayee, isFalse);
    });

    test('the picture is kept with the document', () {
      final doc = parseDocumentLines(const ['Amount', 'RM 5.00']);
      expect(doc.withImage('a.png').imagePath, 'a.png');
      expect(doc.imagePath, isNull);
    });
  });

  group('restaurant and optical receipts', () {
    test('a price per weight in a name is not a date', () {
      final result = parseReceiptLines(const [
        'Qty Item Price',
        '1 Beef Stock (3.25/50gram) 14.92',
        '1 Mineral Water (4.00/ea) 4.00',
      ]);
      expect(result.items.map((i) => i.price), [14.92, 4.00]);
    });

    test('a letter that is a picture of a Chinese character is dropped', () {
      final result = parseReceiptLines(const [
        'k Beef Stock 14.92',
        'i Mineral Water 4.00',
      ]);
      expect(result.items.map((i) => i.itemName), [
        'Beef Stock',
        'Mineral Water',
      ]);
    });

    test('tax, service charge and rounding that lost their decimals', () {
      final result = parseReceiptLines(const [
        'Beef Stock (3.25/50gram) 14.92',
        'Mineral Water (4.00/ea) 4.00',
        'Subtotal 18 92',
        'SST (6%) I14',
        "SERVICE CHARGE (2'%) 038",
        'Bill rounding 0.01',
        'Total (MYR) 20.45',
        'DUIT NOW 20.45',
      ]);
      expect(result.totalPaid, 20.45);
      final sum =
          result.items.fold<double>(0, (a, i) => a + i.price! * i.quantity) +
          result.adjustments.fold<double>(0, (a, b) => a + b.amount);
      expect(sum, closeTo(20.45, 0.005));
      final labels = result.adjustments.map((a) => a.label.toLowerCase());
      expect(labels.any((l) => l.contains('sst')), isTrue);
      expect(labels.any((l) => l.contains('service')), isTrue);
    });

    test('a garbled invoice label still gives the number', () {
      expect(
        findReferenceNumber(const ['ivoice ho 21519', 'Cashier: Admin']),
        '21519',
      );
    });

    test('a name with no price gets the amount the subtotal leaves over', () {
      final result = parseReceiptLines(const [
        'Description Amount',
        'Frame P28 FR',
        'R Lens 1.56 BLUE FILTER 25.00',
        'Subtotal RM37.00',
        'Total Bill Amount RM37.00',
      ]);
      expect(result.items.map((i) => i.itemName), [
        'Frame P28 FR',
        'R Lens 1.56 BLUE FILTER',
      ]);
      expect(result.items.map((i) => i.price), [12.0, 25.0]);
    });

    test('a shop line over an item is not given a price', () {
      final result = parseReceiptLines(const [
        'Watsons Malaysia >',
        'Soap Bar RM9.30',
        'Subtotal RM30.00',
        'Total RM30.00',
      ]);
      expect(result.items.map((i) => i.itemName), ['Soap Bar']);
    });

    test('two names with no price are left alone', () {
      final result = parseReceiptLines(const [
        'Frame P28 FR',
        'R Lens BLUE FILTER 25.00',
        'Coating HARD',
        'Case SMALL BLACK 5.00',
        'Subtotal RM60.00',
        'Total RM60.00',
      ]);
      expect(result.items, hasLength(2));
    });
  });
}
