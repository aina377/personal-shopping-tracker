import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'models/app_category.dart';
import 'models/expense.dart';
import 'utils/expense_format.dart';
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

  @override
  Widget build(BuildContext context) {
    final fromReceipt = expense.source == ExpenseSource.receipt;
    final date = expense.dateTime;
    final hasPhoto = expense.receiptId != null && expense.receiptId!.isNotEmpty;

    return AuroraScrollPage(
      title: 'Expense details',
      overline: 'Expense',
      bodyPadding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            delay: const Duration(milliseconds: 40),
            child: _ReceiptHero(
              expense: expense,
              categoryIconName: categoryIconName,
            ),
          ),
          const SizedBox(height: 14),
          FadeSlideIn(
            delay: const Duration(milliseconds: 100),
            child: GlassFactStrip(
              facts: [
                GlassFact(
                  icon: Icons.event_rounded,
                  label: _weekdays[date.weekday - 1],
                  value: '${date.day} ${_months[date.month - 1]} ${date.year}',
                ),
                GlassFact(
                  icon: Icons.schedule_rounded,
                  label: 'Time',
                  value: expense.hasTime ? formatClockTime(date) : 'Not set',
                ),
                GlassFact(
                  icon: fromReceipt
                      ? Icons.document_scanner_rounded
                      : Icons.edit_note_rounded,
                  label: 'Source',
                  value: expense.source.label,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomBar: FrostedActionBar(
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: onDelete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  minimumSize: const Size.fromHeight(56),
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.35),
                    width: 1.3,
                  ),
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: GradientButton(
                label: 'Edit expense',
                icon: Icons.edit_rounded,
                onPressed: onEdit,
              ),
            ),
          ],
        ),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FadeSlideIn(
                delay: Duration(milliseconds: 140),
                child: GroupLabel('Details'),
              ),
              const SizedBox(height: 10),
              FadeSlideIn(
                delay: const Duration(milliseconds: 160),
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
                        icon: Icons.sticky_note_2_rounded,
                        label: 'Note',
                        value: expense.note.isEmpty
                            ? 'No note added'
                            : expense.note,
                        muted: expense.note.isEmpty,
                        last: true,
                      ),
                    ],
                  ),
                ),
              ),
              if (hasPhoto || fromReceipt) ...[
                const SizedBox(height: 24),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 200),
                  child: GroupLabel(
                    fromReceipt ? 'Scanned receipt' : 'Receipt photo',
                  ),
                ),
                const SizedBox(height: 10),
                if (hasPhoto)
                  FadeSlideIn(
                    delay: const Duration(milliseconds: 220),
                    child: ReceiptPhotoCard(
                      receiptId: expense.receiptId!,
                      loader: receiptLoader,
                      title: fromReceipt ? 'Scanned receipt' : 'Receipt photo',
                    ),
                  )
                else
                  const InfoBanner(
                    icon: Icons.image_not_supported_outlined,
                    message:
                        'No photo of this receipt was stored. Receipts scanned '
                        'before photos were kept have none.',
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The expense as a glass receipt on the aurora: category, item, the total
/// and how it was recorded. Tilts towards the finger while touched.
class _ReceiptHero extends StatelessWidget {
  const _ReceiptHero({required this.expense, required this.categoryIconName});

  final Expense expense;
  final String categoryIconName;

  @override
  Widget build(BuildContext context) {
    final fromReceipt = expense.source == ExpenseSource.receipt;

    return TiltOnTouch(
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.spark, Color(0xFF6366F1)],
                    ),
                    borderRadius: BorderRadius.circular(17),
                    boxShadow: AppShadows.glow(AppColors.spark, strength: 0.3),
                  ),
                  child: Icon(
                    CategoryIcons.resolve(categoryIconName),
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        expense.categoryName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.spark,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        expense.itemName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const _TearLine(),
            const SizedBox(height: 14),
            Text(
              'Total spent',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: AnimatedAmount(
                      value: expense.totalAmount,
                      duration: const Duration(milliseconds: 900),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.4,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                if (expense.quantity > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, left: 8),
                    child: Text(
                      '${expense.quantity} × RM '
                      '${expense.price.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            if (expense.adjustment != 0) ...[
              const SizedBox(height: 4),
              Text(
                'Includes ${expense.adjustment < 0 ? 'a discount of' : 'a fee of'} '
                'RM ${expense.adjustment.abs().toStringAsFixed(2)} from the '
                'receipt',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusPill(
                label: fromReceipt ? 'Read from a receipt' : 'Entered manually',
                color: AppColors.primaryDeep,
                icon: fromReceipt
                    ? Icons.document_scanner_rounded
                    : Icons.edit_note_rounded,
                solid: true,
                dense: true,
              ),
            ),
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
