import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_category.dart';
import '../models/category_catalogue.dart';
import '../models/expense.dart';
import '../models/fixed_expense.dart';
import '../services/budget_alert_service.dart';
import '../models/category_memory.dart';
import '../services/category_memory_loader.dart';
import '../services/category_service.dart';
import '../services/duplicate_guard.dart';
import '../services/expense_service.dart';
import '../services/fixed_expense_service.dart';
import '../services/receipt_image.dart';
import '../services/receipt_service.dart';
import '../widgets/category_badge.dart';
import '../widgets/duplicate_dialogs.dart';
import '../widgets/purchase_date_time_field.dart';
import '../widgets/quantity_stepper.dart';
import 'document_parser.dart';
import 'mlkit_ocr_service.dart';
import 'category_keywords.dart' show matchCategoryId;
import 'ocr_service.dart';
import 'receipt_parser.dart' show mergeReceiptScans;
import 'reference_number.dart' show mergeReferences;
import '../widgets/ui/ui.dart';

/// UCD007 Scan Receipt.
///
/// Take Photo or Upload from Gallery, read the receipt with on-device OCR,
/// review and correct every extracted line, then save the lines as expenses
/// with the source "receipt" and store the photo in Firestore.
///
/// The same entry also takes a payment screenshot, a bill, an instalment plan
/// or a subscription invoice. Those have no list of items to review, so the
/// page closes with the [ScannedDocument] that was read and the form that
/// opened it fills itself. A receipt with items stays on this page.
class ReceiptScanPage extends StatefulWidget {
  const ReceiptScanPage({
    required this.studentId,
    this.ocrService,
    this.imagePicker,
    this.returnsDocuments = false,
    super.key,
  });

  final String studentId;

  /// True when the Fixed form opened this page. A payment confirmation or a
  /// slip with one price then goes back to that form (which offers the
  /// Additional form), instead of being reviewed here as one item.
  final bool returnsDocuments;

  /// Injected only by tests and previews; the app reads receipts with ML Kit
  /// on the device.
  final OcrService? ocrService;

  /// Injected only by tests and previews; the app uses the camera and the
  /// gallery.
  final ImagePicker? imagePicker;

  @override
  State<ReceiptScanPage> createState() => _ReceiptScanPageState();
}

enum _ScanStage { chooseSource, processing, review, unreadable }

class _ReceiptScanPageState extends State<ReceiptScanPage> {
  static Color get _primary => AppColors.primaryDeep;

  static const String _unreadableMessage =
      'Unable to read the receipt. Please retake the photo or enter the '
      'expense manually.';
  static const String _permissionMessage =
      'Camera access is required to scan receipts.';
  static const String _saveFailureMessage =
      'Unable to save expense. Please try again.';
  static const String _successMessage = 'Receipt saved successfully!';
  static const String _photoNotStoredMessage =
      'Items saved, but the receipt photo could not be stored.';

  /// The catalogue the administrator maintains. Starts as the seeded defaults
  /// and is replaced as soon as the stored catalogue has been read.
  CategoryCatalogue _catalogue = CategoryCatalogue.defaults;

  final _formKey = GlobalKey<FormState>();
  late final ImagePicker _imagePicker = widget.imagePicker ?? ImagePicker();
  late final OcrService _ocrService = widget.ocrService ?? MlKitOcrService();
  // Created on first use (when saving), so the screen can be drawn without
  // Firebase.
  late final ExpenseService _expenseService = ExpenseService();
  late final ReceiptService _receiptService = ReceiptService();

  final List<_ReceiptRow> _rows = <_ReceiptRow>[];

  _ScanStage _stage = _ScanStage.chooseSource;
  String? _imagePath;

  /// Purchase day and optional time for every reviewed line. Pre-filled from
  /// the receipt; the student can correct either. A receipt with a date but
  /// no time leaves [_purchaseTime] null ("Time not recorded"), never 00:00.
  DateTime _purchaseDay = DateTime.now();
  TimeOfDay? _purchaseTime;

  /// Whether the receipt printed a date at all.
  bool _dateDetected = false;

  /// True once the student changed anything on the review screen, so leaving
  /// it asks for confirmation first.
  bool _edited = false;
  List<ReceiptAdjustment> _adjustments = const <ReceiptAdjustment>[];
  double? _totalPaid;

  final _referenceController = TextEditingController();

  /// The number read from the receipt, and the others read beside it. The
  /// others are saved with the expense while the number is left as it was read.
  String? _detectedReference;
  List<String> _otherReferences = const <String>[];

  /// Whether the number in the field was read from the receipt.
  bool _referenceDetected = false;
  bool _isSaving = false;

  /// The document number as the student left it, or null when empty. It is
  /// what the duplicate check and the saved expenses use.
  String? get _referenceNumber {
    final text = _referenceController.text.trim();
    return text.isEmpty ? null : text;
  }

