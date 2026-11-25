import 'package:flutter/material.dart';

import '../ocr/ocr_service.dart';
import '../widgets/ui/ui.dart';
import 'shopping_item_editor.dart';

/// Shows every item read from one or more checkout screenshots, so the
/// student can untick, correct and then add them to the shopping list in one
/// go (UCD021 optional image input).
///
/// When the screenshots also show the amount to pay, the difference between
/// it and the items (shipping, fees) is offered as one more line, so the list
/// adds up to what the checkout will charge.
///
/// Returns the lines to add, or null when the student cancels.
Future<List<ShoppingItemDraft>?> showCheckoutReviewSheet({
  required BuildContext context,
  required CheckoutScanResult result,
  required int screenshots,
}) {
  return showModalBottomSheet<List<ShoppingItemDraft>>(
    context: context,
    isScrollControlled: true,
    builder: (context) =>
        _CheckoutReviewSheet(result: result, screenshots: screenshots),
  );
}

/// The name given to the shipping and fees line.
const String kCheckoutFeesName = 'Shipping and fees';

class _Line {
  _Line({
    required this.name,
    required this.price,
    required this.quantity,
    this.isFees = false,
  });

  String name;
  double price;
  int quantity;
  bool selected = true;
  final bool isFees;

  double get total => price * quantity;
}

class _CheckoutReviewSheet extends StatefulWidget {
  const _CheckoutReviewSheet({required this.result, required this.screenshots});

  final CheckoutScanResult result;
  final int screenshots;

  @override
  State<_CheckoutReviewSheet> createState() => _CheckoutReviewSheetState();
}

class _CheckoutReviewSheetState extends State<_CheckoutReviewSheet> {
  late final List<_Line> _lines = [
    for (final item in widget.result.items)
      _Line(
        name: item.itemName,
        price: item.price ?? 0,
        quantity: item.quantity,
      ),
  ];

  /// The checkout total minus the items, when it is more: shipping and fees.
  late final _Line? _fees = _feesLine();

  _Line? _feesLine() {
    final total = widget.result.totalPayable;
    if (total == null) return null;
    final difference = total - widget.result.itemsTotal;
    if (difference < 0.01) return null;
    return _Line(
      name: kCheckoutFeesName,
      price: double.parse(difference.toStringAsFixed(2)),
      quantity: 1,
      isFees: true,
    );
  }

  List<_Line> get _all => [..._lines, ?_fees];

  List<_Line> get _chosen => _all.where((line) => line.selected).toList();

  double get _chosenTotal => _chosen.fold(0.0, (sum, line) => sum + line.total);

  Future<void> _edit(_Line line) async {
    final draft = await showShoppingItemEditor(
      context: context,
      initialName: line.name,
      initialPrice: line.price > 0 ? line.price : null,
      initialQuantity: line.quantity,
      submitLabel: 'Done',
      scanNotice: line.name.isEmpty
          ? 'The name could not be read. Please enter it.'
          : null,
    );
    if (draft == null || !mounted) return;
    setState(() {
      line
        ..name = draft.itemName
        ..price = draft.price
        ..quantity = draft.quantity
        ..selected = true;
    });
  }

  Future<void> _submit() async {
    // A ticked line still needs a name and a price; ask for them first.
    for (final line in _chosen) {
      if (line.name.trim().isEmpty || line.price <= 0) {
        await _edit(line);
        if (!mounted) return;
        if (line.name.trim().isEmpty || line.price <= 0) return;
      }
    }
    if (!mounted) return;
    Navigator.pop(context, [
      for (final line in _chosen)
        ShoppingItemDraft(
          itemName: line.name.trim(),
          price: line.price,
          quantity: line.quantity,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.result.totalPayable;
    final count = _chosen.length;
    final matches = total != null && (total - _chosenTotal).abs() < 0.01;
    final discount = total != null && total < widget.result.itemsTotal - 0.009
        ? widget.result.itemsTotal - total
        : null;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SheetHeader(
                icon: Icons.auto_awesome_rounded,
                title:
                    '${_lines.length} '
                    '${_lines.length == 1 ? 'item' : 'items'} found',
                subtitle:
                    'From ${widget.screenshots} '
                    '${widget.screenshots == 1 ? 'screenshot' : 'screenshots'}. '
                    'Untick anything you are not buying, or tap a line to '
                    'change it.',
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  for (final line in _all)
                    _LineTile(
                      line: line,
                      onToggle: (value) =>
                          setState(() => line.selected = value),
                      onTap: () => _edit(line),
                    ),
                  const SizedBox(height: 6),
                  if (total == null)
                    const InfoBanner(
                      icon: Icons.add_photo_alternate_outlined,
                      message:
                          'No amount to pay was found. Choose the screenshot '
                          'of the payment details together with the items '
                          'to include shipping and fees.',
                    )
                  else if (discount != null)
                    InfoBanner(
                      icon: Icons.local_offer_outlined,
                      message:
                          'Discounts make the checkout RM '
                          '${discount.toStringAsFixed(2)} cheaper than the '
                          'items. Tap an item to change its price if you want '
                          'the list to match.',
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SummaryRow(
                    label: 'Adding to the list',
                    value: 'RM ${_chosenTotal.toStringAsFixed(2)}',
                    strong: true,
                  ),
                  if (total != null)
                    _SummaryRow(
                      label: 'Total on the checkout',
                      value: 'RM ${total.toStringAsFixed(2)}',
                      trailing: matches
                          ? Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.safe,
                            )
                          : null,
                    ),
                  const SizedBox(height: 14),
                  GradientButton(
                    onPressed: count == 0 ? null : _submit,
                    icon: Icons.add_shopping_cart_rounded,
                    label: count == 0
                        ? 'Nothing selected'
                        : 'Add $count ${count == 1 ? 'item' : 'items'} to list',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({
    required this.line,
    required this.onToggle,
    required this.onTap,
  });

  final _Line line;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final missingName = line.name.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(4, 10, 14, 10),
        color: line.selected ? null : AppColors.surfaceAlt,
        borderColor: line.selected
            ? AppColors.primary.withValues(alpha: 0.5)
            : AppColors.border,
        child: Row(
          children: [
            Checkbox(
              value: line.selected,
              shape: const CircleBorder(),
              onChanged: (value) => onToggle(value ?? false),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (line.isFees) ...[
                        Icon(
                          Icons.local_shipping_outlined,
                          size: 16,
                          color: AppColors.primaryDeep,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          missingName ? 'Tap to enter the name' : line.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: missingName
                                ? AppColors.dangerText
                                : line.selected
                                ? AppColors.ink
                                : AppColors.muted,
                            decoration: line.selected
                                ? null
                                : TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    line.isFees
                        ? 'Checkout total minus the items'
                        : 'RM ${line.price.toStringAsFixed(2)} x ${line.quantity}',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'RM ${line.total.toStringAsFixed(2)}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
                color: line.selected ? AppColors.ink : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.strong = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool strong;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: strong ? AppColors.ink : AppColors.inkSoft,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                fontSize: strong ? 15 : 13.5,
              ),
            ),
          ),
          if (trailing != null) ...[trailing!, const SizedBox(width: 6)],
          Text(
            value,
            style: TextStyle(
              color: strong ? AppColors.ink : AppColors.inkSoft,
              fontWeight: FontWeight.w800,
              fontSize: strong ? 16 : 13.5,
            ),
          ),
        ],
      ),
    );
  }
}
