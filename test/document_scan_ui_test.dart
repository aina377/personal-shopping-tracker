import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:personal_shopping_tracker/add_expense_page.dart';
import 'package:personal_shopping_tracker/fixed_expense_form.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/services/duplicate_guard.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

/// Returns a picture path without opening the camera or the gallery.
class _FakePicker extends ImagePicker {
  _FakePicker([this.gallery = const ['document.png']]);

  /// What the gallery hands back: one path per picture the student ticked.
  final List<String> gallery;

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async => [for (final path in gallery) XFile(path)];

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async => XFile('document.png');
}

/// Reads the lines it was given, whatever the picture.
class _FakeOcr implements OcrService {
  _FakeOcr(this.lines, {this.byPath = const {}, this.receipt});

  final List<String> lines;

  /// What reading the picture as a receipt gives; none means no items.
  final ReceiptScanResult? receipt;

  /// Lines for a particular picture; any other picture reads [lines].
  final Map<String, List<String>> byPath;

  @override
  Future<List<String>> extractText(String imagePath) async =>
      byPath[imagePath] ?? lines;

  // No items on any of these pictures: they are payments, bills and plans.
  @override
  Future<ReceiptScanResult> parseReceipt(String imagePath) async =>
      receipt ?? (throw const OcrUnreadableException());

  @override
  Future<ScannedItem> parseSingleItem(String imagePath) async =>
      throw UnimplementedError();

  @override
  Future<void> dispose() async {}
}

const List<String> _bankIslam = [
  'RECEIPT SUMMARY',
  'Success',
  '15 Dec 2026 1:58:27MYT',
  'DuitNow QR',
  'Reference Number. 261215135741941819026',
  'Beneficiary Details',
  'AHMAD BIN ALI',
  'Total Amount',
  'RM 32.98',
];

const List<String> _tnbBill = [
  'TENAGA NASIONAL BERHAD',
  'Jumlah Perlu Dibayar RM 278.60',
  'Tarikh Bayaran Akhir 09.06.2026',
];

