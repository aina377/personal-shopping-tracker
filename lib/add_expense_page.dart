import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'models/app_category.dart';
import 'models/category_catalogue.dart';
import 'models/expense.dart';
import 'ocr/receipt_scan_page.dart';
import 'services/budget_alert_service.dart';
import 'services/category_service.dart';
import 'services/expense_service.dart';
import 'services/receipt_image.dart';
import 'services/receipt_service.dart';
import 'widgets/category_badge.dart';
import 'widgets/purchase_date_time_field.dart';
import 'widgets/quantity_stepper.dart';
import 'widgets/receipt_photo_card.dart';
import 'widgets/ui/ui.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({
    required this.studentId,
    this.existingExpense,
    this.clock = DateTime.now,
    this.categoryLoader,
    this.imagePicker,
    super.key,
  });

  final String studentId;
  final Expense? existingExpense;

  /// Injected only by tests; the app uses the device camera and gallery.
  final ImagePicker? imagePicker;

  /// Source of the current local time for the default date and time. Tests
  /// pass a fixed time; the app uses [DateTime.now].
  final Clock clock;

  /// Loads the category catalogue. Injected only by tests; the app reads the
  /// administrator's `categories` collection so a category the administrator
  /// adds appears here.
  final Future<List<Category>> Function()? categoryLoader;

  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
  /// Empty until [_loadCategories] finishes.
  CategoryCatalogue _catalogue = CategoryCatalogue(const <Category>[]);
  bool _categoriesLoading = true;

  final _formKey = GlobalKey<FormState>();
  final _itemNameController = TextEditingController();
  final _priceController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _noteController = TextEditingController();
  // Created on first use, so the form can be opened without Firebase in
  // widget tests.
  late final _expenseService = ExpenseService();
  late final _budgetAlertService = BudgetAlertService();
  late final _receiptService = ReceiptService();

  /// A receipt photo picked in this form, already compressed, that is stored
  /// only when the expense is saved.
  Uint8List? _newPhoto;

  /// True when the student removed the photo the expense already had.
  bool _photoRemoved = false;

  /// True while a picked photo is being compressed.
  bool _preparingPhoto = false;

  /// The photo the expense had when the form opened, if any.
  String? get _existingReceiptId {
    final id = widget.existingExpense?.receiptId;
    return id == null || id.isEmpty ? null : id;
  }

  /// Null until the student or the keyword suggestion chooses a category.
  String? _selectedCategory;

  /// True once the student picked a category themselves (or is editing an
  /// existing expense). A suggestion never overwrites that choice.
  bool _categoryChosenManually = false;

  /// True while [_selectedCategory] came from the item name keywords.
  bool _categorySuggested = false;

  /// Purchase date (day only) and optional time. Every time the form opens
  /// for a new expense they start at the current local date and time, with
  /// the time on; the student may correct them, for example for a purchase
  /// made yesterday.
  late DateTime _purchaseDate;
  TimeOfDay? _purchaseTime;

  /// False while the fields are untouched, so an edited expense keeps its
  /// stored date and time exactly.
  bool _dateTimeEdited = false;

  bool _isSaving = false;

  @override
  void dispose() {
    _itemNameController.removeListener(_suggestCategory);
    _itemNameController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final expense = widget.existingExpense;
    // Computed here, once per opening of the form, from the device's local
    // clock. Nothing is cached between openings.
    final when = expense?.dateTime ?? widget.clock();
    _purchaseDate = DateTime(when.year, when.month, when.day);
    _purchaseTime = expense == null || expense.hasTime
        ? TimeOfDay.fromDateTime(when)
        : null;

    unawaited(_loadCategories());

    if (expense == null) {
      _itemNameController.addListener(_suggestCategory);
      return;
    }

    // An existing expense already has a category the student chose.
    _categoryChosenManually = true;

    _itemNameController.text = expense.itemName;
    _priceController.text = expense.price.toStringAsFixed(2);
    _quantityController.text = expense.quantity.toString();
    _noteController.text = expense.note;
  }

  /// Reads the catalogue the administrator maintains. Falls back to the seeded
  /// defaults when nothing is stored yet or Firestore cannot be reached, so the
  /// form can always be completed.
  Future<void> _loadCategories() async {
    CategoryCatalogue catalogue;
    try {
      final loader = widget.categoryLoader ?? CategoryService().fetchCategories;
      catalogue = CategoryCatalogue.fromStored(await loader());
    } catch (_) {
      catalogue = CategoryCatalogue.defaults;
    }
    if (!mounted) return;

    setState(() {
      _catalogue = catalogue;
      _categoriesLoading = false;

      final expense = widget.existingExpense;
      if (expense != null) {
        // Match by identifier first, so a renamed category still resolves.
        _selectedCategory = catalogue
            .find(
              categoryId: expense.categoryId,
              categoryName: expense.categoryName,
            )
            ?.categoryId;
      } else if (!catalogue.contains(_selectedCategory)) {
        _selectedCategory = null;
        _categorySuggested = false;
      }
    });

    if (widget.existingExpense == null) _suggestCategory();
  }

  /// Pre-selects a category from the item name, using the same keyword
  /// matching as Scan Receipt. It only fills an empty or suggested choice; a
  /// category the student picked is never overwritten.
  void _suggestCategory() {
    if (_categoryChosenManually) return;

    // Covers every category the administrator manages, not only the defaults.
    final suggestion = _catalogue.suggest(_itemNameController.text);

    if (suggestion == _selectedCategory &&
        _categorySuggested == (suggestion != null)) {
      // Nothing changed, but the no-match hint may need to appear.
      setState(() {});
      return;
    }
    setState(() {
      _selectedCategory = suggestion;
      _categorySuggested = suggestion != null;
    });
  }

  String? get _categoryHelperText {
    if (_categorySuggested) return 'Suggested from item name';
    if (_selectedCategory == null &&
        _itemNameController.text.trim().isNotEmpty) {
      // Same hint as the Scan Receipt review when no keyword matches.
      return 'No automatic match. Please select a category.';
    }
    return null;
  }

  /// UCD007 entry point. The receipt screen saves its own reviewed expenses,
  /// so this form only closes itself when something was saved.
  Future<void> _openReceiptScan() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (context) => ReceiptScanPage(studentId: widget.studentId),
      ),
    );

    if (!mounted || saved != true) return;

    Navigator.pop(context, <String, dynamic>{'source': 'receipt'});
  }

  Future<void> _attachPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await (widget.imagePicker ?? ImagePicker()).pickImage(
        source: source,
        maxWidth: 2000,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      setState(() => _preparingPhoto = true);
      final original = await picked.readAsBytes();
      final jpeg = await compute(ReceiptImage.compress, original);
      if (!mounted) return;
      setState(() {
        _newPhoto = jpeg;
        _preparingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _preparingPhoto = false);
      showAppMessage(
        context,
        'That photo could not be used. Please choose another one.',
        isError: true,
      );
    }
  }

  void _removePhoto() {
    setState(() {
      _newPhoto = null;
      if (_existingReceiptId != null) _photoRemoved = true;
    });
  }

  Future<void> _saveExpense() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final itemName = _itemNameController.text.trim();
    final price = double.parse(_priceController.text.trim());
    final quantity = int.parse(_quantityController.text.trim());
    final note = _noteController.text.trim();
    final existingExpense = widget.existingExpense;
    // The saved value is what the fields show, in local time: the moment the
    // form opened for a new expense, or what the student entered. An existing
    // expense whose fields were not touched keeps its stored value untouched.
    final DateTime purchaseDate;
    final bool hasTime;
    if (existingExpense != null && !_dateTimeEdited) {
      purchaseDate = existingExpense.dateTime;
      hasTime = existingExpense.hasTime;
    } else {
      purchaseDate = PurchaseDateTimeField.combine(
        _purchaseDate,
        _purchaseTime,
      );
      hasTime = _purchaseTime != null;
    }
    final category =
        _catalogue.find(categoryId: _selectedCategory) ?? Category.unknown;

    // A newly attached photo is stored first, so the expense can point at it.
    String? newReceiptId;
    final newPhoto = _newPhoto;
    if (newPhoto != null) {
      try {
        newReceiptId = await _receiptService.saveReceipt(
          studentId: widget.studentId,
          jpeg: newPhoto,
        );
      } catch (error) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        showAppMessage(
          context,
          'The receipt photo could not be saved '
          '(${ReceiptService.describeFailure(error)}). Try again, or remove '
          'the photo to save the expense without it.',
          isError: true,
        );
        return;
      }
    }
    final previousReceiptId = _existingReceiptId;
    final receiptId =
        newReceiptId ?? (_photoRemoved ? null : previousReceiptId);

    try {
      final expenseId = existingExpense == null
          ? await _expenseService.createExpense(
              studentId: widget.studentId,
              category: category,
              itemName: itemName,
              price: price,
              quantity: quantity,
              note: note,
              dateTime: purchaseDate,
              hasTime: hasTime,
              receiptId: receiptId,
            )
          : existingExpense.id;
      if (existingExpense != null) {
        await _expenseService.updateExpense(
          existingExpense: existingExpense,
          category: category,
          itemName: itemName,
          price: price,
          quantity: quantity,
          note: note,
          dateTime: purchaseDate,
          hasTime: hasTime,
          receiptId: receiptId,
        );
      }

      // A replaced or removed photo is deleted once no other expense from the
      // same receipt still shows it.
      if (previousReceiptId != null && previousReceiptId != receiptId) {
        await _expenseService.deleteReceiptIfUnused(
          studentId: widget.studentId,
          receiptId: previousReceiptId,
        );
      }

      // UCD019: a new or updated expense can push the student into the
      // Warning or Exceeded level. The expense is already stored, so a failed
      // alert must never be reported as a failed save.
      try {
        await _budgetAlertService.evaluate(studentId: widget.studentId);
      } catch (_) {
        // Ignored on purpose, see above.
      }

      if (!mounted) return;

      // Return the saved expense to the dashboard.
      Navigator.pop(context, {
        'id': expenseId,
        'itemName': itemName,
        'price': price,
        'categoryNameSnapshot': category.categoryName,
        'date': purchaseDate,
      });
    } catch (error) {
      // The expense was not saved, so the photo stored for it is removed.
      if (newReceiptId != null) {
        unawaited(
          _receiptService.deleteReceipt(newReceiptId).catchError((_) {}),
        );
      }
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to save expense. Please try again.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );

      setState(() {
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existingExpense == null;

    return Scaffold(
      appBar: AppBar(
        title: AppPageTitle(
          isNew ? 'Add Expense' : 'Edit Expense',
          overline: isNew ? 'New record' : 'Update record',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isNew ? 'Record your purchase' : 'Update your purchase',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Enter your item details to track your spending.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (isNew) ...[
                  const SizedBox(height: 20),
                  _ScanReceiptBanner(
                    onTap: _isSaving ? null : _openReceiptScan,
                  ),
                ],
                const SizedBox(height: 22),
                _FormSection(
                  icon: Icons.shopping_bag_rounded,
                  colors: AppColors.iris,
                  title: 'What did you buy?',
                  children: [
                    const _FieldLabel('Item name'),
                    TextFormField(
                      controller: _itemNameController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'e.g. Lunch, Notebook, Shampoo',
                        prefixIcon: Icon(Icons.shopping_bag_outlined),
                        fillColor: AppColors.surfaceAlt,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter the item name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _FieldLabel('Price (RM)'),
                              TextFormField(
                                controller: _priceController,
                                // A stale "Please enter the price" disappears
                                // as soon as the student types a price.
                                autovalidateMode:
                                    AutovalidateMode.onUserInteraction,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  hintText: 'e.g. 12.50',
                                  prefixIcon: Icon(Icons.payments_outlined),
                                  prefixText: 'RM ',
                                  fillColor: AppColors.surfaceAlt,
                                  errorMaxLines: 2,
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Please enter the price';
                                  }

                                  final price = double.tryParse(value.trim());

                                  if (price == null ||
                                      !price.isFinite ||
                                      price <= 0) {
                                    return 'Enter a valid price greater than RM 0';
                                  }

                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _FieldLabel('Quantity'),
                              QuantityStepper(
                                controller: _quantityController,
                                enabled: !_isSaving,
                                height: 58,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const _FieldLabel('Category'),
                    DropdownButtonFormField<String>(
                      // The key rebuilds the field when a suggestion changes
                      // the selection, because initialValue is only read once.
                      key: ValueKey<String?>(
                        '${_selectedCategory ?? ''}|$_categoriesLoading',
                      ),
                      initialValue: _selectedCategory,
                      isExpanded: true,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      dropdownColor: AppColors.surface,
                      icon: const Icon(Icons.expand_more_rounded),
                      hint: Text(
                        _categoriesLoading
                            ? 'Loading categories...'
                            : 'Select a category',
                      ),
                      validator: (value) =>
                          value == null ? 'Please select a category' : null,
                      decoration: InputDecoration(
                        helperText: _categoryHelperText,
                        helperStyle: TextStyle(
                          color: _categorySuggested
                              ? AppColors.primaryDeep
                              : AppColors.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        prefixIcon: Icon(
                          _categorySuggested
                              ? Icons.auto_awesome_rounded
                              : Icons.category_outlined,
                          color: _categorySuggested ? AppColors.primary : null,
                        ),
                        fillColor: _categorySuggested
                            ? AppColors.primaryTint
                            : AppColors.surfaceAlt,
                      ),
                      items: _catalogue.categories.map((category) {
                        return DropdownMenuItem<String>(
                          value: category.categoryId,
                          child: Row(
                            children: [
                              CategoryBadge(iconName: category.icon, size: 30),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  category.categoryName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: _categoriesLoading
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() {
                                  _selectedCategory = value;
                                  _categoryChosenManually = true;
                                  _categorySuggested = false;
                                });
                              }
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _FormSection(
                  icon: Icons.event_rounded,
                  colors: AppColors.sky,
                  title: 'Purchase date and time',
                  children: [
                    PurchaseDateTimeField(
                      date: _purchaseDate,
                      time: _purchaseTime,
                      enabled: !_isSaving,
                      clock: widget.clock,
                      onDateChanged: (date) => setState(() {
                        _purchaseDate = date;
                        _dateTimeEdited = true;
                      }),
                      onTimeChanged: (time) => setState(() {
                        _purchaseTime = time;
                        _dateTimeEdited = true;
                      }),
                    ),
                    const SizedBox(height: 6),
                    const InfoBanner(
                      message:
                          'The date and time are filled in automatically. '
                          'Change them if you are recording an earlier '
                          'purchase, or turn the time off if you do not know '
                          'it.',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _FormSection(
                  icon: Icons.receipt_long_rounded,
                  colors: AppColors.cyanPair,
                  title: 'Receipt photo (optional)',
                  children: [
                    _ReceiptPhotoField(
                      newPhoto: _newPhoto,
                      storedReceiptId: _photoRemoved
                          ? null
                          : _existingReceiptId,
                      busy: _preparingPhoto,
                      enabled: !_isSaving,
                      onAttach: _attachPhoto,
                      onRemove: _removePhoto,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _FormSection(
                  icon: Icons.sticky_note_2_rounded,
                  colors: AppColors.violet,
                  title: 'Note (optional)',
                  children: [
                    TextFormField(
                      controller: _noteController,
                      maxLines: 3,
                      maxLength: 200,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'e.g. Lunch with classmates',
                        alignLabelWithHint: true,
                        fillColor: AppColors.surfaceAlt,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                GradientButton(
                  label: _isSaving
                      ? 'Saving...'
                      : isNew
                      ? 'Save Expense'
                      : 'Save Changes',
                  icon: Icons.check_circle_rounded,
                  busy: _isSaving,
                  onPressed: _saveExpense,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// White card grouping related fields under a small heading.
class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.icon,
    required this.colors,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GradientIconTile(icon: icon, colors: colors, size: 34, glow: false),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
          color: AppColors.inkSoft,
        ),
      ),
    );
  }
}

/// UCD007 entry point, styled as the highlight of the form.
class _ScanReceiptBanner extends StatelessWidget {
  const _ScanReceiptBanner({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.lg);

    return Pressable(
      scale: 0.98,
      enabled: onTap != null,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: AppShadows.glow(AppColors.night, strength: 0.25),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: const BoxDecoration(gradient: AppGradients.hero),
              child: InkWell(
                onTap: onTap,
                child: Stack(
                  children: [
                    const Positioned(
                      right: -26,
                      top: -36,
                      child: DecorRing(size: 120, opacity: 0.08, stroke: 18),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const GradientIconTile(
                            icon: Icons.document_scanner_rounded,
                            colors: [AppColors.spark, Color(0xFF6366F1)],
                            size: 50,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Scan Receipt',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.spark,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'SMART',
                                        style: TextStyle(
                                          color: AppColors.night,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Read the items from a receipt photo '
                                  'instead of typing them.',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontSize: 12.5,
                                    height: 1.35,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Attach, preview, replace or remove the receipt photo of an expense.
class _ReceiptPhotoField extends StatelessWidget {
  const _ReceiptPhotoField({
    required this.newPhoto,
    required this.storedReceiptId,
    required this.busy,
    required this.enabled,
    required this.onAttach,
    required this.onRemove,
  });

  /// A photo picked in this form and not stored yet.
  final Uint8List? newPhoto;

  /// The photo the expense already has, unless the student removed it.
  final String? storedReceiptId;
  final bool busy;
  final bool enabled;
  final VoidCallback onAttach;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    final photo = newPhoto;
    final storedId = storedReceiptId;
    if (photo == null && storedId == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: enabled ? onAttach : null,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Attach receipt photo'),
          ),
          const SizedBox(height: 8),
          Text(
            'Keep a photo of the receipt with this expense. Tap the photo '
            'later to see it full screen.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photo != null)
          ReceiptPhotoPreview(bytes: photo)
        else
          StoredReceiptPhoto(receiptId: storedId!),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: enabled ? onAttach : null,
                icon: const Icon(Icons.autorenew_rounded),
                label: const Text('Replace'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: enabled ? onRemove : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
