import 'package:flutter/material.dart';

import '../models/fixed_expense.dart';
import '../services/budget_summary.dart' show formatRinggit;
import '../utils/expense_format.dart' show formatExpenseDate;
import 'ui/ui.dart';

/// The most payments one "I already paid" can cover.
const int maxPayAheadCount = 24;

/// The due dates of [fixed] that a payment made now could cover: the ones not
/// recorded yet that are still ahead of [today].
List<DateTime> payAheadDues(FixedExpense fixed, DateTime today) {
  final day = DateTime(today.year, today.month, today.day);
  return fixed
      .openDues(maxPayAheadCount * 3)
      .where((due) => due.isAfter(day))
      .take(maxPayAheadCount)
      .toList();
}

/// Asks which day the student paid, how many payments and how much, then calls
/// [onPay]. Returns true when it recorded the payment.
Future<bool?> showPayAheadSheet(
  BuildContext context, {
  required FixedExpense fixed,
  required DateTime today,
  required Future<void> Function(int count, DateTime paidOn, double amount)
  onPay,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) =>
        PayAheadSheet(fixed: fixed, today: today, onPay: onPay),
  );
}

class PayAheadSheet extends StatefulWidget {
  const PayAheadSheet({
    required this.fixed,
    required this.today,
    required this.onPay,
    super.key,
  });

  final FixedExpense fixed;
  final DateTime today;
  final Future<void> Function(int count, DateTime paidOn, double amount) onPay;

  @override
  State<PayAheadSheet> createState() => _PayAheadSheetState();
}

class _PayAheadSheetState extends State<PayAheadSheet> {
  late final List<DateTime> _dues = payAheadDues(widget.fixed, widget.today);
  late DateTime _paidOn = DateTime(
    widget.today.year,
    widget.today.month,
    widget.today.day,
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.fixed.amount.toStringAsFixed(2),
  );
  int _count = 1;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _each {
    final value = double.tryParse(_amount.text.trim());
    return value == null || value <= 0 ? null : value;
  }

  Future<void> _pickDay() async {
    final today = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidOn,
      firstDate: today.subtract(const Duration(days: 120)),
      lastDate: today,
    );
    if (picked != null) setState(() => _paidOn = picked);
  }

  Future<void> _confirm() async {
    final each = _each;
    if (each == null) {
      setState(() => _error = 'Enter the amount of one payment.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onPay(_count, _paidOn, each);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Unable to record the payment. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fixed = widget.fixed;
    if (_dues.isEmpty) {
      return SheetBody(
        children: [
          const SheetHeader(
            icon: Icons.event_busy_rounded,
            title: 'Nothing left to pay ahead',
            subtitle: 'Every payment of this fixed expense has been recorded.',
          ),
          const SizedBox(height: 14),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      );
    }

    final count = _count.clamp(1, _dues.length);
    final each = _each ?? fixed.amount;
    final covered = _dues.take(count).toList();
    final coveredText = count == 1
        ? formatExpenseDate(covered.first)
        : '${formatExpenseDate(covered.first)} to '
              '${formatExpenseDate(covered.last)}';

    return SheetBody(
      children: [
        SheetHeader(
          icon: Icons.event_available_rounded,
          title: 'I already paid',
          subtitle:
              '"${fixed.name}" is recorded on the day you really paid, so '
              'your weekly and monthly spending is right. The due dates it '
              'covers are not recorded again.',
        ),
        const SizedBox(height: 16),
        const GroupLabel('Paid on'),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : _pickDay,
          icon: const Icon(Icons.calendar_month_rounded),
          label: Text(formatExpenseDate(_paidOn)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            alignment: Alignment.centerLeft,
          ),
        ),
        const SizedBox(height: 16),
        const GroupLabel('How many payments'),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Fewer payments',
              onPressed: _busy || count <= 1
                  ? null
                  : () => setState(() => _count = count - 1),
              icon: const Icon(Icons.remove_rounded),
            ),
            Expanded(
              child: Text(
                '$count',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'More payments',
              onPressed: _busy || count >= _dues.length
                  ? null
                  : () => setState(() => _count = count + 1),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const GroupLabel('Amount of one payment (RM)'),
        const SizedBox(height: 8),
        TextField(
          controller: _amount,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() => _error = null),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.payments_outlined),
            prefixText: 'RM ',
            fillColor: AppColors.surfaceAlt,
            errorText: _error,
          ),
        ),
        const SizedBox(height: 14),
        InfoBanner(
          icon: Icons.auto_awesome_rounded,
          message: count == 1
              ? 'Recorded as ${formatRinggit(each)} on '
                    '${formatExpenseDate(_paidOn)}. It covers the payment due '
                    'on $coveredText.'
              : 'Recorded as one expense of ${formatRinggit(each * count)} '
                    'on ${formatExpenseDate(_paidOn)}. It covers $count '
                    'payments: $coveredText.',
        ),
        const SizedBox(height: 16),
        GradientButton(
          label: _busy ? 'Saving...' : 'Record payment',
          icon: Icons.check_circle_rounded,
          busy: _busy,
          onPressed: _confirm,
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
