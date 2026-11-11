import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_category.dart';
import '../services/budget_alert_service.dart';
import '../services/expense_service.dart';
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

  static final List<Category> _categories = Category.defaults
      .map(
        (seed) => Category(
          categoryId: seed.id,
          adminId: '',
          categoryName: seed.name,
          description: seed.description,
          icon: seed.icon,
          createdAt: null,
          updatedAt: null,
        ),
      )
      .toList(growable: false);

  final _formKey = GlobalKey<FormState>();
  final ImagePicker _imagePicker = ImagePicker();
  final OcrService _ocrService = MlKitOcrService();
  final ExpenseService _expenseService = ExpenseService();

  final List<_ReceiptRow> _rows = <_ReceiptRow>[];

  _ScanStage _stage = _ScanStage.chooseSource;
  String? _imagePath;
  DateTime? _detectedDate;
  List<ReceiptAdjustment> _adjustments = const <ReceiptAdjustment>[];
  double? _totalPaid;
  bool _isSaving = false;

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _ocrService.dispose();
    super.dispose();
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
      setState(() {
        // A receipt without a readable date silently falls back to the current
        // date and time when it is saved (SRS UCD007 alternative 2.2).
        _detectedDate = result.purchaseDate;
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
  }

  void _removeRow(int index) {
    final row = _rows.removeAt(index);
    row.dispose();
    setState(() {});
  }

  void _restart() {
    _replaceRows(const <ScannedItem>[]);
    setState(() {
      _stage = _ScanStage.chooseSource;
      _imagePath = null;
      _detectedDate = null;
      _adjustments = const <ReceiptAdjustment>[];
      _totalPaid = null;
    });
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
            dateTime: _detectedDate,
          ),
        )
        .toList(growable: false);

    try {
      await _expenseService.createExpensesFromReceipt(
        studentId: widget.studentId,
        drafts: drafts,
      );

      // UCD019: several receipt lines at once can cross a budget threshold.
      // The expenses are already stored, so an alert failure is ignored.
      try {
        await BudgetAlertService().evaluate(studentId: widget.studentId);
      } catch (_) {
        // Ignored on purpose, see above.
      }

      if (!mounted) return;
      _showMessage(_successMessage);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage(_saveFailureMessage, isError: true);
    }
  }

  Category _categoryById(String? categoryId) {
    return _categories.firstWhere(
      (category) => category.categoryId == categoryId,
      orElse: () => Category.unknown,
    );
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
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text(
          'Scan Receipt',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: _background,
      ),
      body: SafeArea(child: _buildBody()),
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
              'Correct the name, price, quantity and category, and remove any '
              'line that was read wrongly. ${_rows.length} '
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
            _InfoBanner(
              text: _detectedDate == null
                  ? 'No date was detected on the receipt, so the current date '
                        'and time will be recorded.'
                  : 'Receipt date detected: ${_formatDate(_detectedDate!)}.',
            ),
            const SizedBox(height: 18),
            for (var index = 0; index < _rows.length; index++)
              Padding(
                // The key keeps each form field bound to its own row when a
                // wrongly extracted line is removed from the middle.
                key: ValueKey<int>(_rows[index].id),
                padding: const EdgeInsets.only(bottom: 14),
                child: _buildRowCard(index),
              ),
            if (_rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Every line was removed. Scan the receipt again or enter the '
                  'expense manually.',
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
                onPressed: _isSaving ? null : _restart,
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'Item ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                tooltip: 'Remove this item',
                onPressed: _isSaving ? null : () => _removeRow(index),
                icon: Icon(Icons.delete_outline, color: Colors.red.shade600),
              ),
            ],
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
            decoration: _fieldDecoration(
              label: 'Category',
              icon: Icons.category_outlined,
            ).copyWith(
              helperText: row.categoryId == null
                  ? 'Tiada padanan automatik. Sila pilih kategori.'
                  : null,
            ),
            hint: const Text('Select a category'),
            items: _categories
                .map(
                  (category) => DropdownMenuItem<String>(
                    value: category.categoryId,
                    child: Text(category.categoryName),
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

  static String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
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

  /// Stable identity so the review list can be keyed while rows are removed.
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
