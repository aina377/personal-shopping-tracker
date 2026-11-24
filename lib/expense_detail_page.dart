import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'models/app_category.dart';
import 'models/expense.dart';
import 'utils/expense_format.dart';
import 'widgets/category_badge.dart';
import 'widgets/receipt_photo_card.dart';

export 'utils/expense_format.dart';

const Color _primaryGreen = Color(0xFF547A65);

/// UCD008 step 2.1: the details of one recorded expense.
///
/// Shows the quantity, the date and time, the note and whether the expense was
/// typed in or read from a receipt. The receipt image itself is not stored in
/// this build, so the screen says so instead of showing a broken image.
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense details'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: _primaryGreen,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CategoryBadge(iconName: categoryIconName, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        expense.itemName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'RM ${expense.totalAmount.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 31,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (expense.quantity > 1) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${expense.quantity} x RM ${expense.price.toStringAsFixed(2)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          _DetailRow(
            icon: CategoryIcons.resolve(categoryIconName),
            label: 'Category',
            value: expense.categoryName,
          ),
          _DetailRow(
            icon: Icons.payments_outlined,
            label: 'Price per item',
            value: 'RM ${expense.price.toStringAsFixed(2)}',
          ),
          _DetailRow(
            icon: Icons.numbers_outlined,
            label: 'Quantity',
            value: '${expense.quantity}',
          ),
          _DetailRow(
            icon: Icons.schedule_outlined,
            label: 'Date and time',
            value: formatExpenseDateTime(expense),
            muted: !expense.hasTime,
          ),
          _DetailRow(
            icon: expense.source == ExpenseSource.receipt
                ? Icons.receipt_long_outlined
                : Icons.edit_note_outlined,
            label: 'Source',
            value: expense.source.label,
          ),
          _DetailRow(
            icon: Icons.sticky_note_2_outlined,
            label: 'Note',
            value: expense.note.isEmpty ? 'No note added' : expense.note,
            muted: expense.note.isEmpty,
          ),
          if (expense.receiptId != null && expense.receiptId!.isNotEmpty)
            ReceiptPhotoCard(
              receiptId: expense.receiptId!,
              loader: receiptLoader,
            )
          else if (expense.source == ExpenseSource.receipt)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'No photo of this receipt was stored. Receipts scanned before '
                'photos were kept have none.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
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
  });

  final IconData icon;
  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: _primaryGreen),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: muted ? Colors.grey : null,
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
