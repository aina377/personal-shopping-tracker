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
}) async {
  final nameController = TextEditingController(
    text: existingItem?.itemName ?? initialName ?? '',
  );
  final price = existingItem?.price ?? initialPrice;
  final priceController = TextEditingController(
    text: price == null ? '' : price.toStringAsFixed(2),
  );
  final quantityController = TextEditingController(
    text: '${existingItem?.quantity ?? 1}',
  );
  final formKey = GlobalKey<FormState>();

  final draft = await showModalBottomSheet<ShoppingItemDraft>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              existingItem == null ? 'Add potential purchase' : 'Update item',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'This is a planned purchase only. It will not record an actual expense.',
              style: TextStyle(color: Colors.grey),
            ),
            if (scanNotice != null) ...[
              const SizedBox(height: 12),
              Text(
                scanNotice,
                style: TextStyle(
                  color: Colors.orange.shade800,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 20),
            TextFormField(
              controller: nameController,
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
              controller: priceController,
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
              controller: quantityController,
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
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(
                  context,
                  ShoppingItemDraft(
                    itemName: nameController.text.trim(),
                    price: double.parse(priceController.text.trim()),
                    quantity: int.parse(quantityController.text.trim()),
                  ),
                );
              },
              icon: const Icon(Icons.save_outlined),
              label: Text(existingItem == null ? 'Add to list' : 'Save changes'),
            ),
          ],
        ),
      ),
    ),
  );

  nameController.dispose();
  priceController.dispose();
  quantityController.dispose();

  return draft;
}
