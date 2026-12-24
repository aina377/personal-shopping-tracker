import 'package:flutter/material.dart';

import '../models/shopping_list.dart';
import '../widgets/quantity_stepper.dart';
import '../widgets/ui/ui.dart';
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
    this.referenceNumber,
    this.isAdjustment = false,
  });

  final String itemName;
  final double price;
  final int quantity;

  /// The item code, barcode or reference number, when there is one.
  final String? referenceNumber;

  /// A shipping fee, voucher or discount from a checkout: it goes into the
  /// calculation, not into the list of items. Its price is negative for a
  /// discount.
  final bool isAdjustment;
}

/// Shows the UCD021 (add) and UCD022 (update) form.
///
/// Returns null when the student cancels, which must save nothing.
/// [existingItem] switches the sheet to update mode. [initialName] and
/// [initialPrice] (and [initialQuantity]) pre-fill the form after an
/// optional image scan, and [scanNotice] tells the student what to check
/// before "Add to list". [submitLabel] replaces "Add to list" when the sheet
/// only edits a scanned line that is not saved yet.
Future<ShoppingItemDraft?> showShoppingItemEditor({
  required BuildContext context,
  ShoppingListItem? existingItem,
  String? initialName,
  double? initialPrice,
  int? initialQuantity,
  String? initialReference,
  String? scanNotice,
  String? submitLabel,
}) {
  return showModalBottomSheet<ShoppingItemDraft>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ShoppingItemEditorSheet(
      existingItem: existingItem,
      initialName: initialName,
      initialPrice: initialPrice,
      initialQuantity: initialQuantity,
      initialReference: initialReference,
      scanNotice: scanNotice,
      submitLabel: submitLabel,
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
    this.initialQuantity,
    this.initialReference,
    this.scanNotice,
    this.submitLabel,
  });

  final ShoppingListItem? existingItem;
  final String? initialName;
  final double? initialPrice;
  final int? initialQuantity;
  final String? initialReference;
  final String? scanNotice;
  final String? submitLabel;

  @override
  State<_ShoppingItemEditorSheet> createState() =>
      _ShoppingItemEditorSheetState();
}

class _ShoppingItemEditorSheetState extends State<_ShoppingItemEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _quantityController;
  late final TextEditingController _referenceController;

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
      text: '${existing?.quantity ?? widget.initialQuantity ?? 1}',
    );
    _referenceController = TextEditingController(
      text: existing?.referenceNumber ?? widget.initialReference ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _referenceController.dispose();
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
        referenceNumber: _referenceController.text.trim().isEmpty
            ? null
            : _referenceController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existingItem == null;

    return SheetBody(
      children: [
        Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(
                icon: isNew
                    ? Icons.add_shopping_cart_rounded
                    : Icons.edit_note_rounded,
                title: isNew ? 'Add potential purchase' : 'Update item',
                subtitle:
                    'This is a planned purchase only. It will not record an '
                    'actual expense.',
                // Follows the price and the quantity as they are typed.
                child: ListenableBuilder(
                  listenable: Listenable.merge([
                    _priceController,
                    _quantityController,
                  ]),
                  builder: (context, _) => _LineTotal(
                    price: double.tryParse(_priceController.text.trim()),
                    quantity: int.tryParse(_quantityController.text.trim()),
                  ),
                ),
              ),
              if (widget.scanNotice != null) ...[
                const SizedBox(height: 14),
                InfoBanner(
                  icon: Icons.document_scanner_rounded,
                  color: AppColors.warning,
                  message: widget.scanNotice!,
                ),
              ],
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Item name',
                  prefixIcon: Icon(Icons.shopping_bag_outlined),
                  fillColor: AppColors.surfaceAlt,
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
                decoration: InputDecoration(
                  labelText: 'Price per item (RM)',
                  prefixIcon: Icon(Icons.payments_outlined),
                  prefixText: 'RM ',
                  fillColor: AppColors.surfaceAlt,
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
                controller: _referenceController,
                decoration: InputDecoration(
                  labelText: 'Item code (optional)',
                  helperText: 'Barcode, SKU or reference number',
                  prefixIcon: Icon(Icons.qr_code_2_rounded),
                  fillColor: AppColors.surfaceAlt,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Quantity',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 8),
              QuantityStepper(
                controller: _quantityController,
                validator: (value) {
                  final quantity = int.tryParse(value?.trim() ?? '');
                  return quantity == null || quantity <= 0
                      ? ShoppingMessages.quantityRequired
                      : null;
                },
              ),
              const SizedBox(height: 24),
              GradientButton(
                onPressed: _submit,
                icon: isNew
                    ? Icons.add_shopping_cart_rounded
                    : Icons.check_circle_rounded,
                label:
                    widget.submitLabel ??
                    (isNew ? 'Add to list' : 'Save changes'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The price times the quantity, on the sheet's header.
class _LineTotal extends StatelessWidget {
  const _LineTotal({required this.price, required this.quantity});

  final double? price;
  final int? quantity;

  @override
  Widget build(BuildContext context) {
    final price = this.price;
    final quantity = this.quantity;
    final total = price != null && price.isFinite && price > 0
        ? price * (quantity ?? 0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadii.sm + 2),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Text(
            'Line total',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          AnimatedAmount(
            value: total,
            duration: const Duration(milliseconds: 400),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
