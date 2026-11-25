import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'models/app_category.dart';
import 'models/expense.dart';
import 'utils/expense_format.dart';
import 'widgets/category_badge.dart';
import 'widgets/receipt_photo_card.dart';
import 'widgets/ui/ui.dart';

export 'utils/expense_format.dart';

/// UCD008 step 2.1: the details of one recorded expense.
///
/// Shows the quantity, the date and time, the note and whether the expense was
/// typed in or read from a receipt. Receipt-scanned expenses also show the
/// stored receipt photo when one is available.
class ExpenseDetailPage extends StatelessWidget {
  const ExpenseDetailPage({
    required this.expense,
    required this.onEdit,
    required this.onDelete,
    this.categoryIconName = CategoryIcons.fallbackName,
    this.receiptLoader,
    super.key,
  });

  final Expense expense;

  /// Icon name of the expense's category, looked up by the caller in the
  /// catalogue the administrator maintains.
  final String categoryIconName;

  /// Loads a receipt photo. Injected only by tests; the app reads it from
  /// Firestore.
  final Future<Uint8List?> Function(String receiptId)? receiptLoader;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final fromReceipt = expense.source == ExpenseSource.receipt;

    return Scaffold(
      appBar: AppBar(
        title: const AppPageTitle('Expense details', overline: 'Expense'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_rounded),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: onDelete,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          FadeSlideIn(
            child: GradientHeroCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: CategoryBadge(
                          iconName: categoryIconName,
                          size: 46,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              expense.itemName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              expense.categoryName,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Total spent',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'RM ${expense.totalAmount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.2,
                    ),
                  ),
                  if (expense.quantity > 1) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${expense.quantity} x RM ${expense.price.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  StatusPill(
                    label: fromReceipt ? 'Read from a receipt' : 'Entered manually',
                    color: AppColors.primaryDeep,
                    icon: fromReceipt
                        ? Icons.document_scanner_rounded
                        : Icons.edit_note_rounded,
                    solid: true,
                    dense: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          FadeSlideIn(
            delay: const Duration(milliseconds: 100),
            child: SoftCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(
                children: [
                  _DetailRow(
                    icon: CategoryIcons.resolve(categoryIconName),
                    label: 'Category',
                    value: expense.categoryName,
                  ),
                  _DetailRow(
                    icon: Icons.payments_rounded,
                    label: 'Price per item',
                    value: 'RM ${expense.price.toStringAsFixed(2)}',
                  ),
                  _DetailRow(
                    icon: Icons.numbers_rounded,
                    label: 'Quantity',
                    value: '${expense.quantity}',
                  ),
                  _DetailRow(
                    icon: Icons.schedule_rounded,
                    label: 'Date and time',
                    value: formatExpenseDateTime(expense),
                    muted: !expense.hasTime,
                  ),
                  _DetailRow(
                    icon: fromReceipt
                        ? Icons.receipt_long_rounded
                        : Icons.edit_note_rounded,
                    label: 'Source',
                    value: expense.source.label,
                  ),
                  _DetailRow(
                    icon: Icons.sticky_note_2_rounded,
                    label: 'Note',
                    value: expense.note.isEmpty ? 'No note added' : expense.note,
                    muted: expense.note.isEmpty,
                    last: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (expense.receiptId != null && expense.receiptId!.isNotEmpty)
            FadeSlideIn(
              delay: const Duration(milliseconds: 180),
              child: ReceiptPhotoCard(
                receiptId: expense.receiptId!,
                loader: receiptLoader,
                title: fromReceipt ? 'Scanned receipt' : 'Receipt photo',
              ),
            )
          else if (fromReceipt)
            const InfoBanner(
              icon: Icons.image_not_supported_outlined,
              message:
                  'No photo of this receipt was stored. Receipts scanned before '
                  'photos were kept have none.',
            ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool muted;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: AppColors.primaryDeep),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: muted ? AppColors.muted : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
