import 'package:flutter/material.dart';

import 'models/app_category.dart';
import 'models/expense.dart';
import 'ocr/receipt_scan_page.dart';
import 'services/budget_alert_service.dart';
import 'services/expense_service.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({
    required this.studentId,
    this.existingExpense,
    super.key,
  });

  final String studentId;
  final Expense? existingExpense;

  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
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
  final _itemNameController = TextEditingController();
  final _priceController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _noteController = TextEditingController();
  final _expenseService = ExpenseService();
  final _budgetAlertService = BudgetAlertService();

  String _selectedCategory = _categories.first.categoryId;
  bool _isSaving = false;

  @override
  void dispose() {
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
    if (expense == null) return;

    _itemNameController.text = expense.itemName;
    _priceController.text = expense.price.toStringAsFixed(2);
    _quantityController.text = expense.quantity.toString();
    _noteController.text = expense.note;
    if (_categories.any(
      (category) =>
          category.categoryId == expense.categoryId ||
          category.categoryName == expense.categoryName,
    )) {
      _selectedCategory = _categories
          .firstWhere(
            (category) =>
                category.categoryId == expense.categoryId ||
                category.categoryName == expense.categoryName,
          )
          .categoryId;
    }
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
    final now = DateTime.now();
    final existingExpense = widget.existingExpense;
    final purchaseDate = existingExpense?.dateTime ?? now;
    final category = _categories.firstWhere(
      (category) => category.categoryId == _selectedCategory,
      orElse: () => Category.unknown,
    );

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
                  initialValue: _selectedCategory,
                  isExpanded: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.category_outlined),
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
                  items: _categories.map((category) {
                    return DropdownMenuItem<String>(
                      value: category.categoryId,
                      child: Text(category.categoryName),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _selectedCategory = value;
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

                const SizedBox(height: 10),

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
                          'The purchase date and time will be recorded automatically.',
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