  /// The other numbers read from the receipt, while the number in the field is
  /// still the one that was read. A number the student typed instead stands
  /// alone.
  List<String> get _extraReferences {
    final typed = _referenceNumber;
    final read = _detectedReference;
    if (typed == null || read == null) return const <String>[];
    return DuplicateGuard.normalizeReference(typed) ==
            DuplicateGuard.normalizeReference(read)
        ? _otherReferences
        : const <String>[];
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadCategories());
    unawaited(_learnFromHistory());
  }

  CategoryMemory _memory = CategoryMemory.empty;

  /// What the student chose before, so an item the keyword table does not
  /// know still gets the category it had last time.
  Future<void> _learnFromHistory() async {
    final memory = await loadCategoryMemory(widget.studentId);
    if (!mounted) return;
    setState(() {
      _memory = memory;
      _suggestMissingCategories();
    });
  }

  @override
  void dispose() {
    _referenceController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    // A service passed in from outside is disposed by its owner.
    if (widget.ocrService == null) _ocrService.dispose();
    super.dispose();
  }

  /// Reads the categories the administrator maintains, so a category added by
  /// the administrator can be chosen for a scanned line. Keeps the seeded
  /// defaults when nothing is stored or Firestore cannot be reached.
  Future<void> _loadCategories() async {
    try {
      final stored = await CategoryService().fetchCategories();
      if (!mounted) return;
      setState(() {
        _catalogue = CategoryCatalogue.fromStored(stored);
        _clearUnknownCategories();
        _suggestMissingCategories();
      });
    } catch (_) {
      // Keep the defaults.
    }
  }

  /// A keyword suggestion can name a category the administrator has since
  /// deleted. Such a line is left unselected for the student to choose.
  void _clearUnknownCategories() {
    for (final row in _rows) {
      if (!_catalogue.contains(row.categoryId)) row.categoryId = null;
    }
  }

  /// Fills every still-empty line from the catalogue the administrator
  /// manages, so categories the administrator created are suggested too (the
  /// receipt parser only knows the 13 defaults). A choice already made, by the
  /// parser or the student, is kept.
  void _suggestMissingCategories() {
    for (final row in _rows) {
      final name = row.nameController.text;
      // A name the student has categorised before keeps that category, even
      // over the keyword table.
      final own = _memory.exact(name);
      if (own != null && _catalogue.contains(own)) {
        row.categoryId = own;
      } else {
        row.categoryId ??= _catalogue.suggest(name, memory: _memory);
      }
    }
  }

  // ---------------------------------------------------------------- scanning

  /// Most pictures one scan reads. More is a different document.
  static const int _maxImages = 6;

  Future<void> _scan(ImageSource source) async {
    if (_stage == _ScanStage.processing) return;

    final List<String> imagePaths;
    try {
      // A long receipt or an order with its payment proof rarely fits one
      // screenshot, so the gallery takes several. The camera takes one.
      if (source == ImageSource.gallery) {
        final picked = await _imagePicker.pickMultiImage(
          maxWidth: 2400,
          imageQuality: 95,
          limit: _maxImages,
        );
        if (picked.isEmpty) return; // The student cancelled the picker.
        imagePaths = [for (final file in picked.take(_maxImages)) file.path];
      } else {
        final picked = await _imagePicker.pickImage(
          source: source,
          // Keeps a large emulator screenshot inside memory while leaving more
          // than enough resolution for the text recogniser.
          // Small receipt print needs the pixels. The stored copy is
          // compressed separately.
          maxWidth: 2400,
          imageQuality: 95,
        );
        if (picked == null) return; // The student cancelled the picker.
        imagePaths = [picked.path];
      }
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showMessage(
        _isPermissionError(error) ? _permissionMessage : _unreadableMessage,
        isError: true,
      );
      return;
    }

    setState(() {
      _stage = _ScanStage.processing;
      _imagePath = imagePaths.first;
    });

    // What kind of paper is it? A plan, a bill or a subscription is a fixed
    // payment, so it goes back to the form that opened this page. Everything
    // else is reviewed here, the same way: a receipt with items, a payment
    // confirmation or a slip with only one price. All the pictures are read as
    // ONE document: an order page plus its payment proof, or a long receipt
    // cut in two.
    ScannedDocument? document;
    final pictures = <List<String>>[];
    try {
      double? mainPrice;
      for (final path in imagePaths) {
        try {
          pictures.add(await _ocrService.extractText(path));
        } on OcrPermissionDeniedException {
          rethrow;
        } on OcrUnreadableException {
          continue; // One blank picture does not spoil the others.
        }
        if (_ocrService is PrintedPriceReader) {
          mainPrice ??= (_ocrService as PrintedPriceReader).prominentPriceFor(
            path,
          );
        }
      }
      if (pictures.isNotEmpty) {
        document = parseDocumentPictures(pictures, mainPrice: mainPrice);
      }
    } catch (_) {
      // Unreadable here means unreadable as a receipt too, handled below.
    }
    if (!mounted) return;
    if (document != null &&
        (document.isFixed || (document.isProof && widget.returnsDocuments))) {
      Navigator.of(context).pop(document.withImage(imagePaths.first));
      return;
    }

    try {
      final ReceiptScanResult result;
      if (document != null && document.isProof) {
        // A payment confirmation lists no items: it is one item.
        result = _resultFromDocument(document);
      } else {
        result = _refineReceipt(
          await _readReceipts(imagePaths),
          document,
          pictures,
        );
      }
      if (!mounted) return;
      _showReview(result);
    } on OcrPermissionDeniedException {
      if (!mounted) return;
      setState(() => _stage = _ScanStage.chooseSource);
      _showMessage(_permissionMessage, isError: true);
    } on OcrUnreadableException {
      if (!mounted) return;
      // No items, but a price was read: it is one payment, not a receipt.
      if (document != null && document.amount != null) {
        if (widget.returnsDocuments) {
          Navigator.of(context).pop(document.withImage(imagePaths.first));
          return;
        }
        _showReview(_resultFromDocument(document));
        return;
      }
      setState(() => _stage = _ScanStage.unreadable);
    } catch (_) {
      if (!mounted) return;
      setState(() => _stage = _ScanStage.unreadable);
    }
  }

  /// Fills the review screen from what was read.
  void _showReview(ReceiptScanResult result) {
    _replaceRows(result.items);
    final detected = result.purchaseDate;
    final now = DateTime.now();
    setState(() {
      // A receipt without a readable date falls back to the current date
      // (SRS UCD007 alternative 2.2). No time is invented in either case:
      // the time stays empty unless the receipt printed one or the student
      // sets it.
      _dateDetected = detected != null;
      final day = detected ?? now;
      _purchaseDay = DateTime(day.year, day.month, day.day);
      _purchaseTime = detected != null && result.purchaseDateHasTime
          ? TimeOfDay.fromDateTime(detected)
          : null;
      _edited = false;
      _adjustments = result.adjustments;
      _totalPaid = result.totalPaid;
      _referenceController.text = result.referenceNumber ?? '';
      _referenceDetected = result.referenceNumber != null;
      _detectedReference = result.referenceNumber;
      _otherReferences = result.otherReferences;
      _stage = _ScanStage.review;
    });
  }

  /// A document with no list of items (a payment confirmation, a slip with one
  /// price) as the one item it is. The total paid is that price.
  ReceiptScanResult _resultFromDocument(
    ScannedDocument document, {
    String? name,
  }) {
    // A bank or wallet confirmation says who was paid, not what was bought, so
    // the item stays empty for the student and the payee goes in the note.
    final payee = document.payee;
    // The payee is also the document's name when nothing else was found.
    final itemName = name ?? (document.nameIsPayee ? '' : document.name ?? '');
    final references = document.references;
    return ReceiptScanResult(
      items: [
        ScannedItem(
          note: name == null && document.nameIsPayee
              ? 'Transfer to $payee'
              : '',
          itemName: itemName,
          price: document.amount,
          suggestedCategoryId: itemName.isEmpty
              ? null
              : matchCategoryId(itemName),
        ),
      ],
      purchaseDate: document.date,
      purchaseDateHasTime: document.hasTime,
      totalPaid: document.amount,
      referenceNumber: references.isEmpty ? null : references.first,
      otherReferences: references.skip(1).toList(growable: false),
    );
  }

  /// Joins what the document parser knows with what the receipt parser read:
  /// the numbers of both, the date when the receipt had none, and, for a paper
  /// with one price and one badly read line (a water bill, a clinic slip), the
  /// name the paper gives itself.
  ReceiptScanResult _refineReceipt(
    ReceiptScanResult result,
    ScannedDocument? document,
    List<List<String>> pictures,
  ) {
    if (document == null) return result;

    String? plain;
    for (final picture in pictures) {
      plain ??= plainPaymentName(picture);
    }
    final price = document.amount;
    if (plain != null &&
        price != null &&
        result.items.length == 1 &&
        ((result.items.single.price ?? 0) * result.items.single.quantity -
                    price)
                .abs() <
            0.005) {
      final one = _resultFromDocument(document, name: plain);
      final references = mergeReferences(
        [?one.referenceNumber, ...one.otherReferences],
        [?result.referenceNumber, ...result.otherReferences],
      );
      return ReceiptScanResult(
        items: one.items,
        purchaseDate: result.purchaseDate ?? one.purchaseDate,
        purchaseDateHasTime: result.purchaseDate != null
            ? result.purchaseDateHasTime
            : one.purchaseDateHasTime,
        totalPaid: price,
        referenceNumber: references.isEmpty ? null : references.first,
        otherReferences: references.skip(1).toList(growable: false),
      );
    }

    final all = mergeReferences([
      ?result.referenceNumber,
      ...result.otherReferences,
    ], document.references);
    return ReceiptScanResult(
      items: result.items,
      purchaseDate: result.purchaseDate ?? document.date,
      purchaseDateHasTime: result.purchaseDate != null
          ? result.purchaseDateHasTime
          : document.hasTime,
      adjustments: result.adjustments,
      totalPaid: result.totalPaid,
      referenceNumber: all.isEmpty ? null : all.first,
      otherReferences: all.skip(1).toList(growable: false),
    );
  }

  /// Reads each picture as a receipt and joins what they found. A picture with
  /// nothing readable is skipped; when none is readable the exception is the
  /// same as for one picture.
  Future<ReceiptScanResult> _readReceipts(List<String> imagePaths) async {
    if (imagePaths.length == 1) {
      return _ocrService.parseReceipt(imagePaths.first);
    }
    final results = <ReceiptScanResult>[];
    for (final path in imagePaths) {
      try {
        results.add(await _ocrService.parseReceipt(path));
      } on OcrUnreadableException {
        continue;
      }
    }
    if (results.isEmpty) throw const OcrUnreadableException();
    return mergeReceiptScans(results);
  }

  bool _isPermissionError(PlatformException error) {
    final code = error.code.toLowerCase();
    return code.contains('access_denied') || code.contains('permission');
  }

  void _replaceRows(List<ScannedItem> items) {
    for (final row in _rows) {
      row.dispose();
    }
    _rows
      ..clear()
      ..addAll(items.map(_ReceiptRow.fromScannedItem));
    _clearUnknownCategories();
    _suggestMissingCategories();
  }

  void _restart() {
    _replaceRows(const <ScannedItem>[]);
    setState(() {
      _stage = _ScanStage.chooseSource;
      _imagePath = null;
      _purchaseDay = DateTime.now();
      _purchaseTime = null;
      _dateDetected = false;
      _edited = false;
      _adjustments = const <ReceiptAdjustment>[];
      _totalPaid = null;
      _referenceController.clear();
      _referenceDetected = false;
      _detectedReference = null;
      _otherReferences = const <String>[];
    });
  }

  /// Asks before throwing away edits on the review screen. Returns true when
  /// it is fine to discard the scanned data.
  Future<bool> _confirmDiscard() async {
    if (!_edited) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_sweep_rounded,
        danger: true,
        title: 'Discard scanned receipt?',
        message: 'You have changed the scanned items. Nothing will be saved.',
        confirmLabel: 'Discard',
        onConfirm: () => Navigator.pop(context, true),
        cancelLabel: 'Keep editing',
      ),
    );
    return discard == true;
  }

  /// Cancel: discards the scanned data without saving anything and returns
  /// to the previous screen.
  Future<void> _cancelReview() async {
    if (!await _confirmDiscard() || !mounted) return;
    Navigator.of(context).pop(false);
  }

  Future<void> _scanAnother() async {
    if (!await _confirmDiscard() || !mounted) return;
    _restart();
  }

  // ------------------------------------------------------------------ saving

  Future<void> _saveReviewedItems() async {
    if (_rows.isEmpty) {
      _showMessage('Add at least one item before saving.', isError: true);
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);

    // The expenses add up to the Calculated total shown on this screen:
    // vouchers, subsidies, charges and delivery are shared over the items.
    final check = _reconcile();
    final shares = Expense.shareAdjustment([
      for (final row in _rows)
        double.parse(row.priceController.text.trim()) *
            int.parse(row.quantityController.text.trim()),
    ], check.calculated - check.items);

    final drafts = _rows.indexed
        .map((entry) {
          final (index, row) = entry;
          return ReceiptExpenseDraft(
            adjustment: shares[index],
            itemName: row.nameController.text.trim(),
            price: double.parse(row.priceController.text.trim()),
            quantity: int.parse(row.quantityController.text.trim()),
            category: _categoryById(row.categoryId),
            note: row.noteController.text.trim(),
            dateTime: PurchaseDateTimeField.combine(
              _purchaseDay,
              _purchaseTime,
            ),
            hasTime: _purchaseTime != null,
          );
        })
        .toList(growable: false);

    if (!await _passesDuplicateChecks(drafts, check.calculated)) {
      if (mounted) setState(() => _isSaving = false);
      return;
    }

    // The photo is stored first, so every expense can point at it. A photo
    // that cannot be stored never stops the expenses from being saved.
    String? receiptId;
    String? photoProblem;
    try {
      receiptId = await _storeReceiptPhoto();
    } catch (error, stack) {
      photoProblem = ReceiptService.describeFailure(error);
      debugPrint('Receipt photo not stored: $error\n$stack');
    }

    try {
      await _expenseService.createExpensesFromReceipt(
        studentId: widget.studentId,
        drafts: drafts,
        receiptId: receiptId,
        referenceNumber: _referenceNumber,
        otherReferences: _extraReferences,
      );

      // UCD019: several receipt lines at once can cross a budget threshold.
      // The expenses are already stored, so an alert failure is ignored.
      try {
        await BudgetAlertService().evaluate(studentId: widget.studentId);
      } catch (_) {
        // Ignored on purpose, see above.
      }

      if (!mounted) return;
      _showMessage(
        photoProblem == null
            ? _successMessage
            : '$_photoNotStoredMessage Reason: $photoProblem.',
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      // Nothing was saved, so the photo would be left with nothing pointing at
      // it. Removing it is best effort.
      if (receiptId != null) {
        try {
          await _receiptService.deleteReceipt(receiptId);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage(_saveFailureMessage, isError: true);
    }
  }

  /// A receipt with the same number and total as one already saved is not
  /// saved again. A document with one line is also compared with the bills
  /// the app records for fixed expenses. Returns true when saving goes on.
  Future<bool> _passesDuplicateChecks(
    List<ReceiptExpenseDraft> drafts,
    double total,
  ) async {
    final reference = _referenceNumber;
    final List<Expense> expenses;
    final List<FixedExpense> fixedExpenses;
    try {
      expenses = await _expenseService.fetchStudentExpenses(widget.studentId);
      fixedExpenses = drafts.length == 1
          ? await FixedExpenseService().fetchStudentFixedExpenses(
              widget.studentId,
            )
          : const <FixedExpense>[];
    } catch (_) {
      // Nothing can be compared, so the receipt is saved as usual.
      return true;
    }
    if (!mounted) return false;

    // The number printed on the document is compared first. Only when the
    // document has none (or it was unreadable, or matches nothing) are the
    // items compared: the same names and prices on the same day.
    final sameNumber = reference == null
        ? const <Expense>[]
        : DuplicateGuard.sameScannedDocument(
            references: [reference, ..._extraReferences],
            expenses: expenses,
          );
    final bool? skip;
    if (sameNumber.isNotEmpty) {
      skip = await showSameReceiptDialog(
        context,
        sameNumber,
        reference: reference!,
        sameTotal: (Expense.totalOf(sameNumber) - total).abs() < 0.005,
      );
    } else {
      final similar = DuplicateGuard.sameReceiptLines(
        lines: [
          for (final draft in drafts)
            (
              name: draft.itemName,
              total: draft.price * draft.quantity + draft.adjustment,
            ),
        ],
        day: _purchaseDay,
        expenses: expenses,
        reference: reference,
      );
      skip = similar.isEmpty
          ? false
          : await showPossibleDuplicateReceiptDialog(context, similar);
    }
    if (!mounted || skip == null) return false;
    if (skip) {
      _showMessage('Not added.');
      Navigator.of(context).pop(false);
      return false;
    }

    if (drafts.length == 1) {
      final draft = drafts.single;
      final match = DuplicateGuard.fixedMatchForExpense(
        name: draft.itemName,
        categoryId: draft.category.categoryId,
        categoryName: draft.category.categoryName,
        total: total,
        day: _purchaseDay,
        fixedExpenses: fixedExpenses,
        expenses: expenses,
      );
      if (match != null) {
        final outcome = await resolveFixedMatch(
          context,
          match: match,
          amount: total,
          expenseService: _expenseService,
          day: _purchaseDay,
          referenceNumber: reference,
        );
        if (!mounted) return false;
        switch (outcome) {
          case FixedMatchOutcome.back:
            return false;
          case FixedMatchOutcome.handled:
            _showMessage('Not added again. It is recorded as a fixed payment.');
            Navigator.of(context).pop(true);
            return false;
          case FixedMatchOutcome.addAnyway:
            break;
        }
      }
    }
    return true;
  }

  /// Compresses the scanned photo and stores it. Returns null when there is no
  /// photo to store.
  Future<String?> _storeReceiptPhoto() async {
    final path = _imagePath;
    if (path == null) return null;

    final original = await File(path).readAsBytes();
    // Decoding and re-encoding a large photo takes a moment, so it runs off
    // the main thread to keep the screen responsive.
    final jpeg = await compute(ReceiptImage.compress, original);
    return _receiptService.saveReceipt(studentId: widget.studentId, jpeg: jpeg);
  }

  Category _categoryById(String? categoryId) {
    return _catalogue.find(categoryId: categoryId) ?? Category.unknown;
  }

  void _showMessage(String message, {bool isError = false}) {
    showAppMessage(context, message, isError: isError);
  }

  double get _reviewedTotal {
    var total = 0.0;
    for (final row in _rows) {
      final price = double.tryParse(row.priceController.text.trim()) ?? 0;
      final quantity = int.tryParse(row.quantityController.text.trim()) ?? 0;
      total += price * quantity;
    }
    return total;
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    // The system back button asks before discarding edited review data, the
    // same as the Cancel button.
    final guardReview = _stage == _ScanStage.review && _edited && !_isSaving;
    final review = _stage == _ScanStage.review;
    final check = review ? _reconcile() : null;

    return PopScope<Object?>(
      canPop: !guardReview,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancelReview();
      },
      child: AuroraScrollPage(
        title: 'Scan Receipt',
        overline: 'Smart scan',
        hero: switch (_stage) {
          _ScanStage.chooseSource => const _ChooserHero(),
          _ScanStage.processing => _ProcessingHero(imagePath: _imagePath),
          _ScanStage.unreadable => const _UnreadableHero(
            message: _unreadableMessage,
          ),
          _ScanStage.review => _ReviewHero(
            imagePath: _imagePath,
            itemCount: _rows.length,
            check: check!,
          ),
        },
        bodyPadding: EdgeInsets.fromLTRB(20, 24, 20, review ? 20 : 36),
        bottomBar: review
            ? FrostedActionBar(
                child: GradientButton(
                  onPressed: _rows.isEmpty ? null : _saveReviewedItems,
                  busy: _isSaving,
                  icon: Icons.check_circle_rounded,
                  label: _isSaving ? 'Saving...' : 'Save Expenses',
                ),
              )
            : null,
        slivers: [
          SliverToBoxAdapter(
            child: switch (_stage) {
              _ScanStage.chooseSource => _buildSourceChooser(),
              _ScanStage.processing => const _ReadingSkeleton(),
              _ScanStage.unreadable => _buildUnreadable(),
              _ScanStage.review => _buildReview(check!),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSourceChooser() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FadeSlideIn(
          delay: Duration(milliseconds: 60),
          child: GroupLabel('Choose a receipt'),
        ),
        const SizedBox(height: 10),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _SourceTile(
                    icon: Icons.photo_camera_rounded,
                    colors: AppColors.sky,
                    title: 'Take Photo',
                    subtitle: 'Capture the receipt with the camera now.',
                    onTap: () => _scan(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SourceTile(
                    icon: Icons.photo_library_rounded,
                    colors: AppColors.violet,
                    title: 'Upload from Gallery',
                    subtitle: 'Pick one or more photos or screenshots saved on this phone.',
                    onTap: () => _scan(ImageSource.gallery),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 26),
        const FadeSlideIn(
          delay: Duration(milliseconds: 150),
          child: GroupLabel('How it works'),
        ),
        const SizedBox(height: 10),
        const FadeSlideIn(
          delay: Duration(milliseconds: 180),
          child: _HowItWorks(),
        ),
        const SizedBox(height: 16),
        const FadeSlideIn(
          delay: Duration(milliseconds: 220),
          child: InfoBanner(
            icon: Icons.fact_check_rounded,
            message:
                'Every item read from the receipt is shown for review. '
                'Nothing is saved until you confirm it.',
          ),
        ),
      ],
    );
  }

  Widget _buildUnreadable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: GradientButton(
            onPressed: _restart,
            icon: Icons.refresh_rounded,
            label: 'Try Another Image',
          ),
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          delay: const Duration(milliseconds: 60),
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(false),
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Enter Expense Manually'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const FadeSlideIn(
          delay: Duration(milliseconds: 120),
          child: InfoBanner(
            icon: Icons.tips_and_updates_rounded,
            message:
                'For a clearer scan, lay the receipt flat in good light and '
                'keep the whole receipt inside the photo.',
          ),
        ),
      ],
    );
  }

  Widget _buildReview(_Reconciliation check) {
    return Form(
      key: _formKey,
      // Any typed change or category choice counts as an edit.
      onChanged: () {
        // Rebuild once so the Back button guard switches on.
        if (!_edited) setState(() => _edited = true);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupLabel('Purchase date and time'),
          const SizedBox(height: 10),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PurchaseDateTimeField(
                  date: _purchaseDay,
                  time: _purchaseTime,
                  enabled: !_isSaving,
                  onDateChanged: (date) => setState(() {
                    _purchaseDay = date;
                    _edited = true;
                  }),
                  onTimeChanged: (time) => setState(() {
                    _purchaseTime = time;
                    _edited = true;
                  }),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        _dateDetected
                            ? Icons.auto_awesome_rounded
                            : Icons.today_rounded,
                        size: 15,
                        color: _primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _dateDetected
                            ? _purchaseTime == null
                                  ? 'Date read from the receipt. No time was '
                                        'printed, so the time is off. Tap the '
                                        'clock icon to add one.'
                                  : 'Date and time read from the receipt.'
                            : 'No date was detected on the receipt, so today '
                                  'is used. Change it if the purchase was on '
                                  'another day.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const GroupLabel('Receipt or document number'),
          const SizedBox(height: 10),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _referenceController,
                  enabled: !_isSaving,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'e.g. invoice, order or receipt number',
                    prefixIcon: const Icon(Icons.tag_rounded),
                    fillColor: AppColors.surfaceAlt,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        _referenceDetected
                            ? Icons.auto_awesome_rounded
                            : Icons.info_outline_rounded,
                        size: 15,
                        color: _primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _referenceDetected
                            ? 'Number read from the receipt. It is used to '
                                  'tell whether this receipt was saved '
                                  'before. Correct it if it was read wrongly.'
                            : 'No number was found on the receipt. You can '
                                  'type one from the receipt, or leave it '
                                  'empty. Without a number the items are '
                                  'compared instead.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          GroupLabel(
            'Review the extracted items',
            trailing: Text(
              '${_rows.length} ${_rows.length == 1 ? 'item' : 'items'} found',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              'Check and correct the name, price, quantity and category of '
              'each item.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < _rows.length; index++)
            Padding(
              // The key keeps each form field bound to its own row.
              key: ValueKey<int>(_rows[index].id),
              padding: const EdgeInsets.only(bottom: 14),
              child: FadeSlideIn(
                delay: FadeSlideIn.stagger(index),
                child: _buildRowCard(index),
              ),
            ),
          if (_rows.isEmpty)
            const SoftCard(
              padding: EdgeInsets.zero,
              child: EmptyState(
                icon: Icons.receipt_long_rounded,
                colors: AppColors.amber,
                compact: true,
                title: 'No items were read from this receipt.',
                message: 'Add the items yourself below, or scan it again.',
              ),
            ),
          OutlinedButton.icon(
            onPressed: _isSaving ? null : _addItem,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Item'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text(
              'An item was not read from the receipt? Add it here.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 22),
          const GroupLabel('Receipt check'),
          const SizedBox(height: 10),
          _buildReconciliation(check),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _isSaving ? null : _scanAnother,
            icon: const Icon(Icons.document_scanner_rounded),
            label: const Text('Scan Another Receipt'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _isSaving ? null : _cancelReview,
            icon: const Icon(Icons.close_rounded),
            label: const Text('Cancel'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.dangerText,
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }

  /// A new empty line for an item the scanner did not read.
  void _addItem() {
    setState(() {
      _rows.add(_ReceiptRow(itemName: '', price: null, categoryId: null));
      _edited = true;
    });
  }

  /// Removes a line that was read wrongly (a heading, an address, a total).
  void _removeItem(int index) {
    setState(() {
      final removed = _rows.removeAt(index);
      _edited = true;
      // The card is still on screen for this frame, so its fields are released
      // afterwards.
      WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
    });
  }

  /// Compares the reviewed items, adjusted by discounts, vouchers and shipping,
  /// with the Total Paid printed on the receipt. A difference never blocks
  /// saving: OCR can miss a line, and the student decides whether to correct
  /// the rows.
  _Reconciliation _reconcile() {
    var discount = 0.0;
    var shipping = 0.0;
    final voucherLines = <ReceiptAdjustment>[];
    for (final adjustment in _adjustments) {
      switch (adjustment.kind) {
        case ReceiptAdjustmentKind.discount:
          discount += adjustment.amount;
        case ReceiptAdjustmentKind.voucher:
        case ReceiptAdjustmentKind.other:
          voucherLines.add(adjustment);
        case ReceiptAdjustmentKind.shippingFee:
        case ReceiptAdjustmentKind.shippingDiscount:
          // A fee and a shipping discount cancel each other.
          shipping += adjustment.amount;
      }
    }
    final items = _reviewedTotal;
    return _Reconciliation(
      items: items,
      discount: discount,
      shipping: shipping,
      vouchers: voucherLines,
      calculated:
          items +
          discount +
          shipping +
          voucherLines.fold(0.0, (sum, line) => sum + line.amount),
      totalPaid: _totalPaid,
    );
  }

  Widget _buildReconciliation(_Reconciliation check) {
    Widget line(String label, double value, {bool bold = false, Color? color}) {
      final style = TextStyle(
        fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        fontSize: bold ? 16 : 14,
        color: color ?? (bold ? AppColors.ink : AppColors.inkSoft),
      );
      final sign = value < 0 ? '-' : '';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(label, style: style)),
            Text('$sign RM ${value.abs().toStringAsFixed(2)}', style: style),
          ],
        ),
      );
    }

    final difference = check.difference;

    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line('Items total', check.items),
          if (check.discount != 0) line('Discount', check.discount),
          for (final voucher in check.vouchers)
            line(
              voucher.label.isNotEmpty
                  ? voucher.label
                  : voucher.kind == ReceiptAdjustmentKind.voucher
                  ? 'Voucher'
                  : 'Other',
              voucher.amount,
            ),
          if (check.shipping.abs() >= 0.005)
            line('Shipping (fee less discount)', check.shipping),
          const Divider(height: 18),
          line(
            'Calculated total',
            check.calculated,
            bold: true,
            color: _primary,
          ),
          if (check.totalPaid != null)
            line('Total Paid on receipt', check.totalPaid!),
          const SizedBox(height: 8),
          if (difference == null)
            Text(
              'Total Paid was not detected on the receipt, so the total '
              'could not be compared.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            )
          else if (check.matches)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.safe.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded, size: 16, color: AppColors.safe),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Matches the Total Paid on the receipt.',
                      style: TextStyle(
                        color: AppColors.safe,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            InfoBanner(
              icon: Icons.warning_amber_rounded,
              color: AppColors.warning,
              message:
                  'Difference: ${difference < 0 ? '-' : '+'} RM '
                  '${difference.abs().toStringAsFixed(2)} '
                  '(calculated total minus Total Paid). Check the items above '
                  'before saving. If an item looks missing or wrong, retake '
                  'the photo: lay the receipt flat in good light and keep the '
                  'whole receipt inside the frame.',
            ),
        ],
      ),
    );
  }

  Widget _buildRowCard(int index) {
    final row = _rows[index];
    final price = double.tryParse(row.priceController.text.trim()) ?? 0;
    final quantity = int.tryParse(row.quantityController.text.trim()) ?? 0;

    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: AppGradients.primary,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: AppShadows.glow(
                      AppColors.violetBright,
                      strength: 0.25,
                    ),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Item ${index + 1}',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                // The line total, updated as the price or quantity changes.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft.withValues(
                      alpha: AppColors.isDark ? 0.7 : 1,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'RM ${(price * quantity).toStringAsFixed(2)}',
                    style: TextStyle(
                      color: _primary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_rows.length > 1)
                  IconButton(
                    tooltip: 'Remove this item',
                    onPressed: _isSaving ? null : () => _removeItem(index),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    color: AppColors.dangerText,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
          TextFormField(
            controller: row.nameController,
            textCapitalization: TextCapitalization.words,
            // A corrected name is matched again, unless the student already
            // picked the category themselves.
            onChanged: (name) {
              if (row.categoryChosenManually) return;
              setState(() => row.categoryId = _catalogue.suggest(name));
            },
            decoration: _fieldDecoration(
              label: 'Item name',
              icon: Icons.shopping_bag_outlined,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter the item name';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: row.priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: _fieldDecoration(
                    label: 'Price (RM)',
                    icon: Icons.payments_outlined,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter the price';
                    }
                    final price = double.tryParse(value.trim());
                    if (price == null || !price.isFinite || price <= 0) {
                      return 'Enter a valid price greater than RM 0';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: QuantityStepper(
                  controller: row.quantityController,
                  enabled: !_isSaving,
                  onChanged: (_) => setState(() {}),
                  validator: _validateQuantity,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            // Rebuilt when a suggestion changes the category, because
            // initialValue is only read once.
            key: ValueKey<(int, String?)>((row.id, row.categoryId)),
            initialValue: row.categoryId,
            isExpanded: true,
            borderRadius: BorderRadius.circular(AppRadii.md),
            dropdownColor: AppColors.surface,
            decoration:
                _fieldDecoration(
                  label: 'Category',
                  icon: Icons.category_outlined,
                ).copyWith(
                  helperText: row.categoryId == null
                      ? 'No automatic match. Please select a category.'
                      : null,
                ),
            hint: const Text('Select a category'),
            items: _catalogue.categories
                .map(
                  (category) => DropdownMenuItem<String>(
                    value: category.categoryId,
                    child: Row(
                      children: [
                        CategoryBadge(iconName: category.icon, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            category.categoryName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
            onChanged: _isSaving
                ? null
                : (value) => setState(() {
                    row.categoryId = value;
                    row.categoryChosenManually = true;
                  }),
            validator: (value) =>
                value == null ? 'Please select a category' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: row.noteController,
            maxLength: 200,
            decoration: _fieldDecoration(
              label: 'Note (optional)',
              icon: Icons.sticky_note_2_outlined,
            ).copyWith(counterText: ''),
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      isDense: true,
      fillColor: AppColors.surfaceAlt,
    );
  }
}

/// The receipt check figures, worked out once per build for the hero and the
/// check card.
class _Reconciliation {
  const _Reconciliation({
    required this.items,
    required this.discount,
    required this.shipping,
    required this.vouchers,
    required this.calculated,
    required this.totalPaid,
  });

  final double items;
  final double discount;
  final double shipping;
  final List<ReceiptAdjustment> vouchers;
  final double calculated;
  final double? totalPaid;

  /// Calculated total minus Total Paid, or null when no Total Paid was read.
  double? get difference {
    final paid = totalPaid;
    return paid == null ? null : calculated - paid;
  }

  bool get matches {
    final difference = this.difference;
    return difference != null && difference.abs() < 0.005;
  }
}

/// Shared quantity validation message (UCD006 and UCD007).
String? _validateQuantity(String? value) {
  final quantity = int.tryParse((value ?? '').trim());
  if (quantity == null || quantity < 1) {
    return 'Enter a quantity of at least 1';
  }
  return null;
}

/// One editable line of the review list.
class _ReceiptRow {
  _ReceiptRow({
    required String itemName,
    required double? price,
    required this.categoryId,
    int quantity = 1,
  }) : nameController = TextEditingController(text: itemName),
       priceController = TextEditingController(
         text: price == null ? '' : price.toStringAsFixed(2),
       ),
       quantityController = TextEditingController(text: '$quantity'),
       noteController = TextEditingController();

  factory _ReceiptRow.fromScannedItem(ScannedItem item) {
    return _ReceiptRow(
      itemName: item.itemName,
      price: item.price,
      quantity: item.quantity,
      // Null when no keyword matched, so the dropdown stays unselected and the
      // student chooses the category (SRS UCD007 alternative 2.3).
      categoryId: item.suggestedCategoryId,
    ).._putNote(item.note);
  }

  void _putNote(String text) => noteController.text = text;

  static int _nextId = 0;

  /// Stable identity so each review card keeps its own form fields.
  final int id = _nextId++;

  final TextEditingController nameController;
  final TextEditingController priceController;
  final TextEditingController quantityController;
  final TextEditingController noteController;
  String? categoryId;

  /// True once the student picked the category from the dropdown. A
  /// suggestion from the item name never replaces that choice.
  bool categoryChosenManually = false;

  void dispose() {
    nameController.dispose();
    priceController.dispose();
    quantityController.dispose();
    noteController.dispose();
  }
}

// -------------------------------------------------------------------- heroes

/// Before scanning: a receipt under a sweeping scan beam, and what happens to
/// the photo.
class _ChooserHero extends StatelessWidget {
  const _ChooserHero();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const FadeSlideIn(
          delay: Duration(milliseconds: 40),
          child: _ScannerFrame(width: 150, height: 176),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.spark,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'ON-DEVICE OCR',
                  style: TextStyle(
                    color: AppColors.night,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Scan your receipt',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The receipt is read on this phone only. The image is not '
                'uploaded anywhere.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.74),
                  fontSize: 13.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// While reading: the chosen photo itself under the scan beam.
class _ProcessingHero extends StatelessWidget {
  const _ProcessingHero({required this.imagePath});

  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ScannerFrame(width: 190, height: 230, imagePath: imagePath),
        const SizedBox(height: 18),
        const Text(
          'Reading the receipt...',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Finding items, prices and the date',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _UnreadableHero extends StatelessWidget {
  const _UnreadableHero({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const GradientIconTile(
          icon: Icons.receipt_long_rounded,
          colors: AppColors.rose,
          size: 72,
          circle: true,
        ),
        const SizedBox(height: 16),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            height: 1.4,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

/// After reading: the photo, how many items were found, the calculated total
/// and whether it matches the Total Paid.
class _ReviewHero extends StatelessWidget {
  const _ReviewHero({
    required this.imagePath,
    required this.itemCount,
    required this.check,
  });

  final String? imagePath;
  final int itemCount;
  final _Reconciliation check;

  @override
  Widget build(BuildContext context) {
    final difference = check.difference;
    final (IconData icon, String label, Color color) = difference == null
        ? (
            Icons.help_outline_rounded,
            'Total Paid not detected',
            Colors.white.withValues(alpha: 0.8),
          )
        : check.matches
        ? (Icons.verified_rounded, 'Matches Total Paid', AppColors.spark)
        : (
            Icons.warning_amber_rounded,
            'Differs by RM ${difference.abs().toStringAsFixed(2)}',
            const Color(0xFFFDE68A),
          );

    return FadeSlideIn(
      delay: const Duration(milliseconds: 40),
      child: TiltOnTouch(
        child: GlassCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _PhotoThumb(imagePath: imagePath),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 13,
                            color: AppColors.spark,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '$itemCount ${itemCount == 1 ? 'item' : 'items'} read',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Calculated total',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AnimatedAmount(
                        value: check.calculated,
                        duration: const Duration(milliseconds: 700),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(icon, size: 15, color: color),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: color,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The scanned photo as a small portrait, or a receipt drawing without one.
class _PhotoThumb extends StatelessWidget {
  const _PhotoThumb({required this.imagePath});

  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    return Container(
      width: 78,
      height: 100,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.4),
          width: 2,
        ),
        boxShadow: AppShadows.glow(AppColors.spark, strength: 0.3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: path == null
            ? const _ReceiptDrawing()
            : Image.file(
                File(path),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const _ReceiptDrawing(),
              ),
      ),
    );
  }
}

/// A receipt (or the scanned photo) in a frame with glowing corner brackets
/// and a scan beam sweeping up and down.
class _ScannerFrame extends StatefulWidget {
  const _ScannerFrame({
    required this.width,
    required this.height,
    this.imagePath,
  });

  final double width;
  final double height;
  final String? imagePath;

  @override
  State<_ScannerFrame> createState() => _ScannerFrameState();
}

class _ScannerFrameState extends State<_ScannerFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.value = 0.4;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.imagePath;
    const inset = 14.0;

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(inset),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: AppShadows.glow(AppColors.spark, strength: 0.3),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: path == null
                      ? const _ReceiptDrawing()
                      : Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const _ReceiptDrawing(),
                        ),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: CustomPaint(painter: _CornerBracketsPainter()),
          ),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_controller.value);
              return Positioned(
                left: 4,
                right: 4,
                top: inset + t * (widget.height - inset * 2 - 3),
                child: child!,
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 3,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0x0067E8F9),
                        AppColors.spark,
                        AppColors.lilac,
                        Color(0x00C4B5FD),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: AppShadows.glow(AppColors.spark, strength: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Glowing L-shaped corners, like a camera's scan frame.
class _CornerBracketsPainter extends CustomPainter {
  const _CornerBracketsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const length = 22.0;
    const radius = 10.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = AppColors.spark;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = AppColors.spark.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    Path corner(Offset origin, double dx, double dy) => Path()
      ..moveTo(origin.dx, origin.dy + dy * length)
      ..lineTo(origin.dx, origin.dy + dy * radius)
      ..quadraticBezierTo(
        origin.dx,
        origin.dy,
        origin.dx + dx * radius,
        origin.dy,
      )
      ..lineTo(origin.dx + dx * length, origin.dy);

    const e = 2.0;
    final corners = [
      corner(const Offset(e, e), 1, 1),
      corner(Offset(size.width - e, e), -1, 1),
      corner(Offset(e, size.height - e), 1, -1),
      corner(Offset(size.width - e, size.height - e), -1, -1),
    ];
    for (final path in corners) {
      canvas.drawPath(path, glow);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_CornerBracketsPainter oldDelegate) => false;
}

/// A plain paper receipt drawn with lines, used when there is no photo.
class _ReceiptDrawing extends StatelessWidget {
  const _ReceiptDrawing();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          // As many lines as fit, so the drawing also works as a thumbnail.
          final lines = ((constraints.maxHeight - 50) / 13).floor().clamp(1, 6);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: width * 0.5,
                  height: 7,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC7CBE0),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              for (final share in const [
                0.8,
                0.6,
                0.72,
                0.5,
                0.66,
                0.4,
              ].take(lines))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: width * share * 0.7,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E5F1),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: width * 0.16,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD3D7E8),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              Row(
                children: [
                  Container(
                    width: width * 0.3,
                    height: 7,
                    decoration: BoxDecoration(
                      color: const Color(0xFF818CF8),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: width * 0.22,
                    height: 7,
                    decoration: BoxDecoration(
                      color: const Color(0xFF818CF8),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

// --------------------------------------------------------------------- body

/// A tall choice card for the camera or the gallery.
class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: SoftCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: Stack(
            children: [
              Positioned(
                right: -50,
                top: -50,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        colors.last.withValues(alpha: dark ? 0.32 : 0.13),
                        colors.last.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GradientIconTile(icon: icon, colors: colors, size: 52),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      style: TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Capture, review, save: the three steps of a scan.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    const steps = [
      (
        Icons.document_scanner_rounded,
        'Capture',
        'Take or pick a clear photo of the whole receipt.',
      ),
      (
        Icons.fact_check_rounded,
        'Review',
        'Check each item, its price, quantity and category.',
      ),
      (
        Icons.check_circle_rounded,
        'Save',
        'Every item is saved as an expense, with the photo.',
      ),
    ];

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        children: [
          for (var index = 0; index < steps.length; index++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppGradients.primary,
                          boxShadow: AppShadows.glow(
                            AppColors.violetBright,
                            strength: 0.25,
                          ),
                        ),
                        child: Icon(
                          steps[index].$1,
                          size: 17,
                          color: Colors.white,
                        ),
                      ),
                      if (index < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AppColors.primary.withValues(alpha: 0.5),
                                  AppColors.primary.withValues(alpha: 0.1),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${index + 1}. ${steps[index].$2}',
                            style: TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            steps[index].$3,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12.5,
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Placeholder item cards that breathe while the receipt is read.
class _ReadingSkeleton extends StatefulWidget {
  const _ReadingSkeleton();

  @override
  State<_ReadingSkeleton> createState() => _ReadingSkeletonState();
}

class _ReadingSkeletonState extends State<_ReadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
      ),
    );

    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(_controller),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupLabel('Items'),
          const SizedBox(height: 10),
          for (var index = 0; index < 3; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(140.0 - index * 20, 12),
                          const SizedBox(height: 8),
                          bar(90, 10),
                        ],
                      ),
                    ),
                    bar(56, 14),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