Future<void> _open(
  WidgetTester tester, {
  required List<String> lines,
  ExpenseKind kind = ExpenseKind.additional,
  ImagePicker? picker,
  Map<String, List<String>> byPath = const {},
  ReceiptScanResult? receipt,
}) async {
  tester.view.physicalSize = const Size(1080, 3400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: const Scaffold(),
    ),
  );
  navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => AddExpensePage(
        studentId: 'u1',
        initialKind: kind,
        clock: () => DateTime(2026, 12, 25, 9),
        categoryLoader: () async => Category.defaultCategories,
        imagePicker: picker ?? _FakePicker(),
        documentOcr: _FakeOcr(lines, byPath: byPath, receipt: receipt),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _scan(WidgetTester tester) async {
  await tester.tap(find.text('Scan Receipt'));
  await _settle(tester);
  await tester.tap(find.text('Upload from Gallery'));
  await _settle(tester);
}

String _text(WidgetTester tester, int index) => tester
    .widget<TextFormField>(find.byType(TextFormField).at(index))
    .controller!
    .text;

/// The text of the field that carries [label] on the review screen.
String _field(WidgetTester tester, String label) => tester
    .widget<TextFormField>(find.widgetWithText(TextFormField, label))
    .controller!
    .text;

Expense _saved({required String reference, required double price}) {
  final now = DateTime(2026, 12, 15);
  return Expense(
    id: 'e-$reference',
    studentId: 'u1',
    itemName: 'Something',
    price: price,
    quantity: 1,
    categoryId: '',
    categoryName: 'Food',
    dateTime: now,
    hasTime: false,
    source: ExpenseSource.manual,
    note: '',
    createdAt: now,
    updatedAt: now,
    referenceNumber: reference,
  );
}

void main() {
  group('Several pictures are read as one document', () {
    testWidgets('the amount on the second picture fills the form', (
      tester,
    ) async {
      // The first screenshot has no total; it is on the second.
      await _open(
        tester,
        lines: const [],
        picker: _FakePicker(const ['one.png', 'two.png']),
        byPath: {
          'one.png': _bankIslam.sublist(0, 7),
          'two.png': _bankIslam.sublist(7),
        },
      );
      await _scan(tester);

      // One document: the payment is reviewed here as one item.
      expect(find.text('Unable to read the receipt'), findsNothing);
      expect(_field(tester, 'Price (RM)'), '32.98');
    });

    testWidgets('a blank picture among the others is skipped', (tester) async {
      await _open(
        tester,
        lines: const [],
        picker: _FakePicker(const ['blank.png', 'pay.png']),
        byPath: {'blank.png': const [], 'pay.png': _bankIslam},
      );
      await _scan(tester);

      expect(find.text('Unable to read the receipt'), findsNothing);
      expect(_field(tester, 'Price (RM)'), '32.98');
    });

    testWidgets('the gallery tile says more than one can be picked', (
      tester,
    ) async {
      await _open(tester, lines: _bankIslam);
      await tester.tap(find.text('Scan Receipt'));
      await _settle(tester);

      expect(find.textContaining('one or more'), findsOneWidget);
    });
  });

  group('Scan Receipt takes documents too', () {
    testWidgets('a payment is reviewed on the same screen as a receipt', (
      tester,
    ) async {
      await _open(tester, lines: _bankIslam);
      await _scan(tester);

      // Not sent back to the form: the same review screen, with the number,
      // the date, the item and the Total Paid, like any receipt.
      expect(find.text('REVIEW THE EXTRACTED ITEMS'), findsOneWidget);
      expect(find.text('RECEIPT OR DOCUMENT NUMBER'), findsOneWidget);
      // A transfer says who was paid, not what for: the item stays empty and
      // the payee is kept in the note.
      expect(_field(tester, 'Item name'), '');
      expect(
        _field(tester, 'Note (optional)'),
        'Transfer to AHMAD BIN ALI',
      );
      expect(_field(tester, 'Price (RM)'), '32.98');
      expect(find.text('261215135741941819026'), findsOneWidget);
      expect(find.text('Total Paid on receipt'), findsOneWidget);
      expect(
        find.text('Matches the Total Paid on the receipt.'),
        findsOneWidget,
      );
    });

    testWidgets('a slip with one price takes the name the paper gives', (
      tester,
    ) async {
      // A card terminal slip: no items, one price, the shop under the logo.
      await _open(
        tester,
        lines: const [
          'ADAPTIS',
          'by NTT DATA',
          'TEALIVE',
          'Terminal ID: 80208385',
          '11/12/ 2026 21:27:51',
          'DuitNow QR (MPM)',
          '* PAYMENT *',
          'RM11.90',
          'TXN Ref: DNQM0026307094',
          'Transaction Number: 93019',
          'MERCHANT COPY',
        ],
      );
      await _scan(tester);

      expect(_field(tester, 'Item name'), 'Tealive');
      expect(_field(tester, 'Price (RM)'), '11.90');
      expect(find.text('DNQM0026307094'), findsOneWidget);
    });

    testWidgets('a receipt with one badly read line gets the paper name', (
      tester,
    ) async {
      await _open(
        tester,
        lines: const [
          'SYARIKAT AIR MELAKA BERHAD',
          'SAMB BIL AIR',
          'NO. AKAUN: JUMLAH BIL (RM) :',
          'RM15.04',
          'No. BIL:',
          'B112026',
        ],
        receipt: const ReceiptScanResult(
          items: [
            ScannedItem(itemName: 'NO. AKAUN: JUMLAH BIL (RM)', price: 15.04),
          ],
          purchaseDate: null,
          referenceNumber: 'B112026',
        ),
      );
      await _scan(tester);

      expect(_field(tester, 'Item name'), 'Bil Air');
      expect(_field(tester, 'Price (RM)'), '15.04');
      expect(find.text('B112026'), findsOneWidget);
    });

    testWidgets('an item the scanner missed can be added', (tester) async {
      await _open(tester, lines: _bankIslam);
      await _scan(tester);

      expect(find.text('1 item found'), findsOneWidget);
      await tester.ensureVisible(find.text('Add Item'));
      await tester.tap(find.text('Add Item'));
      await _settle(tester);

      expect(find.text('2 items found'), findsOneWidget);
      expect(find.text('Item 2'), findsOneWidget);
    });

    testWidgets('a bill scanned on Additional moves to the Fixed form', (
      tester,
    ) async {
      await _open(tester, lines: _tnbBill);
      await _scan(tester);

      // It is not forced: the card offers the other form.
      expect(find.textContaining('This looks like a bill'), findsOneWidget);
      expect(_text(tester, 1), isEmpty);

      await tester.tap(find.text('Use the Fixed form'));
      await _settle(tester);

      expect(find.text('COMMITMENT DETAILS'), findsOneWidget);
      expect(_text(tester, 0), 'TNB electricity bill');
      expect(_text(tester, 1), '278.60');
      expect(find.textContaining('Read from a bill'), findsOneWidget);
    });

    testWidgets('a payment scanned on Fixed moves to the Additional form', (
      tester,
    ) async {
      await _open(tester, lines: _bankIslam, kind: ExpenseKind.fixed);
      await _scan(tester);

      expect(find.textContaining('This looks like a payment'), findsOneWidget);
      await tester.tap(find.text('Use the Additional form'));
      await _settle(tester);

      expect(find.text('ITEM DETAILS'), findsOneWidget);
      // A transfer says who was paid, not what for: the item stays empty and
      // the payee is kept in the note.
      expect(_text(tester, 0), '');
      expect(_text(tester, 1), '32.98');
      expect(
        find.text('Transfer to AHMAD BIN ALI'),
        findsOneWidget,
      );
    });

    testWidgets('a picture with no text says so and fills nothing', (
      tester,
    ) async {
      await _open(tester, lines: const ['hello']);
      await _scan(tester);

      // Nothing to read: the Scan Receipt screen says so, and the form behind
      // it stays empty.
      expect(find.textContaining('Unable to read the receipt'), findsOneWidget);
    });

    testWidgets('there is one scan button, and PDF is not offered', (
      tester,
    ) async {
      await _open(tester, lines: _bankIslam);
      expect(find.text('Scan Receipt'), findsOneWidget);
      expect(find.textContaining('Scan or upload'), findsNothing);
      expect(
        find.textContaining('Receipt, payment screenshot, bill or instalment'),
        findsOneWidget,
      );

      await tester.tap(find.text('Scan Receipt'));
      await _settle(tester);

      expect(find.text('Take Photo'), findsOneWidget);
      expect(find.text('Upload from Gallery'), findsOneWidget);
      expect(find.textContaining('PDF'), findsNothing);
    });
  });

  group('the same purchase on another screen', () {
    test('an O read for a 0 is still the same number', () {
      final same = DuplicateGuard.sameScannedDocument(
        references: const ['MXLOHFTXGH'],
        expenses: [_saved(reference: 'MXL0HFTXGHa1', price: 99.9)],
      );
      expect(same, hasLength(1));
    });

    test('an equal number, or one that starts the other, is the same', () {
      final earlier = _saved(reference: 'MXL0HFTXGH', price: 99.90);
      // Another screen of the Apple purchase prints a longer reference.
      expect(
        DuplicateGuard.sameScannedDocument(
          references: ['MXL0HFTXGHa1'],
          expenses: [earlier],
        ),
        [earlier],
      );
      expect(
        DuplicateGuard.sameScannedDocument(
          references: ['818227572217', 'MXL0HFTXGH'],
          expenses: [earlier],
        ),
        [earlier],
      );
    });

    test('a short number that only starts another is not the same', () {
      final earlier = _saved(reference: 'ABC123', price: 5);
      expect(
        DuplicateGuard.sameScannedDocument(
          references: ['ABC12345'],
          expenses: [earlier],
        ),
        isEmpty,
      );
    });

    test('different numbers, and no number, match nothing', () {
      final earlier = _saved(reference: '510338489433059', price: 12.87);
      expect(
        DuplicateGuard.sameScannedDocument(
          references: ['587122046807607295'],
          expenses: [earlier],
        ),
        isEmpty,
      );
      expect(
        DuplicateGuard.sameScannedDocument(
          references: const [],
          expenses: [earlier],
        ),
        isEmpty,
      );
    });

    test('the expense being edited is left out', () {
      final earlier = _saved(reference: '510338489433059', price: 12.87);
      expect(
        DuplicateGuard.sameScannedDocument(
          references: ['510338489433059'],
          expenses: [earlier],
          ignoreId: earlier.id,
        ),
        isEmpty,
      );
    });
  });

  group('an instalment already partly paid, scanned on Fixed', () {
    const plan = [
      'Instalment Details',
      'RM 757.30',
      'Period 12',
      'Products Honor 50/70',
      'Order ID 261129JAG88XFQ',
      'Last Paid On 23 Dec 2025 16:43',
      '[1/12] Paid RM63.11',
      'Due Date 01 Jan 2026',
      '[2/12] Unpaid RM63.11',
      'Due Date 01 Feb 2026',
      '[3/12] Unpaid RM63.11',
      'Due Date 01 Mar 2026',
    ];

    testWidgets('offers to record the paid payment on the day it was paid', (
      tester,
    ) async {
      await _open(tester, lines: plan, kind: ExpenseKind.fixed);
      await _scan(tester);

      expect(find.text('Also record payment 1/12'), findsOneWidget);
      expect(find.textContaining('already paid on'), findsOneWidget);
      expect(find.textContaining('23/12/2025'), findsWidgets);
    });

    testWidgets('the switch can be turned off', (tester) async {
      await _open(tester, lines: plan, kind: ExpenseKind.fixed);
      await _scan(tester);

      await tester.ensureVisible(find.byType(Switch).first);
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    });

    testWidgets('a plan with nothing paid has no such card', (tester) async {
      await _open(
        tester,
        lines: const [
          'Installment details',
          '1/3 installment RM5.32',
          'Due date Jan 10',
          '2/3 installment RM5.32',
          'Due date Feb 10',
          '3/3 installment RM5.32',
          'Due date Mar 10',
        ],
        kind: ExpenseKind.fixed,
      );
      await _scan(tester);
      expect(find.textContaining('Also record payment'), findsNothing);
    });
  });
}
