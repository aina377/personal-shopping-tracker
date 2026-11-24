import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_category.dart';
import '../models/category_catalogue.dart';
import '../services/budget_alert_service.dart';
import '../services/category_service.dart';
import '../services/expense_service.dart';
import '../services/receipt_image.dart';
import '../services/receipt_service.dart';
import '../widgets/category_badge.dart';
import '../widgets/purchase_date_time_field.dart';
import 'mlkit_ocr_service.dart';
import 'ocr_service.dart';

/// UCD007 Scan Receipt.
///
/// Take Photo or Upload from Gallery, read the receipt with on-device OCR,
/// review and correct every extracted line, and only then save the lines as
/// expenses with the source "receipt". The image itself is never uploaded.
class ReceiptScanPage extends StatefulWidget {
  const ReceiptScanPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<ReceiptScanPage> createState() => _ReceiptScanPageState();
}

enum _ScanStage { chooseSource, processing, review, unreadable }

class _ReceiptScanPageState extends State<ReceiptScanPage> {
  static const Color _background = Color(0xFFF7F8F5);
  static const Color _primary = Color(0xFF547A65);
  static const Color _border = Color(0xFFE0E5DE);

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
  final ImagePicker _imagePicker = ImagePicker();
  final OcrService _ocrService = MlKitOcrService();
  final ExpenseService _expenseService = ExpenseService();
  final ReceiptService _receiptService = ReceiptService();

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
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCategories());
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _ocrService.dispose();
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
      row.categoryId ??= _catalogue.suggest(row.nameController.text);
    }
  }

  // ---------------------------------------------------------------- scanning

  Future<void> _scan(ImageSource source) async {
    if (_stage == _ScanStage.processing) return;

    final String imagePath;
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        // Keeps a large emulator screenshot inside memory while leaving more
        // than enough resolution for the text recogniser.
        maxWidth: 1600,
        imageQuality: 90,
      );
      if (picked == null) return; // The student cancelled the picker.
      imagePath = picked.path;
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
      _imagePath = imagePath;
    });

    try {
      final result = await _ocrService.parseReceipt(imagePath);
      if (!mounted) return;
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
        _stage = _ScanStage.review;
      });
    } on OcrPermissionDeniedException {
      if (!mounted) return;
      setState(() => _stage = _ScanStage.chooseSource);
      _showMessage(_permissionMessage, isError: true);
    } on OcrUnreadableException {
      if (!mounted) return;
      setState(() => _stage = _ScanStage.unreadable);
    } catch (_) {
      if (!mounted) return;
      setState(() => _stage = _ScanStage.unreadable);
    }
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
    });
  }

  /// Asks before throwing away edits on the review screen. Returns true when
  /// it is fine to discard the scanned data.
  Future<bool> _confirmDiscard() async {
    if (!_edited) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard scanned receipt?'),
        content: const Text(
          'You have changed the scanned items. Nothing will be saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Discard'),
          ),
        ],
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

    final drafts = _rows
        .map(
          (row) => ReceiptExpenseDraft(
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
          ),
        )
        .toList(growable: false);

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

  /// Compresses the scanned photo and stores it. Returns null when there is no
  /// photo to store.
  Future<String?> _storeReceiptPhoto() async {
    final path = _imagePath;
    if (path == null) return null;

    final original = await File(path).readAsBytes();
    // Decoding and re-encoding a large photo takes a moment, so it runs off
    // the main thread to keep the screen responsive.
    final jpeg = await compute(ReceiptImage.compress, original);
    return _receiptService.saveReceipt(
      studentId: widget.studentId,
      jpeg: jpeg,
    );
  }

  Category _categoryById(String? categoryId) {
    return _catalogue.find(categoryId: categoryId) ?? Category.unknown;
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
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
    return PopScope<bool>(
      canPop: !guardReview,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancelReview();
      },
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          title: const Text(
            'Scan Receipt',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: _background,
        ),
        body: SafeArea(child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    switch (_stage) {
      case _ScanStage.chooseSource:
        return _buildSourceChooser();
      case _ScanStage.processing:
        return _buildProcessing();
      case _ScanStage.unreadable:
        return _buildUnreadable();
      case _ScanStage.review:
        return _buildReview();
    }
  }

  Widget _buildSourceChooser() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Scan your receipt',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'The receipt is read on this phone only. The image is not '
            'uploaded anywhere.',
            style: TextStyle(color: Colors.grey, fontSize: 14),
          ),
          const SizedBox(height: 28),
          _SourceCard(
            icon: Icons.photo_library_outlined,
            title: 'Upload from Gallery',
            subtitle: 'Pick a receipt photo already saved on this device.',
            onTap: () => _scan(ImageSource.gallery),
          ),
          const SizedBox(height: 14),
          _SourceCard(
            icon: Icons.photo_camera_outlined,
            title: 'Take Photo',
            subtitle: 'Use the camera to capture the receipt now.',
            onTap: () => _scan(ImageSource.camera),
          ),
          const SizedBox(height: 24),
          _InfoBanner(
            text:
                'Every item read from the receipt is shown for review. '
                'Nothing is saved until you confirm it.',
          ),
        ],
      ),
    );
  }

  Widget _buildProcessing() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: _primary),
          SizedBox(height: 18),
          Text('Reading the receipt...'),
        ],
      ),
    );
  }

  Widget _buildUnreadable() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Icon(
            Icons.receipt_long_outlined,
            size: 72,
            color: Colors.red.shade300,
          ),
          const SizedBox(height: 18),
          const Text(
            _unreadableMessage,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _restart,
              icon: const Icon(Icons.refresh),
              label: const Text(
                'Try Another Image',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 54,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(false),
              icon: const Icon(Icons.edit_outlined),
              label: const Text(
                'Enter Expense Manually',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _primary,
                side: const BorderSide(color: _primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReview() {
    final imagePath = _imagePath;

    return Form(
      key: _formKey,
      // Any typed change or category choice counts as an edit.
      onChanged: () {
        // Rebuild once so the Back button guard switches on.
        if (!_edited) setState(() => _edited = true);
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Review the extracted items',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Check and correct the name, price, quantity and category of '
              'each item, and the purchase date and time. ${_rows.length} '
              '${_rows.length == 1 ? 'item' : 'items'} found.',
              style: const TextStyle(color: Colors.grey, fontSize: 14),
            ),
            const SizedBox(height: 18),
            if (imagePath != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(
                  File(imagePath),
                  height: 140,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            const SizedBox(height: 18),
            const Text(
              'Purchase date and time',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              _dateDetected
                  ? _purchaseTime == null
                        ? 'Date read from the receipt. No time was printed, '
                              'so the time is off. Tap the clock icon to add '
                              'one.'
                        : 'Date and time read from the receipt.'
                  : 'No date was detected on the receipt, so today is used. '
                        'Change it if the purchase was on another day.',
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 10),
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
            const SizedBox(height: 12),
            for (var index = 0; index < _rows.length; index++)
              Padding(
                // The key keeps each form field bound to its own row.
                key: ValueKey<int>(_rows[index].id),
                padding: const EdgeInsets.only(bottom: 14),
                child: _buildRowCard(index),
              ),
            if (_rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No items were read from this receipt. Scan it again or '
                  'enter the expense manually.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            const SizedBox(height: 4),
            _buildReconciliation(),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                onPressed: _isSaving || _rows.isEmpty
                    ? null
                    : _saveReviewedItems,
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _isSaving ? 'Saving...' : 'Save Expenses',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton.icon(
                onPressed: _isSaving ? null : _scanAnother,
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text(
                  'Scan Another Receipt',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primary,
                  side: const BorderSide(color: _primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: TextButton.icon(
                onPressed: _isSaving ? null : _cancelReview,
                icon: const Icon(Icons.close),
                label: const Text(
                  'Cancel',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Compares the reviewed items, adjusted by discounts, vouchers and shipping,
  /// with the Total Paid printed on the receipt, and shows the difference
  /// before anything is saved. A difference never blocks saving: OCR can miss a
  /// line, and the student decides whether to correct the rows.
  Widget _buildReconciliation() {
    var discount = 0.0;
    var shipping = 0.0;
    final voucherLines = <ReceiptAdjustment>[];
    for (final adjustment in _adjustments) {
      switch (adjustment.kind) {
        case ReceiptAdjustmentKind.discount:
          discount += adjustment.amount;
        case ReceiptAdjustmentKind.voucher:
          voucherLines.add(adjustment);
        case ReceiptAdjustmentKind.shippingFee:
        case ReceiptAdjustmentKind.shippingDiscount:
          // A fee and a shipping discount cancel each other.
          shipping += adjustment.amount;
      }
    }

    final items = _reviewedTotal;
    final calculated =
        items +
        discount +
        shipping +
        voucherLines.fold(0.0, (sum, line) => sum + line.amount);
    final totalPaid = _totalPaid;
    final difference = totalPaid == null ? null : calculated - totalPaid;
    final matches = difference != null && difference.abs() < 0.005;

    Widget line(String label, double value, {bool bold = false, Color? color}) {
      final style = TextStyle(
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        fontSize: bold ? 16 : 14,
        color: color,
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

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line('Items total', items),
          if (discount != 0) line('Discount', discount),
          for (final voucher in voucherLines)
            line(
              voucher.label.isEmpty ? 'Voucher' : voucher.label,
              voucher.amount,
            ),
          if (shipping.abs() >= 0.005)
            line('Shipping (fee less discount)', shipping),
          const Divider(height: 18),
          line('Calculated total', calculated, bold: true, color: _primary),
          if (totalPaid != null) line('Total Paid on receipt', totalPaid),
          const SizedBox(height: 6),
          if (difference == null)
            const Text(
              'Total Paid was not detected on the receipt, so the total '
              'could not be compared.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            )
          else if (matches)
            Text(
              'Matches the Total Paid on the receipt.',
              style: TextStyle(color: Colors.green.shade700, fontSize: 13),
            )
          else
            Text(
              'Difference: ${difference < 0 ? '-' : '+'} RM '
              '${difference.abs().toStringAsFixed(2)} '
              '(calculated total minus Total Paid). Check the items above '
              'before saving.',
              style: TextStyle(
                color: Colors.orange.shade800,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRowCard(int index) {
    final row = _rows[index];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Item ${index + 1}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          TextFormField(
            controller: row.nameController,
            textCapitalization: TextCapitalization.words,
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
                child: TextFormField(
                  controller: row.quantityController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: _fieldDecoration(
                    label: 'Qty',
                    icon: Icons.numbers_outlined,
                  ),
                  validator: _validateQuantity,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: row.categoryId,
            isExpanded: true,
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
                : (value) => setState(() => row.categoryId = value),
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
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _border),
      ),
    );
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
  }) : nameController = TextEditingController(text: itemName),
       priceController = TextEditingController(
         text: price == null ? '' : price.toStringAsFixed(2),
       ),
       quantityController = TextEditingController(text: '1'),
       noteController = TextEditingController();

  factory _ReceiptRow.fromScannedItem(ScannedItem item) {
    return _ReceiptRow(
      itemName: item.itemName,
      price: item.price,
      // Null when no keyword matched, so the dropdown stays unselected and the
      // student chooses the category (SRS UCD007 alternative 2.3).
      categoryId: item.suggestedCategoryId,
    );
  }

  static int _nextId = 0;

  /// Stable identity so each review card keeps its own form fields.
  final int id = _nextId++;

  final TextEditingController nameController;
  final TextEditingController priceController;
  final TextEditingController quantityController;
  final TextEditingController noteController;
  String? categoryId;

  void dispose() {
    nameController.dispose();
    priceController.dispose();
    quantityController.dispose();
    noteController.dispose();
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE0E5DE)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                  color: Color(0xFFEAF0EB),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: const Color(0xFF547A65)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0EB),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFF547A65)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Color(0xFF365744), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
