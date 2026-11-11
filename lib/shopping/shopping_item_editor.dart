import 'package:flutter/material.dart';

import '../models/shopping_list.dart';
import 'shopping_messages.dart';

/// What the student typed in the add / update sheet.
///
/// The sheet only collects and validates values; writing to Firestore stays in
/// the screen so every write goes through `ShoppingListService`.
class ShoppingItemDraft {
  const ShoppingItemDraft({
    required this.itemName,
    required this.price,
    required this.quantity,
  });

  final String itemName;
  final double price;
  final int quantity;
}

/// Shows the UCD021 (add) and UCD022 (update) form.
///
/// Returns null when the student cancels, which must save nothing.
/// [existingItem] switches the sheet to update mode. [initialName] and
/// [initialPrice] pre-fill the form after an optional image scan, and
/// [scanNotice] tells the student what to check before "Add to list".
Future<ShoppingItemDraft?> showShoppingItemEditor({
  required BuildContext context,
  ShoppingListItem? existingItem,
  String? initialName,
  double? initialPrice,
  String? scanNotice,
}) {
  return showModalBottomSheet<ShoppingItemDraft>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ShoppingItemEditorSheet(
      existingItem: existingItem,
      initialName: initialName,
      initialPrice: initialPrice,
      scanNotice: scanNotice,
    ),
  );
}

/// The sheet owns its controllers so they are disposed together with the sheet,
/// after its closing animation. Disposing them in the caller, as soon as the
/// sheet returned, left the fields still mounted and crashed the screen with a
/// framework assertion.
class _ShoppingItemEditorSheet extends StatefulWidget {
  const _ShoppingItemEditorSheet({
    this.existingItem,
    this.initialName,
    this.initialPrice,
    this.scanNotice,
  });

  final ShoppingListItem? existingItem;
  final String? initialName;
  final double? initialPrice;
  final String? scanNotice;

  @override
  State<_ShoppingItemEditorSheet> createState() =>
      _ShoppingItemEditorSheetState();
}

class _ShoppingItemEditorSheetState extends State<_ShoppingItemEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingItem;
    final price = existing?.price ?? widget.initialPrice;
    _nameController = TextEditingController(
      text: existing?.itemName ?? widget.initialName ?? '',
    );
    _priceController = TextEditingController(
      text: price == null ? '' : price.toStringAsFixed(2),
    );
    _quantityController = TextEditingController(
      text: '${existing?.quantity ?? 1}',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      ShoppingItemDraft(
        itemName: _nameController.text.trim(),
        price: double.parse(_priceController.text.trim()),
        quantity: int.parse(_quantityController.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existingItem == null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isNew ? 'Add potential purchase' : 'Update item',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'This is a planned purchase only. It will not record an actual expense.',
                style: TextStyle(color: Colors.grey),
              ),
              if (widget.scanNotice != null) ...[
                const SizedBox(height: 12),
                Text(
                  widget.scanNotice!,
                  style: TextStyle(
                    color: Colors.orange.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Item name',
                  prefixIcon: Icon(Icons.shopping_bag_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? ShoppingMessages.itemNameRequired
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Price per item (RM)',
                  prefixIcon: Icon(Icons.payments_outlined),
                  prefixText: 'RM ',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final price = double.tryParse(value?.trim() ?? '');
                  return price == null || !price.isFinite || price <= 0
                      ? ShoppingMessages.priceRequired
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _quantityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quantity',
                  prefixIcon: Icon(Icons.numbers_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final quantity = int.tryParse(value?.trim() ?? '');
                  return quantity == null || quantity <= 0
                      ? ShoppingMessages.quantityRequired
                      : null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(isNew ? 'Add to list' : 'Save changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
