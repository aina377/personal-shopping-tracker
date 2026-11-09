import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'models/category.dart';
import 'models/expense.dart';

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
  final _formKey = GlobalKey<FormState>();
  final _itemNameController = TextEditingController();
  final _priceController = TextEditingController();

  String _selectedCategory = CategoryReference.bootstrap.first.name;
  bool _isSaving = false;

  @override
  void dispose() {
    _itemNameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final expense = widget.existingExpense;
    if (expense == null) return;

    _itemNameController.text = expense.itemName;
    _priceController.text = expense.price.toStringAsFixed(2);
    if (CategoryReference.bootstrap.any(
      (category) => category.name == expense.categoryName,
    )) {
      _selectedCategory = expense.categoryName;
    }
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
    final now = DateTime.now();
    final existingExpense = widget.existingExpense;
    final purchaseDate = existingExpense?.dateTime ?? now;
    final category = CategoryReference.fromName(_selectedCategory);

    final expense = <String, dynamic>{
      // Firebase Authentication UID is the canonical ownership field.
      'studentId': widget.studentId,
      'categoryId': category.id,
      'categoryNameSnapshot': category.name,
      'itemName': itemName,
      'price': price,
      'quantity': 1,
      'dateTime': Timestamp.fromDate(purchaseDate),
      'source': existingExpense?.source ?? 'manual',
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingExpense == null) {
      expense['createdAt'] = FieldValue.serverTimestamp();
    }

    try {
      final document = existingExpense == null
          ? await FirebaseFirestore.instance.collection('expenses').add(expense)
          : await FirebaseFirestore.instance
                .collection('expenses')
                .doc(existingExpense.id)
                .update(expense)
                .then(
                  (_) => FirebaseFirestore.instance
                      .collection('expenses')
                      .doc(existingExpense.id),
                );

      if (!mounted) return;

      // Return the saved expense to the dashboard.
      Navigator.pop(context, {
        'id': document.id,
        'itemName': itemName,
        'price': price,
        'categoryNameSnapshot': category.name,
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
                  items: CategoryReference.bootstrap.map((category) {
                    return DropdownMenuItem<String>(
                      value: category.name,
                      child: Text(category.name),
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
