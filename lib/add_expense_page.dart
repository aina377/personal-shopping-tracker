import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'models/app_category.dart';
import 'models/category_catalogue.dart';
import 'fixed_expense_form.dart';
import 'models/expense.dart';
import 'models/fixed_expense.dart';
import 'ocr/document_parser.dart';
import 'ocr/ocr_service.dart';
import 'ocr/receipt_scan_page.dart';
import 'services/budget_alert_service.dart';
import 'models/category_memory.dart';
import 'services/category_memory_loader.dart';
import 'services/category_service.dart';
import 'services/duplicate_guard.dart';
import 'services/expense_service.dart';
import 'services/fixed_expense_service.dart';
import 'services/receipt_image.dart';
import 'services/receipt_service.dart';
import 'utils/expense_format.dart' show formatClock12;
import 'widgets/category_badge.dart';
import 'widgets/document_scan_ui.dart';
import 'widgets/duplicate_dialogs.dart';
import 'widgets/purchase_date_time_field.dart';
import 'widgets/quantity_stepper.dart';
import 'widgets/receipt_photo_card.dart';
import 'widgets/ui/ui.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({
    required this.studentId,
    this.existingExpense,
    this.initialKind = ExpenseKind.additional,
    this.clock = DateTime.now,
    this.categoryLoader,
    this.imagePicker,
    this.documentOcr,
    super.key,
  });

  final String studentId;
  final Expense? existingExpense;

  /// Which form a new expense opens with. Opened from the Fixed tab of the
  /// expense list, the Fixed form is shown first.
  final ExpenseKind initialKind;

  /// Injected only by tests; the app uses the device camera and gallery.
  final ImagePicker? imagePicker;

  /// Injected only by tests; the app reads documents with ML Kit.
  final OcrService? documentOcr;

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
  final _referenceController = TextEditingController();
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

  /// What was read from a scanned document, shown above the form. The numbers
  /// after the first one identify the same purchase on its other screens.
  ScannedDocument? _document;

  /// Additional is an ordinary purchase; Fixed is a commitment paid again and
  /// again. Only a new expense can choose; an existing record keeps its kind.
  late ExpenseKind _kind = widget.initialKind;

  @override
  void dispose() {
    _priceController.removeListener(_refreshPreview);
    _quantityController.removeListener(_refreshPreview);
    _itemNameController.removeListener(_suggestCategory);
    _itemNameController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _noteController.dispose();
    _referenceController.dispose();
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
    if (expense == null) unawaited(_learnFromHistory());

    // The live preview in the hero follows the price and the quantity.
    _priceController.addListener(_refreshPreview);
    _quantityController.addListener(_refreshPreview);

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
    _referenceController.text = expense.referenceNumber ?? '';
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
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

  /// What the student chose before, so a name the table does not know still
  /// gets the category it had last time.
  CategoryMemory _memory = CategoryMemory.empty;

  Future<void> _learnFromHistory() async {
    final memory = await loadCategoryMemory(widget.studentId);
    if (!mounted) return;
    _memory = memory;
    _suggestCategory();
  }

  /// Pre-selects a category from the item name, using the same keyword
  /// matching as Scan Receipt. It only fills an empty or suggested choice; a
  /// category the student picked is never overwritten.
  void _suggestCategory() {
    if (_categoryChosenManually) return;

    // Covers every category the administrator manages, not only the defaults.
    final suggestion = _catalogue.suggest(
      _itemNameController.text,
      memory: _memory,
    );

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
  /// so this form only closes itself when something was saved. A payment
  /// screenshot, bill or instalment has no items to review: the screen hands
  /// back what it read, and it fills this form or is offered to the Fixed one.
  Future<void> _openReceiptScan() async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (context) => ReceiptScanPage(
          studentId: widget.studentId,
          imagePicker: widget.imagePicker,
          ocrService: widget.documentOcr,
        ),
      ),
    );
    if (!mounted) return;

    if (result is ScannedDocument) {
      if (result.isFixed) {
        setState(() => _document = result);
      } else {
        applyDocument(result);
      }
      return;
    }
    if (result != true) return;
    Navigator.pop(context, <String, dynamic>{'source': 'receipt'});
  }

  /// Fills the fields from a scanned one-off payment. Whatever was not found
  /// stays as it was, and the card above the form says what to check.
  void applyDocument(ScannedDocument document) {
    // A transfer says who was paid, not what for: the item stays empty and the
    // payee goes in the note.
    final name = document.name;
    if (name != null && !document.nameIsPayee) _itemNameController.text = name;
    if (document.nameIsPayee && _noteController.text.trim().isEmpty) {
      _noteController.text = 'Transfer to ${document.payee}';
    }
    final amount = document.amount;
    if (amount != null) {
      _priceController.text = amount.toStringAsFixed(2);
      _quantityController.text = '1';
    }
    _keepScannedPhoto(document.imagePath);
    _referenceController.text = document.reference ?? '';

    setState(() {
      _document = document;
      final date = document.date;
      if (date != null) {
        _purchaseDate = DateTime(date.year, date.month, date.day);
        _purchaseTime = document.hasTime
            ? TimeOfDay(hour: date.hour, minute: date.minute)
            : null;
        _dateTimeEdited = true;
      }
    });
  }

  /// The picture the document was read from is kept with the expense, as if
  /// the student had attached it.
  Future<void> _keepScannedPhoto(String? path) async {
    if (path == null || _newPhoto != null) return;
    try {
      setState(() => _preparingPhoto = true);
      final original = await XFile(path).readAsBytes();
      final jpeg = await compute(ReceiptImage.compress, original);
      if (!mounted) return;
      setState(() {
        _newPhoto = jpeg;
        _preparingPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _preparingPhoto = false);
    }
  }

  Future<void> _attachPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SheetBody(
        children: [
          const SheetHeader(
            icon: Icons.add_a_photo_rounded,
            title: 'Receipt photo',
            subtitle: 'It is stored with this expense when you save.',
          ),
          const SizedBox(height: 16),
          SheetOption(
            icon: Icons.photo_camera_rounded,
            colors: AppColors.sky,
            title: 'Take a photo',
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          SheetOption(
            icon: Icons.photo_library_rounded,
            colors: AppColors.violet,
            title: 'Choose from gallery',
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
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

  /// Asks the student about anything the new expense seems to repeat, in this
  /// order: the same document, a bill the app already records for a fixed
  /// expense, then the same purchase typed twice. Returns true when saving
  /// should go on. When a check ends the whole attempt (nothing to add), the
  /// form closes itself after saying so.
  Future<bool> _passesDuplicateChecks({
    required String name,
    required Category category,
    required double total,
    required DateTime day,
    required String reference,
    required Expense? existing,
  }) async {
    final List<Expense> expenses;
    final List<FixedExpense> fixedExpenses;
    try {
      expenses = await _expenseService.fetchStudentExpenses(widget.studentId);
      fixedExpenses = existing == null
          ? await FixedExpenseService().fetchStudentFixedExpenses(
              widget.studentId,
            )
          : const <FixedExpense>[];
    } catch (_) {
      // Without the lists nothing can be compared. The expense is saved: a
      // possible duplicate is better than a student who cannot save.
      return true;
    }
    if (!mounted) return false;

    // A scanned document is one expense, so any of its numbers seen before
    // means the same purchase, even when the earlier one came from another
    // screen of it.
    var askedAboutNumber = false;
    final scanned = _document;
    if (existing == null && scanned != null && !scanned.isFixed) {
      final extra = reference == scanned.reference
          ? scanned.references.skip(1)
          : const <String>[];
      final sameDocument = DuplicateGuard.sameScannedDocument(
        references: [reference, ...extra],
        expenses: expenses,
      );
      if (sameDocument.isNotEmpty) {
        askedAboutNumber = true;
        final sameTotal = (Expense.totalOf(sameDocument) - total).abs() < 0.005;
        final skip = await showSameReceiptDialog(
          context,
          sameDocument,
          reference: reference,
          sameTotal: sameTotal,
        );
        if (!mounted || skip == null) return false;
        if (skip) {
          showAppMessage(context, 'Not added.');
          Navigator.pop(context);
          return false;
        }
      }
    }

    // The number on the document comes first: it says more than a name does.
    final sameNumber = askedAboutNumber
        ? const <Expense>[]
        : DuplicateGuard.sameNumberByHand(
            reference: reference,
            name: name,
            expenses: expenses,
            ignoreId: existing?.id,
          );
    if (sameNumber.isNotEmpty) {
      final sameTotal = (Expense.totalOf(sameNumber) - total).abs() < 0.005;
      final skip = await showSameReceiptDialog(
        context,
        sameNumber,
        reference: reference,
        sameTotal: sameTotal,
        editing: existing != null,
      );
      if (!mounted || skip == null) return false;
      if (skip) {
        if (existing != null) {
          showAppMessage(context, 'Change not saved.');
          return false;
        }
        showAppMessage(context, 'Not added.');
        Navigator.pop(context);
        return false;
      }
    }
    if (existing != null) {
      // An edit can turn this expense into a copy of another one. A payment
      // the app records for a fixed expense is not compared.
      if (existing.source == ExpenseSource.fixed) return true;
      final same = DuplicateGuard.lookalike(
        name: name,
        total: total,
        day: day,
        expenses: expenses,
        ignoreId: existing.id,
        reference: reference,
      );
      if (same == null) return true;
      final skip = await showPossibleDuplicateDialog(
        context,
        same,
        editing: true,
      );
      if (!mounted || skip == null) return false;
      if (skip) {
        showAppMessage(context, 'Change not saved.');
        return false;
      }
      return true;
    }

    final fixedMatch = DuplicateGuard.fixedMatchForExpense(
      name: name,
      categoryId: category.categoryId,
      categoryName: category.categoryName,
      total: total,
      day: day,
      fixedExpenses: fixedExpenses,
      expenses: expenses,
    );
    if (fixedMatch != null) {
      final outcome = await resolveFixedMatch(
        context,
        match: fixedMatch,
        amount: total,
        expenseService: _expenseService,
        day: day,
        referenceNumber: reference,
      );
      if (!mounted) return false;
      switch (outcome) {
        case FixedMatchOutcome.back:
          return false;
        case FixedMatchOutcome.handled:
          showAppMessage(
            context,
            'Not added again. It is recorded as a fixed payment.',
          );
          Navigator.pop(context);
          return false;
        case FixedMatchOutcome.addAnyway:
          break;
      }
    }

    final lookalike = DuplicateGuard.lookalike(
      name: name,
      total: total,
      day: day,
      expenses: expenses,
      reference: reference,
    );
    if (lookalike != null) {
      final skip = await showPossibleDuplicateDialog(context, lookalike);
      if (!mounted || skip == null) return false;
      if (skip) {
        showAppMessage(context, 'Not added.');
        Navigator.pop(context);
        return false;
      }
    }

    return true;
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
    final reference = _referenceController.text.trim();

    // Nothing is saved before the student has been asked about anything that
    // looks like a duplicate. An edit is only checked when something that
    // makes a duplicate changed, so an old copy never blocks a new note.
    final changed =
        existingExpense != null &&
        (reference != (existingExpense.referenceNumber ?? '') ||
            itemName != existingExpense.itemName ||
            (price * quantity - existingExpense.totalAmount).abs() >= 0.005 ||
            DateTime(purchaseDate.year, purchaseDate.month, purchaseDate.day) !=
                existingExpense.purchaseDay);
    if (existingExpense == null || changed) {
      final proceed = await _passesDuplicateChecks(
        name: itemName,
        category: category,
        total: price * quantity,
        day: purchaseDate,
        reference: reference,
        existing: existingExpense,
      );
      if (!proceed) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }
    }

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
              referenceNumber: reference,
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
          referenceNumber: reference,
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
    final category = _catalogue.find(categoryId: _selectedCategory);

    if (isNew && _kind == ExpenseKind.fixed) {
      return FixedExpenseForm(
        studentId: widget.studentId,
        clock: widget.clock,
        categoryLoader: widget.categoryLoader,
        imagePicker: widget.imagePicker,
        documentOcr: widget.documentOcr,
        initialDocument: _document,
        onKindChanged: (kind) => setState(() => _kind = kind),
        onDocumentSwitch: (document) {
          // A one-off payment scanned on the Fixed form moves here.
          setState(() => _kind = ExpenseKind.additional);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) applyDocument(document);
          });
        },
      );
    }

    return AuroraScrollPage(
      title: isNew ? 'Add Expense' : 'Edit Expense',
      overline: isNew ? 'New record' : 'Update record',
      // A still aurora: the form is covered by tests that wait for every
      // animation to finish.
      animate: false,
      bodyPadding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isNew) ...[
            SlidingSegmented<ExpenseKind>(
              values: ExpenseKind.values,
              selected: ExpenseKind.additional,
              onDark: true,
              enabled: !_isSaving,
              labelOf: (kind) => kind.label,
              onChanged: (kind) => setState(() => _kind = kind),
            ),
            const SizedBox(height: 14),
          ],
          FadeSlideIn(
            delay: const Duration(milliseconds: 40),
            child: _LivePreview(
              itemName: _itemNameController.text.trim(),
              categoryName: category?.categoryName,
              categoryIcon: category?.iconData,
              price: double.tryParse(_priceController.text.trim()),
              quantity: int.tryParse(_quantityController.text.trim()) ?? 1,
              adjustment:
                  widget.existingExpense?.adjustmentFor(
                    double.tryParse(_priceController.text.trim()) ?? 0,
                    int.tryParse(_quantityController.text.trim()) ?? 1,
                  ) ??
                  0,
              date: _purchaseDate,
              time: _purchaseTime,
              today: widget.clock(),
            ),
          ),
          if (isNew) ...[
            const SizedBox(height: 14),
            FadeSlideIn(
              delay: const Duration(milliseconds: 100),
              child: ScanReceiptCard(
                onTap: _isSaving ? null : _openReceiptScan,
              ),
            ),
          ],
        ],
      ),
      bottomBar: FrostedActionBar(
        child: GradientButton(
          label: _isSaving
              ? 'Saving...'
              : isNew
              ? 'Save Expense'
              : 'Save Changes',
          icon: Icons.check_circle_rounded,
          busy: _isSaving,
          onPressed: _saveExpense,
        ),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isNew && _document != null) ...[
                  DocumentResultCard(
                    document: _document!,
                    formIsFixed: false,
                    onSwitch: () => setState(() => _kind = ExpenseKind.fixed),
                  ),
                  const SizedBox(height: 24),
                ],
                const GroupLabel('Item details'),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _FieldLabel('Item name'),
                      TextFormField(
                        controller: _itemNameController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'e.g. Lunch, Notebook, Shampoo',
                          prefixIcon: const Icon(Icons.shopping_bag_outlined),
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
                                  // A stale "Please enter the price"
                                  // disappears as soon as the student types a
                                  // price.
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 12.50',
                                    prefixIcon: const Icon(
                                      Icons.payments_outlined,
                                    ),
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
                      _categoryField(),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const GroupLabel('Date and time'),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 15,
                              color: AppColors.primaryDeep,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Filled in automatically. Change them for an '
                              'earlier purchase, or turn the time off if you '
                              'do not know it.',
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
                const GroupLabel('Receipt photo', trailing: _OptionalTag()),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.all(14),
                  child: _ReceiptPhotoField(
                    newPhoto: _newPhoto,
                    storedReceiptId: _photoRemoved ? null : _existingReceiptId,
                    busy: _preparingPhoto,
                    enabled: !_isSaving,
                    onAttach: _attachPhoto,
                    onRemove: _removePhoto,
                  ),
                ),
                const SizedBox(height: 24),
                const GroupLabel(
                  'Receipt or reference number',
                  trailing: _OptionalTag(),
                ),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: TextFormField(
                    controller: _referenceController,
                    enabled: !_isSaving,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: 'e.g. invoice or order number',
                      helperText: 'Stops the same document being saved twice.',
                      prefixIcon: const Icon(Icons.tag_rounded),
                      fillColor: AppColors.surfaceAlt,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const GroupLabel('Note', trailing: _OptionalTag()),
                const SizedBox(height: 10),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                  child: TextFormField(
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
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _categoryField() {
    return DropdownButtonFormField<String>(
      // The key rebuilds the field when a suggestion changes the selection,
      // because initialValue is only read once.
      key: ValueKey<String?>('${_selectedCategory ?? ''}|$_categoriesLoading'),
      initialValue: _selectedCategory,
      isExpanded: true,
      borderRadius: BorderRadius.circular(AppRadii.md),
      dropdownColor: AppColors.surface,
      icon: const Icon(Icons.expand_more_rounded),
      hint: Text(
        _categoriesLoading ? 'Loading categories...' : 'Select a category',
      ),
      validator: (value) => value == null ? 'Please select a category' : null,
      decoration: InputDecoration(
        helperText: _categoryHelperText,
        helperStyle: TextStyle(
          color: _categorySuggested ? AppColors.primaryDeep : AppColors.muted,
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

class _OptionalTag extends StatelessWidget {
  const _OptionalTag();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Optional',
      style: TextStyle(
        color: AppColors.muted,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// A glass receipt that fills in as the student types: the item, its
/// category, when it was bought and the total (price times quantity).
class _LivePreview extends StatelessWidget {
  const _LivePreview({
    required this.itemName,
    required this.categoryName,
    required this.categoryIcon,
    required this.price,
    required this.quantity,
    required this.adjustment,
    required this.date,
    required this.time,
    required this.today,
  });

  final String itemName;
  final String? categoryName;
  final IconData? categoryIcon;

  /// Null until a valid price is typed.
  final double? price;
  final int quantity;
  final double adjustment;
  final DateTime date;
  final TimeOfDay? time;
  final DateTime today;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Today · 3:54 AM" or "Mon, 17 Nov · no time".
  String get _when {
    final sameDay =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;
    final day = sameDay
        ? 'Today'
        : '${_weekdays[date.weekday - 1]}, ${date.day} '
              '${_months[date.month - 1]}';
    final time = this.time;
    return time == null
        ? '$day  ·  no time'
        : '$day  ·  ${formatClock12(time.hour, time.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final price = this.price;
    final validPrice = price != null && price.isFinite && price > 0;
    final total = validPrice ? price * quantity + adjustment : 0.0;

    return TiltOnTouch(
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Container(
                    key: ValueKey(categoryIcon),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.spark, Color(0xFF6366F1)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: AppShadows.glow(
                        AppColors.spark,
                        strength: 0.3,
                      ),
                    ),
                    child: Icon(
                      categoryIcon ?? Icons.shopping_bag_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (categoryName ?? 'No category yet').toUpperCase(),
                        style: TextStyle(
                          color: categoryName == null
                              ? Colors.white.withValues(alpha: 0.5)
                              : AppColors.spark,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        itemName.isEmpty ? 'Your item' : itemName,
                        style: TextStyle(
                          color: Colors.white.withValues(
                            alpha: itemName.isEmpty ? 0.45 : 1,
                          ),
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PulseDot(),
                      SizedBox(width: 5),
                      Text(
                        'LIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const _TearLine(),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        validPrice && quantity > 1
                            ? 'RM ${price.toStringAsFixed(2)} × $quantity'
                            : _when,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedAmount(
                  value: total,
                  duration: const Duration(milliseconds: 500),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (validPrice && quantity > 1) ...[
              const SizedBox(height: 6),
              Text(
                _when,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.62),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The dashed tear line of a paper receipt.
class _TearLine extends StatelessWidget {
  const _TearLine();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 9).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var index = 0; index < count; index++)
              Container(
                width: 5,
                height: 1.4,
                color: Colors.white.withValues(alpha: 0.22),
              ),
          ],
        );
      },
    );
  }
}

/// A small glowing cyan dot marking the preview as live.
class _PulseDot extends StatelessWidget {
  const _PulseDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: AppColors.spark,
        shape: BoxShape.circle,
        boxShadow: AppShadows.glow(AppColors.spark, strength: 0.6),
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
      final radius = BorderRadius.circular(AppRadii.md);
      // A dashed drop zone: the whole area attaches a photo.
      return Semantics(
        button: true,
        enabled: enabled,
        label: 'Attach receipt photo',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.98,
          enabled: enabled,
          child: DashedOutline(
            radius: AppRadii.md,
            child: Material(
              color: AppColors.primaryTint.withValues(
                alpha: AppColors.isDark ? 0.6 : 1,
              ),
              borderRadius: radius,
              child: InkWell(
                onTap: enabled ? onAttach : null,
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
                  child: Column(
                    children: [
                      const GradientIconTile(
                        icon: Icons.add_a_photo_rounded,
                        colors: AppColors.cyanPair,
                        size: 50,
                        circle: true,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Attach receipt photo',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Take a photo or choose one. Tap it later to see it '
                        'full screen.',
                        textAlign: TextAlign.center,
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
            ),
          ),
        ),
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
