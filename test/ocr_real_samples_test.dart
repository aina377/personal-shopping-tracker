// Regression tests for scanning, built from what ML Kit really read from a
// Shopee order receipt and an electronic shelf label (personal lines removed).
import 'dart:io';
import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:personal_shopping_tracker/ocr/mlkit_ocr_service.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/ocr/receipt_parser.dart';

const List<List<Object>> _receipt = <List<Object>>[
  <Object>[
    "X",
    32,
    120,
    20,
    21,
    <int>[32, 120, 52, 120, 52, 141, 32, 141],
  ],
  <Object>[
    "3:09",
    60,
    34,
    53,
    19,
    <int>[60, 34, 113, 34, 113, 53, 60, 53],
  ],
  <Object>[
    "Scommerce",
    24,
    277,
    178,
    32,
    <int>[25, 277, 202, 281, 201, 309, 24, 305],
  ],
  <Object>[
    "scOMMERCE TRADING MALAYSIA SDN. BHD. 201801022237 (1284256-H)",
    24,
    314,
    390,
    9,
    <int>[24, 314, 414, 314, 414, 323, 24, 323],
  ],
  <Object>[
    "Level 25, Menara Southpoint, Mild Valley City, Medan Syed Putra Selatan, 59200 Kuala",
    24,
    327,
    426,
    10,
    <int>[24, 327, 450, 327, 450, 337, 24, 337],
  ],
  <Object>[
    "Lumpur",
    24,
    340,
    37,
    9,
    <int>[24, 340, 61, 340, 61, 349, 24, 349],
  ],
  <Object>[
    "receipt.pdf",
    110,
    121,
    329,
    22,
    <int>[110, 121, 439, 121, 439, 143, 110, 143],
  ],
  <Object>[
    "Payment Method: SPayLater",
    35,
    546,
    165,
    10,
    <int>[35, 546, 200, 546, 200, 556, 35, 556],
  ],
  <Object>[
    "Order Details",
    25,
    583,
    80,
    8,
    <int>[25, 583, 105, 583, 105, 591, 25, 591],
  ],
  <Object>[
    "No",
    25,
    607,
    11,
    7,
    <int>[25, 607, 36, 607, 36, 614, 25, 614],
  ],
  <Object>[
    "Product",
    64,
    607,
    33,
    7,
    <int>[64, 607, 97, 607, 97, 614, 64, 614],
  ],
  <Object>[
    "Munchy's Oat Krunch Biscuit (390g)",
    64,
    632,
    157,
    9,
    <int>[64, 632, 221, 632, 221, 641, 64, 641],
  ],
  <Object>[
    "lack 'n jill Cloud 9 Party Pack - Classic (12g x",
    64,
    648,
    193,
    16,
    <int>[64, 652, 257, 648, 257, 660, 64, 664],
  ],
  <Object>[
    "20s)",
    64,
    666,
    18,
    6,
    <int>[64, 666, 82, 666, 82, 672, 64, 672],
  ],
  <Object>[
    "Apollo Choc Layer 3020M 8's",
    63,
    689,
    128,
    9,
    <int>[63, 689, 191, 689, 191, 698, 63, 698],
  ],
  <Object>[
    "Drive",
    127,
    1201,
    41,
    13,
    <int>[127, 1201, 168, 1201, 168, 1214, 127, 1214],
  ],
  <Object>[
    "Receipt Date: 13/11/2026",
    285,
    431,
    145,
    14,
    <int>[285, 433, 430, 431, 430, 443, 285, 445],
  ],
  <Object>[
    "Order Paid Date: 10/11/2026",
    284,
    509,
    167,
    11,
    <int>[285, 509, 451, 510, 450, 520, 284, 519],
  ],
  <Object>[
    "Variation Net Product Price Ot",
    287,
    607,
    164,
    7,
    <int>[287, 607, 451, 607, 451, 614, 287, 614],
  ],
  <Object>[
    "Dark",
    287,
    626,
    20,
    6,
    <int>[287, 626, 307, 626, 307, 632, 287, 632],
  ],
  <Object>[
    "Chocolate",
    287,
    638,
    44,
    8,
    <int>[287, 638, 331, 638, 331, 646, 287, 646],
  ],
  <Object>[
    "Classic",
    287,
    660,
    30,
    8,
    <int>[287, 660, 317, 660, 317, 668, 287, 668],
  ],
  <Object>[
    "Chocolate",
    287,
    689,
    44,
    8,
    <int>[287, 689, 331, 689, 331, 697, 287, 697],
  ],
  <Object>[
    "12.00",
    374,
    632,
    23,
    7,
    <int>[374, 632, 397, 632, 397, 639, 374, 639],
  ],
  <Object>[
    "Shipping Fee",
    310,
    811,
    55,
    9,
    <int>[310, 811, 365, 811, 365, 820, 310, 820],
  ],
  <Object>[
    "04G 804",
    439,
    31,
    102,
    24,
    <int>[439, 37, 541, 31, 541, 49, 439, 55],
  ],
  <Object>[
    "8.63",
    376,
    660,
    18,
    8,
    <int>[376, 660, 394, 660, 394, 668, 376, 668],
  ],
  <Object>[
    "Subtotal",
    350,
    727,
    50,
    9,
    <int>[350, 727, 400, 727, 400, 736, 350, 736],
  ],
  <Object>[
    "l of 1",
    276,
    1079,
    22,
    7,
    <int>[276, 1079, 298, 1079, 298, 1086, 276, 1086],
  ],
  <Object>[
    "End of receipt",
    255,
    1089,
    61,
    9,
    <int>[255, 1089, 316, 1089, 316, 1098, 255, 1098],
  ],
  <Object>[
    "4.09",
    376,
    690,
    19,
    7,
    <int>[376, 690, 395, 690, 395, 697, 376, 697],
  ],
  <Object>[
    "Merchandise Subtotal",
    310,
    789,
    96,
    7,
    <int>[310, 789, 406, 789, 406, 796, 310, 796],
  ],
  <Object>[
    "Total Paid",
    309,
    868,
    61,
    9,
    <int>[309, 868, 370, 868, 370, 877, 309, 877],
  ],
  <Object>[
    "Total Quantity (Active)",
    349,
    739,
    122,
    11,
    <int>[349, 739, 471, 739, 471, 750, 349, 750],
  ],
  <Object>[
    "Shipping Discount Subtotal",
    310,
    832,
    119,
    9,
    <int>[310, 832, 429, 832, 429, 841, 310, 841],
  ],
  <Object>[
    "ORDER RECEIPT",
    471,
    280,
    85,
    9,
    <int>[471, 280, 556, 280, 556, 289, 471, 289],
  ],
  <Object>[
    "Share",
    419,
    1201,
    47,
    13,
    <int>[419, 1201, 466, 1201, 466, 1214, 419, 1214],
  ],
  <Object>[
    "Subtotal",
    485,
    607,
    35,
    7,
    <int>[485, 607, 520, 607, 520, 614, 485, 614],
  ],
  <Object>[
    "12.00",
    492,
    632,
    23,
    6,
    <int>[492, 632, 515, 632, 515, 638, 492, 638],
  ],
  <Object>[
    "8.63",
    494,
    660,
    18,
    7,
    <int>[494, 660, 512, 660, 512, 667, 494, 667],
  ],
  <Object>[
    ".09",
    497,
    689,
    15,
    7,
    <int>[497, 689, 512, 689, 512, 696, 497, 696],
  ],
  <Object>[
    "RM 24.72",
    480,
    727,
    55,
    8,
    <int>[480, 727, 535, 727, 535, 735, 480, 735],
  ],
  <Object>[
    "3 items",
    502,
    739,
    35,
    11,
    <int>[502, 739, 537, 739, 537, 750, 502, 750],
  ],
  <Object>[
    "24.72",
    486,
    789,
    24,
    7,
    <int>[486, 789, 510, 789, 510, 796, 486, 796],
  ],
  <Object>[
    "4.90",
    492,
    811,
    19,
    7,
    <int>[492, 811, 511, 811, 511, 818, 492, 818],
  ],
  <Object>[
    "-4.90",
    489,
    833,
    22,
    7,
    <int>[489, 833, 511, 833, 511, 840, 489, 840],
  ],
  <Object>[
    "RM 24.72",
    445,
    867,
    65,
    10,
    <int>[445, 867, 510, 867, 510, 877, 445, 877],
  ],
];

