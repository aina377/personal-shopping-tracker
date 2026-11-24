import 'dart:async';

import 'package:flutter/material.dart';

import 'models/app_category.dart';
import 'models/category_catalogue.dart';
import 'models/expense.dart';
import 'ocr/receipt_scan_page.dart';
import 'services/budget_alert_service.dart';
import 'services/category_service.dart';
import 'services/expense_service.dart';
import 'widgets/category_badge.dart';
import 'widgets/purchase_date_time_field.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({
    required this.studentId,
    this.existingExpense,
    this.clock = DateTime.now,
    this.categoryLoader,
    super.key,
  });

  final String studentId;
  final Expense? existingExpense;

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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existingExpense == null ? 'Add Expense' : 'Edit Expense',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFFF7F8F5),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.existingExpense == null
                      ? 'Record your purchase'
                      : 'Update your purchase',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enter your item details to track your spending.',
                  style: TextStyle(color: Colors.grey, fontSize: 14),
                ),
                if (widget.existingExpense == null) ...[
                  const SizedBox(height: 20),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _isSaving ? null : _openReceiptScan,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE0E5DE)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                color: Color(0xFFEAF0EB),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.document_scanner_outlined,
                                color: Color(0xFF547A65),
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Scan Receipt',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Read the items from a receipt photo '
                                    'instead of typing them.',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: Colors.grey),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 28),

                const Text(
                  'Item name',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _itemNameController,
                  decoration: InputDecoration(
                    hintText: 'e.g. Lunch, Notebook, Shampoo',
                    prefixIcon: const Icon(Icons.shopping_bag_outlined),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE0E5DE)),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter the item name';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 22),

                const Text(
                  'Price (RM)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. 12.50',
                    prefixIcon: const Icon(Icons.payments_outlined),
                    prefixText: 'RM ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE0E5DE)),
                    ),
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

                const SizedBox(height: 22),

                const Text(
                  'Quantity',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _quantityController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: 'e.g. 1',
                    prefixIcon: const Icon(Icons.numbers_outlined),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE0E5DE)),
                    ),
                  ),
                  validator: (value) {
                    final quantity = int.tryParse((value ?? '').trim());

                    if (quantity == null || quantity < 1) {
                      return 'Enter a quantity of at least 1';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 22),

                const Text(
                  'Category',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  // The key rebuilds the field when a suggestion changes the
                  // selection, because initialValue is only read once.
                  key: ValueKey<String?>(
                    '${_selectedCategory ?? ''}|$_categoriesLoading',
                  ),
                  initialValue: _selectedCategory,
                  isExpanded: true,
                  hint: Text(
                    _categoriesLoading
                        ? 'Loading categories...'
                        : 'Select a category',
                  ),
                  validator: (value) =>
                      value == null ? 'Please select a category' : null,
                  decoration: InputDecoration(
                    helperText: _categoryHelperText,
                    prefixIcon: Icon(
                      _categorySuggested
                          ? Icons.auto_awesome_outlined
                          : Icons.category_outlined,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE0E5DE)),
                    ),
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

                const SizedBox(height: 22),

                const Text(
                  'Note (optional)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _noteController,
                  maxLines: 3,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'e.g. Lunch with classmates',
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE0E5DE)),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                const Text(
                  'Purchase date and time',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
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

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF0EB),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: Color(0xFF547A65)),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'The date and time are filled in automatically. '
                          'Change them if you are recording an earlier '
                          'purchase, or turn the time off if you do not know '
                          'it.',
                          style: TextStyle(
                            color: Color(0xFF365744),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveExpense,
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
                      _isSaving
                          ? 'Saving...'
                          : widget.existingExpense == null
                          ? 'Save Expense'
                          : 'Save Changes',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF547A65),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
