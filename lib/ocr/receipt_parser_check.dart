/// Unit checks for the pure receipt parser.
///
/// The parser has no Flutter and no ML Kit dependency, so this file runs on the
/// plain Dart VM without a device or an emulator:
///
/// ```
/// dart run lib/ocr/receipt_parser_check.dart
/// ```
///
/// It is a development utility only; nothing in the application imports it.
library;

import 'dart:io';

import 'category_keywords.dart';
import 'receipt_parser.dart';

void main() {
  final failures = <String>[];

  void check(String description, bool condition) {
    if (!condition) failures.add(description);
  }

  // --- A full receipt -------------------------------------------------------
  final receipt = parseReceiptLines(<String>[
    'KEDAI MAKAN SEDAP',
    'NO 12, JALAN UNIVERSITI',
    'TEL: 03-7956 1234',
    'INVOICE NO: 00012345',
    'DATE: 12/03/2024 13:45',
    '',
    'NASI GORENG AYAM 8.50',
    '2 x MILO AIS 5.00',
    'ROTI CANAI 1.60 SR',
    'SUBTOTAL 15.10',
    'SST 6% 0.91',
    'ROUNDING 0.00',
    'TOTAL RM 16.01',
    'CASH 20.00',
    'CHANGE 3.99',
    'THANK YOU',
  ]);

  check(
    'receipt keeps only the three purchased lines',
    receipt.items.length == 3,
  );
  check('first item name', receipt.items.first.itemName == 'NASI GORENG AYAM');
  check('first item price', receipt.items.first.price == 8.50);
  check('quantity prefix stripped', receipt.items[1].itemName == 'MILO AIS');
  check('tax code after the amount ignored', receipt.items[2].price == 1.60);
  check('date detected', receipt.purchaseDate == DateTime(2024, 3, 12, 13, 45));
  check(
    'food category suggested',
    receipt.items.first.suggestedCategoryId == 'food-beverages',
  );

  // --- Amount only on its own line -----------------------------------------
  final splitColumns = parseReceiptLines(<String>[
    'BUKU LATIHAN A4',
    '4.90',
    'TOTAL',
    '4.90',
  ]);
  check(
    'name and amount on separate lines are paired',
    splitColumns.items.length == 1,
  );
  check(
    'paired item name',
    splitColumns.items.first.itemName == 'BUKU LATIHAN A4',
  );
  check('paired item price', splitColumns.items.first.price == 4.90);
  check(
    'education category suggested',
    splitColumns.items.first.suggestedCategoryId == 'education',
  );

  // --- No date on the receipt ----------------------------------------------
  final undated = parseReceiptLines(<String>['SHAMPOO 12.90']);
  check('missing date returns null', undated.purchaseDate == null);
  check(
    'personal care category suggested',
    undated.items.single.suggestedCategoryId == 'personal-care',
  );

  // --- Amount formats -------------------------------------------------------
  check('plain amount', parseAmount('8.50') == 8.50);
  check('comma decimal', parseAmount('12,90') == 12.90);
  check('thousands separator', parseAmount('1,234.50') == 1234.50);
  check('currency prefix', parseAmount('RM 12.90') == 12.90);

  // --- Date formats ---------------------------------------------------------
  check(
    'dd/mm/yyyy',
    findPurchaseDate(<String>['05/01/2024']) == DateTime(2024, 1, 5),
  );
  check(
    'dd-mm-yyyy',
    findPurchaseDate(<String>['05-01-2024']) == DateTime(2024, 1, 5),
  );
  check(
    'yyyy-mm-dd',
    findPurchaseDate(<String>['2024-01-05']) == DateTime(2024, 1, 5),
  );
  check(
    'invalid date rejected',
    findPurchaseDate(<String>['45/45/2024']) == null,
  );

  // --- Keyword matching -----------------------------------------------------
  check(
    'longest keyword wins over ubat',
    matchCategoryId('UBAT GIGI COLGATE') == 'personal-care',
  );
  check('ubat alone is health', matchCategoryId('UBAT BATUK') == 'health');
  check(
    'short keyword is a whole word',
    matchCategoryId('BASIKAL BARU') == 'sports-hobbies',
  );
  check(
    'bas is transport',
    matchCategoryId('TIKET BAS KL') == 'transportation',
  );
  check('no match returns null', matchCategoryId('XYZ123') == null);

  // --- Single item (UCD021) -------------------------------------------------
  final single = parseSingleItemFromLines(<String>[
    'MAGGI CURRY 5 PACK',
    'HARGA RM 6.90',
  ]);
  check('single item name', single.itemName == 'MAGGI CURRY 5 PACK');
  check('single item price', single.price == 6.90);

  final noPrice = parseSingleItemFromLines(<String>['PENCIL CASE']);
  check('single item without a price', noPrice.price == null);

  // --- Report ---------------------------------------------------------------
  if (failures.isEmpty) {
    stdout.writeln('receipt_parser_check: all checks passed');
    return;
  }

  stdout.writeln('receipt_parser_check: ${failures.length} failure(s)');
  for (final failure in failures) {
    stdout.writeln('  - $failure');
  }
  exitCode = 1;
}
