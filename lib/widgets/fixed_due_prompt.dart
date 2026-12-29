import 'package:flutter/material.dart';

import '../services/budget_summary.dart' show formatRinggit;
import '../services/fixed_expense_service.dart';
import '../utils/expense_format.dart' show formatExpenseDate;
import 'ui/ui.dart';

/// A fixed payment has fallen due and the student already has an expense that
/// looks like it, paid before the due date. True means "that is the payment":
/// the expense stands in for it and the due date is not recorded again. False
/// records the due date. Null means the popup was closed: ask again next time.
Future<bool?> showFixedDueQuestion(BuildContext context, DueQuestion question) {
  final fixed = question.fixed;
  final expense = question.expense;
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.event_available_rounded,
      colors: AppColors.amber,
      title: 'Did you already pay this?',
      message:
          '"${fixed.name}" (${formatRinggit(fixed.amount)}) fell due on '
          '${formatExpenseDate(question.due)}. You have "${expense.itemName}" '
          'for ${formatRinggit(expense.totalAmount)} on '
          '${formatExpenseDate(expense.purchaseDay)}. Is that this payment?',
      confirmLabel: 'Yes, that is it',
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: 'No, record ${formatExpenseDate(question.due)}',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}