const List<List<Object>> _priceTag = <List<Object>>[
  <Object>[
    "REV",
    -4,
    758,
    59,
    55,
    <int>[14, 758, 55, 789, 37, 813, -4, 782],
  ],
  <Object>[
    "REV PWD BLUSH 004 ROSY RENDEZ",
    207,
    976,
    225,
    22,
    <int>[207, 984, 432, 976, 432, 990, 207, 998],
  ],
  <Object>[
    "RM",
    214,
    1012,
    26,
    13,
    <int>[214, 1012, 240, 1012, 240, 1025, 214, 1025],
  ],
  <Object>[
    "52.90",
    256,
    1015,
    118,
    41,
    <int>[256, 1020, 373, 1015, 374, 1051, 257, 1056],
  ],
];

class _FakeRecognizer implements TextRecognizer {
  _FakeRecognizer(this.lines);

  final List<TextLine> lines;

  @override
  Future<RecognizedText> processImage(InputImage inputImage) async {
    return RecognizedText(
      text: '',
      blocks: <TextBlock>[
        TextBlock(
          text: '',
          lines: lines,
          boundingBox: Rect.zero,
          recognizedLanguages: const <String>[],
          cornerPoints: const <Point<int>>[],
        ),
      ],
    );
  }

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One recognised line: text, left, top, width, height, then the four corners.
TextLine _line(List<Object> row) {
  final List<int> c = row[5] as List<int>;
  return TextLine(
    text: row[0] as String,
    elements: const <TextElement>[],
    boundingBox: Rect.fromLTWH(
      (row[1] as int).toDouble(),
      (row[2] as int).toDouble(),
      (row[3] as int).toDouble(),
      (row[4] as int).toDouble(),
    ),
    recognizedLanguages: const <String>[],
    cornerPoints: <Point<int>>[
      for (int i = 0; i < 8; i += 2) Point<int>(c[i], c[i + 1]),
    ],
    confidence: 1,
    angle: 0,
  );
}

/// A straight line of text turned by [degrees] around the top left of the page.
TextLine _tilted(String text, double x, double y, double degrees) {
  final double a = degrees * pi / 180;
  Point<int> turn(double px, double py) => Point<int>(
    (px * cos(a) - py * sin(a)).round(),
    (px * sin(a) + py * cos(a)).round(),
  );
  final List<Point<int>> corners = <Point<int>>[
    turn(x, y),
    turn(x + 250, y),
    turn(x + 250, y + 30),
    turn(x, y + 30),
  ];
  final int left = corners.map((p) => p.x).reduce(min);
  final int top = corners.map((p) => p.y).reduce(min);
  return TextLine(
    text: text,
    elements: const <TextElement>[],
    boundingBox: Rect.fromLTRB(
      left.toDouble(),
      top.toDouble(),
      corners.map((p) => p.x).reduce(max).toDouble(),
      corners.map((p) => p.y).reduce(max).toDouble(),
    ),
    recognizedLanguages: const <String>[],
    cornerPoints: corners,
    confidence: 1,
    angle: degrees,
  );
}

void main() {
  late File image;

  setUpAll(() {
    image = File('${Directory.systemTemp.path}/ocr_real_samples.jpg')
      ..writeAsStringSync('x');
  });

  tearDownAll(() => image.deleteSync());

  MlKitOcrService service(List<TextLine> lines) =>
      MlKitOcrService(recognizer: _FakeRecognizer(lines));

  group('Shopee order receipt', () {
    test('reads all three items and matches the total paid', () async {
      final result = await service(_receipt.map(_line).toList())
          .parseReceipt(image.path);

      expect(result.items.map((i) => i.price), <double>[12.00, 8.63, 4.09]);
      expect(result.items.last.itemName, startsWith('Apollo Choc Layer'));
      expect(result.totalPaid, 24.72);
      final double total = result.items.fold<double>(
        result.adjustmentsTotal,
        (sum, item) => sum + item.price! * item.quantity,
      );
      expect(total, closeTo(24.72, 0.001));
    });
  });

  group('shelf price label', () {
    test('reads the price and name of the label', () async {
      final item = await service(_priceTag.map(_line).toList())
          .parseSingleItem(image.path);

      expect(item.price, 52.90);
      expect(item.itemName, 'REV PWD BLUSH 004 ROSY RENDEZ');
    });

    test(
      'small print elsewhere in the photo never beats the big price',
      () async {
        final item = await service(<TextLine>[
          ..._priceTag.map(_line),
          _line(<Object>[
            'RM 10.43',
            20,
            400,
            60,
            12,
            <int>[20, 400, 80, 400, 80, 412, 20, 412],
          ]),
        ]).parseSingleItem(image.path);

        expect(item.price, 52.90);
      },
    );

    test('takes the new price, not the old one', () {
      expect(
        parseSingleItemFromLines(<String>[
          'MILO 1KG',
          'WAS RM 25.90',
          'NOW RM 19.90',
        ]).price,
        19.90,
      );
    });

    test('reads a price without cents', () {
      expect(
        parseSingleItemFromLines(<String>['BUKU NOTA A4', 'RM5']).price,
        5,
      );
    });

    test('reads cents printed apart from the ringgit', () {
      expect(
        parseSingleItemFromLines(<String>['SYAMPU 320ML', 'RM12', '90']).price,
        12.90,
      );
    });
  });

  group('receipt lines', () {
    for (final (String line, String name, double price)
        in <(String, String, double)>[
          ('BALL POINT PEN 2.50', 'BALL POINT PEN', 2.50),
          ('TEA TIME BISCUIT 4.50', 'TEA TIME BISCUIT', 4.50),
          ('DATE CRUNCH BAR 3.00', 'DATE CRUNCH BAR', 3.00),
          ('ROTI CANAI 1.5O', 'ROTI CANAI', 1.50),
          ('MILO AIS 2. 50', 'MILO AIS', 2.50),
          ('AIR MINERAL RM1', 'AIR MINERAL', 1.00),
        ]) {
      test('keeps "$line"', () {
        final items = parseReceiptLines(<String>[line]).items;
        expect(items, hasLength(1));
        expect(items.single.itemName, name);
        expect(items.single.price, price);
      });
    }

    test('still ignores date, time and loyalty point lines', () {
      final result = parseReceiptLines(<String>[
        'Date: 01/12/2026',
        'Time: 14.30',
        'Order Time 14.30',
        'Points 12.00',
        'Bonus Points 5.00',
        'Points Earned 3.00',
        'Masa: 09.15',
      ]);
      expect(result.items, isEmpty);
    });
  });

  group('bakery receipt in faded print', () {
    for (final (String subtotal, String netTotal) in <(String, String)>[
      ('sublotal 13.30', 'Net Tota 1 13.3O'),
      ('3 Siblotal 13.30', 'Net Tota1 13.3O'),
      ('8 Sublotal 13.30', 'Net 13.3O'),
    ]) {
      test('does not list "$subtotal" or "$netTotal" as items', () {
        final result = parseReceiptLines(<String>[
          'QTY LTEM RM',
          '1 Chocolate Diot 4.20',
          '1 Chicken STicE t Cheest Bun 4.20',
          'Thick Chicken Floo. BtnSpic) 4.90',
          subtotal,
          netTotal,
          'UOB DuitNow r Pay 13.30',
        ]);

        expect(result.items.map((i) => i.price), <double>[4.20, 4.20, 4.90]);
        expect(result.totalPaid, 13.30);
      });
    }

    test('keeps a price whose name was not read, for the student', () {
      final result = parseReceiptLines(<String>[
        'QTY TEM RM',
        '1 Chocolate DoI 4.20',
        '4.20',
        'Thick Chickan Fl bSicr) 4.90',
        'sublotal 13.30',
        'Net Tota 1 13.3O',
      ]);

      expect(result.items.map((i) => i.price), <double>[4.20, 4.20, 4.90]);
      expect(result.items[1].itemName, isEmpty);
    });

    test('ignores a stray amount that does not fit the total', () {
      final result = parseReceiptLines(<String>[
        'Chocolate Donut 4.20',
        '7.75',
        'Total 4.20',
      ]);

      expect(result.items, hasLength(1));
    });
  });

  test('cafe receipt lists only the drink', () {
    final result = parseReceiptLines(<String>[
      'Qty Item Price (MYR)',
      '1 Double Choc Chip Frappe 15.90',
      'Subtotal 15.90',
      r'$ST (Inclu 6%) 0.90',
      'Bill rounding O.00',
      '15.90',
      'Total (MYR)',
      '15.90',
      'Charges summary 15.00 0.90',
    ]);

    expect(result.items.single.itemName, 'Double Choc Chip Frappe');
    expect(result.totalPaid, 15.90);
  });

  for (final subtotal in <String>['Sub leta) 13.30', 'Sbletal 13.30']) {
    test('"$subtotal" is not an item', () {
      final result = parseReceiptLines(<String>[
        'Chocolate Donuz 4.20',
        'Chicken STics PSe r 4.20',
        '1 Thick Chickan F6Eun9 4.90',
        subtotal,
        'UOB DuitNow Sr Pay 13.30',
      ]);

      expect(result.items.map((i) => i.price), <double>[4.20, 4.20, 4.90]);
    });
  }

  test('online order names keep their second line', () {
    final result = parseReceiptLines(<String>[
      'No. Product Variation Net Product Price Qty Subtotal',
      'NANO WHITE Fresh Clarifying Whip Foam',
      '1 12.53 4 50.12',
      'Cleanser 100ml',
      'LUX Magical Orchid Body Wash 900ml 14.63 2 29.26',
      "L'Oreal Paris Elseve Hyaluronic Moisture",
      '3 23.93 1 23.93',
      'Shampoo 620ml',
      'Subtotal RM 103.31',
      'Total Paid RM 103.31',
    ]);

    expect(result.items.map((i) => i.itemName), <String>[
      'NANO WHITE Fresh Clarifying Whip Foam Cleanser 100ml',
      'LUX Magical Orchid Body Wash 900ml',
      "L'Oreal Paris Elseve Hyaluronic Moisture Shampoo 620ml",
    ]);
    expect(result.items.map((i) => i.quantity), <int>[4, 2, 1]);
  });

  group('deductions and charges change the total but are not items', () {
    double paid(ReceiptScanResult result) => result.items.fold<double>(
      result.adjustmentsTotal,
      (sum, item) => sum + item.price! * item.quantity,
    );

    test('petrol receipt takes off the BUDI95 subsidy and rounds', () {
      final result = parseReceiptLines(<String>[
        'Blaze 95 Pump 05',
        '17.274L 3.470 59.94',
        'BUDI95 -25 56',
        'Subtotal 34.38',
        'Rounding 0.02',
        'Total RM: 34.40',
        'Cash 50.40',
        'Change 16.00',
        'SUBSIDY PRICE RM1.990',
      ]);

      expect(result.items.single.price, 59.94);
      expect(result.adjustments.map((a) => a.amount), <double>[-25.56, 0.02]);
      expect(result.totalPaid, 34.40);
      expect(paid(result), closeTo(34.40, 0.001));
    });

    // Rows read from three photos of one grocery receipt, with words from the
    // laptop behind it joined to the item.
    for (final rows in <List<String>>[
      <String>[
        'b66 RICHOCO NABATI BITES WF RH 2.99 GEFORCI',
        'Sub Total 2.99',
        'Rounding Adjustnent RM .01',
        'NET TOTAL RM 3.00',
        'HYKASIH RM 3.00',
      ],
      <String>[
        '666 RICHOCO NABATI BITES WEF RM 2.99 GEFORCE',
        'Sub Total RM 2.99',
        'Rounding Adjustmernt RN .01',
        'NET-TOTRL RH 3.00',
        'NYKASIH RA 3.00',
      ],
      <String>[
        'b6b RICHOCO NABATI BITES WF RM 2.99 GEFORCE',
        'Sub Total RN 2.99',
        'Rounding Adjus taerit .01',
        'NET TOTAL RH 3.00',
        'MYKASIH 3.00',
      ],
    ]) {
      test('grocery receipt lists one item: ${rows.last}', () {
        final result = parseReceiptLines(rows);

        expect(result.items.single.price, 2.99);
        expect(result.totalPaid, 3.00);
      });
    }

    test('service charge and tax added on top', () {
      final result = parseReceiptLines(<String>[
        'NASI GORENG 10.00',
        'Subtotal 10.00',
        'Service Charge 10% 1.00',
        'SST 6% 0.66',
        'Total 11.66',
      ]);

      expect(result.items, hasLength(1));
      expect(paid(result), closeTo(11.66, 0.001));
    });

    test('tax already inside the price is not added again', () {
      final result = parseReceiptLines(<String>[
        'FRAPPE 15.90',
        'SST (Inclu. 6%) 0.90',
        'Total 15.90',
      ]);

      expect(result.adjustments, isEmpty);
    });

    test('rounding down, a fee and a deduction with a minus after it', () {
      final result = parseReceiptLines(<String>[
        'ROTI 10.00',
        'Platform Fee 1.00',
        'MEMBER PROMO 2.00-',
        'Rounding 0.02',
        'Total 8.98',
      ]);

      expect(result.items, hasLength(1));
      expect(paid(result), closeTo(8.98, 0.001));
    });

    test('a discount printed twice is taken once', () {
      final result = parseReceiptLines(<String>[
        'ROTI 10.00',
        'Discount -2.00',
        'Total Discount -2.00',
        'Total 8.00',
      ]);

      expect(paid(result), closeTo(8.00, 0.001));
    });
  });

  group('the difference from the subtotal to the total is counted', () {
    double paid(ReceiptScanResult result) => result.items.fold<double>(
      result.adjustmentsTotal,
      (sum, item) => sum + item.price! * item.quantity,
    );

    for (final rounding in <String>['Round ing 0.02', 'Rcund1ng', '']) {
      test('petrol rounding read as "$rounding"', () {
        final result = parseReceiptLines(<String>[
          'Blaze 95 Pump 05',
          '17.274L 3.470 59.94',
          'BUDI95 -25 56',
          'Subtotal 34.38',
          rounding,
          'Total RM : 34.40',
        ]);

        expect(result.items, hasLength(1));
        expect(paid(result), closeTo(34.40, 0.001));
      });
    }

    test('grocery rounding that lost its dot', () {
      final result = parseReceiptLines(<String>[
        '09:24PN 609457 27-11-26',
        '666 RICHOcO NABATI BITES WF RM 2.99',
        'Sub Total RM 2.99',
        'Rounding Adjustment RM 01',
        'NET TOTAL RN 3.00',
        'HYKASIH RM 3.00',
      ]);

      expect(paid(result), closeTo(3.00, 0.001));
      expect(result.purchaseDate, DateTime(2026, 11, 27, 21, 24));
      expect(result.purchaseDateHasTime, isTrue);
    });

    test('a time on the line beside the date', () {
      final result = parseReceiptLines(<String>[
        '27-11-26',
        '09:24PM 609457',
        'ROTI 2.00',
      ]);

      expect(result.purchaseDate, DateTime(2026, 11, 27, 21, 24));
    });

    for (final time in <String>['18.52', '1852']) {
      test('a time after the date read as $time', () {
        expect(
          parseReceiptLines(<String>['Date: 06/12/2026 $time']).purchaseDate,
          DateTime(2026, 12, 6, 18, 52),
        );
      });
    }

    test('an afternoon time with seconds', () {
      expect(
        parseReceiptLines(<String>['30/11/2026 09:33:39 PM']).purchaseDate,
        DateTime(2026, 11, 30, 21, 33),
      );
    });

    test('an unreadable discount, proven by the subtotal', () {
      final result = parseReceiptLines(<String>[
        'ROTI 10.00',
        'Subtotal 10.00',
        'D1sk@un',
        'Total 8.00',
      ]);

      expect(paid(result), closeTo(8.00, 0.001));
    });

    test('a missing item is not hidden as a charge', () {
      final result = parseReceiptLines(<String>[
        'ROTI 4.00',
        'Subtotal 10.00',
        'Total 10.00',
      ]);

      expect(result.adjustments, isEmpty);
    });

    test('words in front of a misread subtotal', () {
      final result = parseReceiptLines(<String>[
        'Double Choc Chip Frappe 15.90',
        'CTRL Subtolal 15.90',
        'Total (MYR) 15.9o',
      ]);

      expect(result.items, hasLength(1));
    });
  });

  group('nothing below the totals is an item', () {
    test('the wallet payment is not listed', () {
      final result = parseReceiptLines(<String>[
        'Qty Item Price (MYR)',
        '1 Double Choc Chip Frappe 15.90',
        'Subtotal 15.90',
        'Total (MYR) 15.90',
        'FEEDME WALLET 15.90',
        'Credit balance 3.00',
        'Base Amt. 15.00',
      ]);

      expect(result.items.single.itemName, 'Double Choc Chip Frappe');
      expect(result.totalPaid, 15.90);
    });

    test('also when the totals could not be read', () {
      final result = parseReceiptLines(<String>[
        'Double Choc Chip Frappe 15.90',
        'FEEDME_WALLET 15.90',
      ]);

      expect(result.items, hasLength(1));
    });

    test('a product with Total in its name does not end the list', () {
      final result = parseReceiptLines(<String>[
        'ROTI 3.00',
        'COLGATE TOTAL 12.90',
        'SUSU 7.50',
      ]);

      expect(result.items.map((i) => i.itemName), contains('SUSU'));
    });
  });

  group('photo taken at an angle', () {
    for (final double degrees in <double>[0, 3, -3, 6]) {
      test('keeps every price with its item at $degrees degrees', () async {
        const List<String> names = <String>[
          'NASI LEMAK',
          'TEH AIS',
          'AYAM GORENG',
          'AIR MINERAL',
        ];
        const List<String> prices = <String>['5.00', '2.00', '6.50', '1.00'];
        final result = await service(<TextLine>[
          for (int i = 0; i < 4; i++) ...<TextLine>[
            _tilted(names[i], 0, 100.0 + i * 45, degrees),
            _tilted(prices[i], 800, 100.0 + i * 45, degrees),
          ],
        ]).parseReceipt(image.path);

        expect(result.items.map((i) => '${i.itemName}=${i.price}'), <String>[
          'NASI LEMAK=5.0',
          'TEH AIS=2.0',
          'AYAM GORENG=6.5',
          'AIR MINERAL=1.0',
        ]);
      });
    }
  });
}
