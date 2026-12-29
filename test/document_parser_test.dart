import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/document_parser.dart';

// The lines below are typed from real screenshots of Malaysian payment apps,
// one text row per line as the recogniser returns them. Names, addresses and
// account numbers are replaced, and every date is in 2026 (the clock below).
final DateTime _today = DateTime(2026, 12, 25);
DateTime _clock() => _today;

ScannedDocument _read(List<String> lines, {double? mainPrice}) =>
    parseDocumentLines(lines, clock: _clock, mainPrice: mainPrice);

void main() {
  group('payments', () {
    test('Lazada transaction details: amount at the top, product and ids', () {
      final doc = _read([
        'Transaction Details',
        'Purchase',
        '-12.87',
        'Status Successful',
        'Payment Method DuitNow',
        'Order ID 510338489433059',
        'Product AIK CHEONG Cafe Art 3in1 480g (40g x 12 sachets) - Chocolate',
        'Merchant BIGbox ASIA',
        'Transaction ID',
        '00420990501202260923778323',
        '03059',
        'Order Time 23 Sep 2026 19:39:17',
      ]);
      expect(doc.kind, DocumentKind.payment);
      expect(doc.amount, 12.87);
      expect(doc.name, startsWith('AIK CHEONG Cafe Art 3in1'));
      expect(doc.date, DateTime(2026, 9, 23, 19, 39));
      expect(doc.hasTime, isTrue);
      expect(doc.references.first, '510338489433059');
      expect(doc.references, contains('00420990501202260923778323'));
    });

    test('Shopee payment of an instalment purchase: You Paid wins', () {
      final doc = _read([
        'Payment Details',
        'Total Rewards RM14.66',
        'Pay To TikTok Shop Seller',
        'Payment Time 26 Nov 2026, 05:31PM',
        'You Paid RM164.99',
        'Purchase Amount RM179.33',
        '8% Off, Up To RM15 - RM14.34',
        'Transaction SN ATI22nnTWv18XA',
        'Order SN 275672414536534843',
        'Payment Method SPayLater Instalment - 3 month(s)',
        'Duitnow Reference ID 20261126ARPYMYN',
        'B030OQR07459934',
      ]);
      expect(doc.kind, DocumentKind.payment);
      expect(doc.amount, 164.99);
      expect(doc.name, 'TikTok Shop Seller');
      expect(doc.date, DateTime(2026, 11, 26, 17, 31));
      expect(doc.references.first, '275672414536534843');
    });

    test('TNG QR payment: unlabelled amount, merchant and date/time', () {
      final doc = _read([
        '-RM14.40',
        'Transaction Type DuitNow QR',
        'Merchant TEALIVE',
        'Pay Via DuitNow QR',
        'Payment Details DuitNow QR - TEALIVE',
        'Payment Method eWallet Balance',
        'Date/Time 03/12/2026 16:37:20',
        'Wallet Ref 202612031011000001 0000TNGOW3MY171133575083515',
        'Status Successful',
        'Transaction No. 20261203TNGDMYNB030OQR89 386003',
      ]);
      expect(doc.amount, 14.40);
      expect(doc.name, 'TEALIVE');
      expect(doc.date, DateTime(2026, 12, 3, 16, 37));
      expect(doc.references, isNotEmpty);
    });

    test('TNG payment to Apple has no number but a merchant', () {
      final doc = _read([
        '-RM3.90',
        '+3 points',
        'Transaction Type Payment',
        'Merchant Apple Services',
        'Date/Time 12/12/2026 16:05:58',
        'Transaction No. MXL0JL4H6Ga0',
      ]);
      expect(doc.amount, 3.90);
      expect(doc.name, 'Apple Services');
      expect(doc.date, DateTime(2026, 12, 12, 16, 5));
    });

    test('Bank Islam receipt: the amount is under its label', () {
      final doc = _read([
        'RECEIPT SUMMARY',
        'Success',
        '15 Dec 2026 1:58:27MYT',
        'DuitNow QR',
        'Reference Number. 261215135741941819026',
        'DuitNow Ref Number. 20261215BIMBMYKL040OQR39723527',
        'Beneficiary Details',
        'AHMAD BIN ALI',
        'Total Amount',
        'RM 32.98',
      ]);
      expect(doc.amount, 32.98);
      expect(doc.name, 'AHMAD BIN ALI');
      expect(doc.date, DateTime(2026, 12, 15, 1, 58));
      expect(doc.references.first, '261215135741941819026');
      expect(doc.references, contains('20261215BIMBMYKL040OQR39723527'));
    });

    test(
      'RHB receipt: day name before the date, MYR, "To" on its own line',
      () {
        final doc = _read([
          '11:59AM Sunday, 02 Aug 2026',
          'Successful',
          'Reference ID',
          '20260802RHBBMYKL040OQR57246759',
          'Amount',
          'MYR 38.27',
          'To',
          'AHMAD BIN ALI',
          'Payment Type',
          'DuitNow QR P2P',
        ]);
        expect(doc.amount, 38.27);
        expect(doc.name, 'AHMAD BIN ALI');
        expect(doc.date, DateTime(2026, 8, 2, 11, 59));
        expect(doc.references.single, '20260802RHBBMYKL040OQR57246759');
      },
    );

    test('Maybank: the date shares the row with the reference label', () {
      final doc = _read([
        'Scan & Pay Successful',
        'Reference ID 22 Sep 2026, 9:52 PM',
        '364721699Q',
        'Recipient Name',
        'AHMAD BIN ALI',
        'Recipient Account Number',
        '100000000000',
        'Amount',
        'RM 21.73',
      ]);
      expect(doc.amount, 21.73);
      expect(doc.date, DateTime(2026, 9, 22, 21, 52));
      expect(doc.references, contains('364721699Q'));
      expect(doc.name, 'AHMAD BIN ALI');
    });

    test('BSN receipt with a written-out month', () {
      final doc = _read([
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
      expect(doc.amount, 32.98);
      expect(doc.date, DateTime(2026, 12, 16, 11, 16));
      expect(doc.references.single, 'QR202612160217239');
    });

    test('Malay water bill payment', () {
      final doc = _read([
        'Bil Air',
        'Pembayaran Berjaya',
        'Id Transaksi Nombor Rujukan',
        '2605011945010166 MYSAMB2026050119',
        '4459045ACU7',
        'Tarikh & Masa Nama Bank',
        '01/05/2026, 19:45:01 Bank Islam Malaysia Berhad',
        'No. Akaun Air Jumlah (Rm)',
        '21770587-50106655 13.16',
        'Jumlah Keseluruhan (Rm)',
        '13.16',
      ]);
      expect(doc.kind, DocumentKind.payment);
      expect(doc.amount, 13.16);
      expect(doc.date, DateTime(2026, 5, 1, 19, 45));
      expect(doc.references, contains('2605011945010166'));
      expect(doc.references, contains('MYSAMB2026050119'));
    });

    test('TNB payment receipt', () {
      final doc = _read([
        'Payment Successful',
        'TRANSACTION DATE & TIME',
        '01 May 2026 07:43 PM',
        'REFERENCE NUMBER',
        'MYTN260538692643',
        'BANK REFERENCE',
        '2605011942170882',
        'ACCOUNT NUMBER AMOUNT (RM)',
        '210121392703 79.5',
        'Total Paid (RM)',
        '79.50',
      ]);
      expect(doc.amount, 79.50);
      expect(doc.date, DateTime(2026, 5, 1, 19, 43));
      expect(doc.references.first, 'MYTN260538692643');
    });

    test(
      'ShopeeFood e-receipt: the item row names it, fees are not counted',
      () {
        final doc = _read([
          'Order Time: 12/12/2026 12:51',
          'Receipt Summary',
          'Ayam Penyet Hikmah - Merlimau',
          'Order Delivered Time: 12/12/2026 13:07',
          'Order ID: 3386347913704448743',
          '1 x Nasi Ayam Geprek RM10.50',
          'Subtotal [1 item (s)] RM10.50',
          'Delivery Fee RM1.00',
          'Delivery Discount Subtotal -RM1.00',
          'Shopee Coins Subtotal -RM0.39',
          'Total (INCL. TAX) RM10.11',
          'Payment Method SPayLater',
        ]);
        expect(doc.amount, 10.11);
        expect(doc.name, 'Nasi Ayam Geprek');
        expect(doc.date, DateTime(2026, 12, 12, 12, 51));
        expect(doc.references.single, '3386347913704448743');
      },
    );

    test('Foodpanda order: a total whose label names a tax, no year', () {
      final doc = _read([
        'Order #s2dl-2631-iq1h',
        'Delivered on 29 Jul 14:57',
        'Order from',
        'Pizza Hut Delivery (Merlimau)',
        '1x Regular Fun 5 Flavours Pizza (Buy 1... RM 37.08',
        'Subtotal RM 37.08',
        'Delivery fee RM 1.29',
        'Packaging fee RM 2.65',
        'Platform Fee RM 1.10',
        'Incl. SST where applicable RM 1.76',
        'Voucher: syok10 - RM 10.00',
        'Total (inclusive of SST where applic... RM 32.12',
        'Paid with',
        'Online payment RM 32.12',
      ]);
      expect(doc.amount, 32.12);
      expect(doc.name, startsWith('Regular Fun 5 Flavours Pizza'));
      expect(doc.date, DateTime(2026, 7, 29, 14, 57));
      expect(doc.notes, contains(DocumentNote.yearAssumed));
      expect(doc.references.single, 's2dl-2631-iq1h');
    });

    test('Lazada order summary: the total beats the discount lines', () {
      final doc = _read([
        'Subtotal(1 Item) RM17.80',
        'Shipping Fee RM4.90',
        'Item Discount -RM4.60',
        'Shipping Fee Voucher -RM4.90',
        'Coins -RM0.33',
        'Total (inclusive of tax, if any) RM12.87',
        'Paid by Transaction Details',
        'DuitNow QR RM12.87',
        'Order No. 510338489433059 Copy',
        'Placed on 23 Sep 2026 19:38:41',
        'Paid on 23 Sep 2026 19:39:17',
        'Completed on 29 Sep 2026 15:12:41',
      ]);
      expect(doc.amount, 12.87);
      expect(doc.date, DateTime(2026, 9, 23, 19, 38));
      expect(doc.references.single, '510338489433059');
    });

    test('Shopee receipt: the paid date beats the receipt date', () {
      final doc = _read([
        'Receipt Number: 260701GP44NDQY',
        'Receipt Date: 19/07/2026',
        'Order SN: 260701GP44NDQY',
        'Order Paid Date: 01/07/2026',
        'Payment Method: SPayLater',
        'No. Product Variation Net Product Price Qty Subtotal',
        '1 LUX Magical Orchid Body Wash 900ml 17.90 3 53.70',
        'Subtotal RM 121.53',
        'Merchandise Subtotal 121.53',
        'Shipping Fee 7.00',
        'Shipping Discount Subtotal -7.00',
        'Total Paid RM 121.53',
      ]);
      expect(doc.amount, 121.53);
      expect(doc.date, DateTime(2026, 7, 1));
      expect(doc.hasTime, isFalse);
      expect(doc.references.single, '260701GP44NDQY');
    });

    test('TikTok Shop receipt: grand total and the sold-by shop', () {
      final doc = _read([
        'Order Receipt',
        'Receipt Number : 20261114-587122046807607295',
        'Receipt Date : 14 November 2026, 14:32',
        'Sold By',
        'Watsons Malaysia',
        'Order Number : 587122046807607295',
        'Order Date : 11 November 2026, 19:09',
        'Subtotal RM49.02',
        'Delivery RM2.90',
        'Vouchers - RM2.45',
        'TikTok shipping vouchers - RM2.90',
        'Grand total (includes VAT) RM46.57',
      ]);
      expect(doc.amount, 46.57);
      expect(doc.name, 'Watsons Malaysia');
      expect(doc.date, DateTime(2026, 11, 11, 19, 9));
      // The receipt number comes first, then the order number it contains.
      expect(doc.references.first, '20261114-587122046807607295');
      expect(doc.references, contains('587122046807607295'));
    });

    test('Agoda through TNG: a merchant name with a full stop', () {
      final doc = _read([
        '-RM138.88',
        '+138 points',
        'Merchant Agoda Company Pte. Ltd.',
        'Date/Time 13/12/2026 14:37:23',
        'Status Successful',
        'Transaction No. 3624254481',
      ]);
      expect(doc.amount, 138.88);
      expect(doc.name, startsWith('Agoda Company'));
    });

    test('redBus ticket: total amount and the booking reference', () {
      final doc = _read([
        'Merlimau > Kuala Lumpur',
        'Booking Reference No : K2W7H',
        'Thursday, 17 December 2026, 09:00',
        'Terminal Ticket Number : MYG26120049241',
        'Total Amount : MYR 18.72',
      ]);
      expect(doc.amount, 18.72);
      expect(doc.date, DateTime(2026, 12, 17, 9));
      expect(doc.references.first, 'K2W7H');
    });

    test(
      'Easybook order: no price, only points, so the amount is left empty',
      () {
        final doc = _read([
          'Purchase Date: 25 Dec 2026 07:01 PM',
          'Cart ID: BUS3021cac66ddb4db98',
          'Order Code: EBMY-ON-2612244402',
          'Departure Time: 26 Dec 2026 - 20:00',
          'Current Transaction easiPoint: 301.67',
          'Executable easiPoint: 52.33',
        ]);
        expect(doc.amount, isNull);
        expect(doc.notes, contains(DocumentNote.amountMissing));
        expect(doc.date, DateTime(2026, 12, 25, 19, 1));
        expect(doc.references.first, 'EBMY-ON-2612244402');
      },
    );

    test('the largest printed price is used when nothing is labelled', () {
      final doc = _read(['Some shop', 'thank you'], mainPrice: 7.5);
      expect(doc.amount, 7.5);
      expect(doc.notes, contains(DocumentNote.dateMissing));
    });

    test('a date in the future is not a payment date', () {
      final doc = _read(['Paid on 30 Dec 2026', 'Total Paid RM5.00']);
      expect(doc.date, isNull);
      expect(doc.notes, contains(DocumentNote.dateMissing));
    });

    test('an unreadable page gives an empty result', () {
      expect(_read(['hello', 'world']).isEmpty, isTrue);
    });
  });

  group('instalments', () {
    List<String> shopeeParts(int from, int to) => [
      for (var n = from; n <= to; n++) ...[
        '[$n/12] ${n == 1 ? 'Paid' : 'Unpaid'} '
            '${n == 12 ? 'RM63.09' : 'RM63.11'}',
        'Due Date 01 ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][n - 1]} 2027',
      ],
    ];

    final header = [
      'Instalment Details',
      'RM 757.30',
      'Transfer Details',
      'Paid by SPayLater Instalment',
      'Period 12',
      'Products Honor 50/70 (8+2ram256gb 5G) 100% Original Demoused Conditi...',
      'Transaction ID 2238192014560377916',
      'Order ID 261129JAG88XFQ',
      'Last Paid On 23 Dec 2026 16:43',
    ];

    test('Shopee instalment, all 12 parts: starts at the first unpaid one', () {
      final doc = _read([...header, ...shopeeParts(1, 12)]);
      expect(doc.kind, DocumentKind.instalment);
      expect(doc.amount, 63.11);
      expect(doc.date, DateTime(2027, 2, 1));
      expect(doc.endDate, DateTime(2027, 12, 1));
      expect(doc.name, startsWith('Honor 50/70'));
      expect(doc.notes, contains(DocumentNote.roundingIgnored));
      expect(doc.notes, contains(DocumentNote.startFromUnpaid));
      expect(doc.notes, isNot(contains(DocumentNote.endEstimated)));
      expect(doc.references.first, '261129JAG88XFQ');
    });

    test('Shopee instalment cut off after part 4: the end is worked out', () {
      final doc = _read([...header, ...shopeeParts(1, 4)]);
      expect(doc.date, DateTime(2027, 2, 1));
      expect(doc.endDate, DateTime(2027, 12, 1));
      expect(doc.notes, contains(DocumentNote.endEstimated));
    });

    test('TikTok PayLater statement: one part, its own due date', () {
      final doc = _read([
        'January statement',
        'Amount due Unbilled',
        'RM5.32 Hide details',
        'Due date Jan 10, 2027',
        'Total statement RM5.32',
        'Principal RM5.32',
        'All transactions',
        'Statement period: Dec 1, 2026 - Dec 31, 2026',
        '[1/3]Cermin Mata Logam Berbentuk Berlian Fesyen -... RM5.32',
        'Dec 21',
      ]);
      expect(doc.kind, DocumentKind.instalment);
      expect(doc.amount, 5.32);
      expect(doc.date, DateTime(2027, 1, 10));
      expect(doc.endDate, DateTime(2027, 3, 10));
      expect(doc.name, 'Cermin Mata Logam Berbentuk Berlian Fesyen');
      expect(doc.notes, contains(DocumentNote.endEstimated));
    });

    test('month end: the 31st moves to the last day of a shorter month', () {
      expect(addMonths(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
      expect(addMonths(DateTime(2027, 11, 15), 3), DateTime(2028, 2, 15));
    });
  });

  group('bills and subscriptions', () {
    test('TNB bill: amount due and the last day to pay', () {
      final doc = _read([
        'TENAGA NASIONAL BERHAD',
        'Tarikh Bil 10.05.2026',
        'Jumlah Perlu Dibayar RM 278.60',
        'Tarikh Bayaran Akhir 09.06.2026',
      ]);
      expect(doc.kind, DocumentKind.bill);
      expect(doc.amount, 278.60);
      expect(doc.date, DateTime(2026, 6, 9));
      expect(doc.endDate, isNull);
      expect(doc.name, 'TNB electricity bill');
    });

    test('loan letter: monthly payment, start date and number of months', () {
      final doc = _read([
        'Bayaran Bulanan RM 450.00',
        'Tarikh Mula 01/01/2027',
        'Tempoh 60 bulan',
      ]);
      expect(doc.kind, DocumentKind.bill);
      expect(doc.amount, 450.00);
      expect(doc.date, DateTime(2027, 1, 1));
      expect(doc.endDate, DateTime(2031, 12, 1));
    });

    test('Apple invoice for a monthly plan', () {
      final doc = _read([
        'Invoice',
        '1 December 2026',
        'Order ID: MXL0HFTXGH',
        'Document: 818227572217',
        'Claude by Anthropic',
        'Claude Subscription',
        'Claude Pro - Monthly (Monthly)',
        'Renews 2 January 2027',
        'RM 99.90',
        'Inclusive of SST at 8%',
        'RM 7.40',
        'Billing and Payment',
        'Subtotal RM 92.50',
        'SST charged at 8% RM 7.40',
        'ShopeePay RM 99.90',
      ]);
      expect(doc.kind, DocumentKind.subscription);
      expect(doc.amount, 99.90);
      expect(doc.name, 'Claude Pro');
      expect(doc.date, DateTime(2026, 12, 1));
      expect(doc.references, contains('MXL0HFTXGH'));
      expect(doc.references, contains('818227572217'));
    });

    test('iCloud invoice', () {
      final doc = _read([
        'Invoice',
        '30 October 2026',
        'Order ID: MXL0BXTFHN',
        'iCloud',
        'iCloud+ with 50 GB (Monthly)',
        'Renews 13 November 2026',
        'RM 3.90',
        'Subtotal RM 3.61',
        'SST charged at 8% RM 0.29',
      ]);
      expect(doc.kind, DocumentKind.subscription);
      expect(doc.amount, 3.90);
      expect(doc.name, 'iCloud+ with 50 GB');
      expect(doc.date, DateTime(2026, 10, 30));
    });
  });

  // The lines below were read from real screenshots by the phone's ML Kit, so
  // they keep its quirks: "O" for 0, a wallet reference cut in two, and a
  // link arrow after a name. Only personal details are replaced.
  group('as the phone reads them', () {
    test("Touch 'n Go prints the points beside the amount", () {
      final doc = _read([
        '8:07 0 (70',
        'Details Split',
        '-RM1.00 +1 points',
        'Transaction Type D DuitNow QR TNGD',
        'Merchant H&KFOOD CAFE',
        'Payment Method eWallet Balance',
        'Date/Time 16/12/2026 16:07:26',
        'Wallet Ref',
        'Y171133580964472',
        'Status Successful',
      ]);
      expect(doc.amount, 1.0);
      expect(doc.name, 'H&KFOOD CAFE');
      expect(doc.hasTime, isTrue);
    });

    test('the letter O in "O points" does not hide the amount', () {
      final doc = _read([
        'Details',
        '-RM25.00 O points',
        'Transaction Type D DuitNow Transfer',
        'Transfer To',
        'Friend Name',
        'Date/Time 20/12/2026 17:46:41',
        '20261220111217000101001711335842',
        'Wallet Ref',
        '30072',
      ]);
      expect(doc.amount, 25.0);
      expect(doc.name, 'Friend Name');
      // The two halves of the wrapped wallet reference are one number.
      expect(doc.references, contains('2026122011121700010100171133584230072'));
    });

    test('Bank Islam: the recipient is on the line under the heading', () {
      final doc = _read([
        'RECEIPT',
        'Success',
        '21 Dec 2026 01:16:30 PM',
        'Fund Transfer',
        'Reference Number: 261221131630946491008',
        'Recipient Details',
        'Some Person Binti Someone',
        'Total Amount',
        'RM 29.00',
      ]);
      expect(doc.name, 'Some Person Binti Someone');
      expect(doc.amount, 29.0);
    });

    test('Bank Islam FPX: the seller is on the line under the label', () {
      final doc = _read([
        'RECEIPT',
        'Success',
        '14 Dec 2026 05:47:54 PM',
        'FPX Payment',
        'Reference Number: 261214174754940528846',
        'Seller',
        'IBIBO Group Sdn Bhd 01',
        'Seller Order Number.',
        '1574545217',
        'Total Amount',
        'RM 17.92',
      ]);
      expect(doc.name, 'IBIBO Group Sdn Bhd 01');
      expect(doc.references, contains('1574545217'));
    });

    test('a link arrow and the tax note are not part of the name', () {
      final apple = _read([
        'Details Split',
        '-RM3.90 +3 points',
        'Merchant Apple Services >',
        'Date/Time 12/12/2026 16:05:58',
        'Status Successful',
      ]);
      expect(apple.name, 'Apple Services');

      final icloud = _read([
        'Invoice',
        '30 October 2026',
        'Order ID: MXL0BXTFHN',
        'iCloud RM 3.90',
        'iCloud+ with 50 GB (Monthly) Inclusive of \$ST at 8%',
        'Renews 13 November 2026 RM 0.29',
        'Subtotal RM 3.61',
        'SST charged at 8% RM 0.29',
        'ShopeePay RM 3.90',
      ]);
      expect(icloud.name, 'iCloud+ with 50 GB');
    });

    test('"Item Discount" is not the name of what was bought', () {
      final doc = _read([
        'Order Summary',
        'Subtotal(2 Items) RM36.80',
        'Item Discount -RM6.97',
        'Total (inclusive of tax, if any) RM29.53',
        'Order No. 456228119533059 Copy',
        'Paid on 25 Nov 2024 22:10:58',
      ]);
      expect(doc.name, isNull);
      expect(doc.amount, 29.53);
    });
  });

  group('several pictures of one document', () {
    const order = [
      '< To review :',
      'Order Summary',
      'Subtotal(2 Items) RM36.80',
      'Item Discount -RM6.97',
      'Order No. 456228119533059 Copy',
    ];
    const payment = [
      '< Transaction Details',
      'Purchase',
      '-29.53',
      'Status Successful',
      'Order ID 456228119533059 >',
      'Product PANTENE Shampoo Daily',
      'Order Time 25 Nov 2026 22:10:07',
    ];

    test('the payment picture settles the amount the order page lacks', () {
      final doc = parseDocumentPictures([order, payment], clock: _clock);
      expect(doc.amount, 29.53);
      expect(doc.isProof, isTrue);
      expect(doc.name, 'PANTENE Shampoo Daily');
      expect(doc.date, DateTime(2026, 11, 25, 22, 10));
      expect(doc.notes, isNot(contains(DocumentNote.amountMissing)));
      // One order number, shared by both pictures, is kept once.
      expect(doc.references, ['456228119533059']);
    });

    test('the order does not matter', () {
      final doc = parseDocumentPictures([payment, order], clock: _clock);
      expect(doc.amount, 29.53);
    });

    test('one picture reads as it always did', () {
      final one = parseDocumentPictures([payment], clock: _clock);
      expect(one.amount, 29.53);
    });
  });

  group('TikTok PayLater', () {
    const order = [
      '< Order details',
      'TikTok PayLater',
      'RM15.96',
      'Product name',
      'Cermin Mata Logam',
      'Installment tenor',
      '3',
      'Transaction time',
      'Dec 21, 2026, 9:45 PM',
      'Order number',
      '587948356148627455',
    ];
    const plan = [
      '< Installment details',
      'Total amount',
      'RM15.96',
      'Installment time',
      'Dec 21, 2026, 9:45 PM',
      '1/3 installment',
      'RM5.32',
      'Due date Jan 10',
      '2/3 installment',
      'RM5.32',
      'Due date Feb 10',
      '3/3 installment',
      'RM5.32',
      'Due date Mar 10',
    ];

    test('the plan has no year: it follows the day the plan was made', () {
      final doc = _read(plan);
      expect(doc.kind, DocumentKind.instalment);
      expect(doc.amount, 5.32);
      // December 2026 plan: January is 2027.
      expect(doc.date, DateTime(2027, 1, 10));
      expect(doc.endDate, DateTime(2027, 3, 10));
      expect(doc.notes, contains(DocumentNote.yearAssumed));
    });

    test('the order page adds the product and the order number', () {
      final doc = parseDocumentPictures([order, plan], clock: _clock);
      expect(doc.kind, DocumentKind.instalment);
      expect(doc.name, 'Cermin Mata Logam');
      expect(doc.references, contains('587948356148627455'));
      expect(doc.amount, 5.32);
    });

    test('a large "RM15.96" read as "RIM15.96" is still the amount', () {
      final doc = _read(['Order details', 'TikTok PayLater', 'RIM15.96']);
      expect(doc.amount, 15.96);
    });

    test('"Product name" is a label, not the name', () {
      final doc = _read(order);
      expect(doc.name, 'Cermin Mata Logam');
      expect(doc.amount, 15.96);
    });

    test('a plan that crosses into the next year keeps counting forward', () {
      final doc = _read([
        'Installment time',
        'Nov 20, 2026, 9:45 PM',
        '1/3 installment',
        'RM10.00',
        'Due date Dec 10',
        '2/3 installment',
        'RM10.00',
        'Due date Jan 10',
        '3/3 installment',
        'RM10.00',
        'Due date Feb 10',
      ]);
      expect(doc.date, DateTime(2026, 12, 10));
      expect(doc.endDate, DateTime(2027, 2, 10));
    });
  });

  group('an instalment that is partly paid', () {
    const header = [
      'Instalment Details',
      'RM 757.30',
      'Period 12',
      'Products Honor 50/70',
      'Order ID 261129JAG88XFQ',
    ];

    test('the paid part and the day it was paid are kept', () {
      final doc = _read([
        ...header,
        'Last Paid On 23 Dec 2026 16:43',
        '[1/12] Paid RM63.11',
        'Due Date 01 Jan 2027',
        '[2/12] Unpaid RM63.11',
        'Due Date 01 Feb 2027',
        '[3/12] Unpaid RM63.11',
        'Due Date 01 Mar 2027',
      ]);
      expect(doc.date, DateTime(2027, 2, 1)); // starts at the first unpaid
      final paid = doc.paidPart!;
      expect(paid.number, 1);
      expect(paid.total, 12);
      expect(paid.amount, 63.11);
      expect(paid.paidOn, DateTime(2026, 12, 23));
      expect(doc.notes, isNot(contains(DocumentNote.earlierPaidSkipped)));
    });

    test(
      'with two paid parts only the last has a date, the other is skipped',
      () {
        final doc = _read([
          ...header,
          'Last Paid On 20 Dec 2026 10:00',
          '[1/12] Paid RM63.11',
          'Due Date 01 Nov 2026',
          '[2/12] Paid RM63.11',
          'Due Date 01 Dec 2026',
          '[3/12] Unpaid RM63.11',
          'Due Date 01 Jan 2027',
        ]);
        expect(doc.paidPart!.number, 2);
        expect(doc.paidPart!.paidOn, DateTime(2026, 12, 20));
        expect(doc.notes, contains(DocumentNote.earlierPaidSkipped));
      },
    );

    test('no paid date means nothing is offered', () {
      final doc = _read([
        'Instalment Details',
        '[1/3] Paid RM10.00',
        'Due Date 01 Nov 2026',
        '[2/3] Unpaid RM10.00',
        'Due Date 01 Dec 2026',
        '[3/3] Unpaid RM10.00',
        'Due Date 01 Jan 2027',
      ]);
      expect(doc.paidPart, isNull);
    });

    test('a plan with nothing paid has no paid part', () {
      final doc = _read([
        'Installment details',
        '1/3 installment RM5.32',
        'Due date Jan 10',
        '2/3 installment RM5.32',
        'Due date Feb 10',
      ]);
      expect(doc.paidPart, isNull);
    });
  });
}
