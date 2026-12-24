import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../models/fixed_expense.dart';
import '../services/budget_summary.dart' show formatRinggit;
import '../services/duplicate_guard.dart';
import '../services/expense_service.dart';
import '../utils/expense_format.dart' show formatExpenseDate;
import 'ui/ui.dart';

/// What happened when a new expense met a fixed expense it seems to be.
enum FixedMatchOutcome {
  /// The student closed the popup: go back to the form.
  back,

  /// The expense was not added, because the fixed expense already records it
  /// (and its payment was corrected when the amount differed).
  handled,

  /// The student said it is a different expense: add it as usual.
  addAnyway,
}

/// The items of an earlier receipt, one per line ("• Cream O Vanilla 120g —
/// RM 4.50"), at most three, then how many more there are.
String _itemLines(List<Expense> earlier) {
  const shown = 3;
  final lines = [
    for (final expense in earlier.take(shown))
      '• ${expense.itemName} — ${formatRinggit(expense.totalAmount)}',
  ];
  final more = earlier.length - shown;
  if (more > 0) lines.add('and $more more');
  return lines.join('\n');
}

/// A receipt or document with this number is already saved. Shows its number
/// and what was saved from it, and asks. True means "it is the same document,
/// do not add it".
///
/// [sameTotal] is true when the new document also comes to the same total,
/// which makes it almost certainly the same one.
Future<bool?> showSameReceiptDialog(
  BuildContext context,
  List<Expense> earlier, {
  required String reference,
  required bool sameTotal,
  bool editing = false,
}) {
  final first = earlier.first;
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.content_paste_off_rounded,
      colors: AppColors.amber,
      title: sameTotal
          ? 'This document has been uploaded'
          : 'Possible duplicate receipt',
      message:
          'You already saved a document with the number $reference on '
          '${formatExpenseDate(first.dateTime)}:\n'
          '${_itemLines(earlier)}\n\n'
          '${sameTotal ? 'It comes to the same total. ' : ''}'
          'Is this the same receipt?',
      confirmLabel: editing ? "Yes, don't save" : "Yes, don't add",
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: editing ? 'No, save it' : 'No, add it',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}

/// The same item, price and day is already recorded. True means "it is the
/// same, do not add it".
Future<bool?> showPossibleDuplicateDialog(
  BuildContext context,
  Expense existing, {
  bool editing = false,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.copy_all_rounded,
      colors: AppColors.amber,
      title: 'Possible duplicate',
      message:
          'You already added "${existing.itemName}" for '
          '${formatRinggit(existing.totalAmount)} '
          '(${existing.categoryName}) on '
          '${formatExpenseDate(existing.dateTime)}. '
          '${editing ? 'After this change the expense you are editing is the '
                    'same. ' : ''}Is this the same purchase?',
      confirmLabel: editing ? "Yes, don't save" : "Yes, don't add",
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: editing ? 'No, save it' : 'No, add it',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}

/// A receipt about to be saved has no number to compare, but its items have
/// the same names and prices as items saved on the same day. True means "it
/// is the same receipt, do not add it".
Future<bool?> showPossibleDuplicateReceiptDialog(
  BuildContext context,
  List<Expense> earlier,
) {
  final first = earlier.first;
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.copy_all_rounded,
      colors: AppColors.amber,
      title: 'Possible duplicate receipt',
      message:
          'No receipt number could be compared, but you already saved these '
          'items with the same prices on '
          '${formatExpenseDate(first.dateTime)}:\n'
          '${_itemLines(earlier)}\n\n'
          'Is this the same receipt?',
      confirmLabel: "Yes, don't add",
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: 'No, add it',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}

/// The new expense seems to be a bill the app already records. Shows the
/// right question for it and carries out the answer: nothing is added, or this
/// month's payment is corrected to the amount of the bill.
Future<FixedMatchOutcome> resolveFixedMatch(
  BuildContext context, {
  required FixedMatch match,
  required double amount,
  required ExpenseService expenseService,
  String? referenceNumber,
}) async {
  final fixed = match.fixed;
  final unit = fixed.frequency == FixedFrequency.weekly ? 'week' : 'month';
  final end = fixed.endDate;
  final until = end == null ? '' : formatExpenseDate(end);

  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => match.sameAmount
        ? AppDialog(
            icon: Icons.event_repeat_rounded,
            colors: AppColors.amber,
            title: 'You already have this bill',
            message:
                '"${fixed.name}" (${formatRinggit(fixed.amount)} a $unit) is '
                'recorded for you ${end == null ? 'every $unit' : 'until $until'}'
                ', so it is not added again.',
            confirmLabel: 'OK, do not add',
            onConfirm: () => Navigator.pop(context, true),
            cancelLabel: 'This is a different bill',
            onCancel: () => Navigator.pop(context, false),
          )
        : AppDialog(
            icon: Icons.event_repeat_rounded,
            colors: AppColors.amber,
            title: 'This looks like "${fixed.name}"',
            message:
                'Your fixed expense says ${formatRinggit(fixed.amount)} a '
                '$unit, but this bill is ${formatRinggit(amount)}. Change '
                '${formatExpenseDate(match.due)}\'s record to '
                '${formatRinggit(amount)}? Later ${unit}s stay at '
                '${formatRinggit(fixed.amount)} until you edit the fixed '
                'expense.',
            confirmLabel: 'Change to ${formatRinggit(amount)}',
            onConfirm: () => Navigator.pop(context, true),
            cancelLabel: 'Add as a new expense',
            onCancel: () => Navigator.pop(context, false),
          ),
  );

  if (answer == null) return FixedMatchOutcome.back;
  if (!answer) return FixedMatchOutcome.addAnyway;

  final payment = match.payment;
  try {
    if (!match.sameAmount && payment != null) {
      await expenseService.updateAmount(payment, amount);
    }
    if (payment != null &&
        payment.referenceNumber == null &&
        DuplicateGuard.isUsableReference(referenceNumber)) {
      // The bill's own number is kept, so the same bill is caught next time.
      await expenseService.attachReference(payment, referenceNumber!);
    }
  } catch (_) {
    // The bill is not added either way; the record is only an improvement.
  }
  return FixedMatchOutcome.handled;
}

/// Something planned on the Check Purchase Budget list is already on the list
/// or already recorded as an expense. True means "skip it", false "add it
/// anyway", null that the student closed the popup.
Future<bool?> showPlannedRepeatDialog(
  BuildContext context, {
  required String title,
  required String message,
  String skipLabel = "Yes, don't add",
  String addLabel = 'No, add it',
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.copy_all_rounded,
      colors: AppColors.amber,
      title: title,
      message: message,
      confirmLabel: skipLabel,
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: addLabel,
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}

/// A new fixed expense has the name of one the student already has, and their
/// dates overlap, so every week or month they share would be recorded twice.
/// True means "do not add it".
Future<bool?> showSameFixedDialog(
  BuildContext context,
  FixedExpense existing, {
  required double amount,
  bool editing = false,
}) {
  final unit = existing.frequency == FixedFrequency.weekly ? 'week' : 'month';
  final end = existing.endDate;
  final dates = end == null
      ? 'from ${formatExpenseDate(existing.startDate)}, no end date'
      : '${formatExpenseDate(existing.startDate)} to ${formatExpenseDate(end)}';
  final sameAmount = (existing.amount - amount).abs() < 0.005;
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.event_repeat_rounded,
      colors: AppColors.amber,
      title: 'You already have this commitment',
      message:
          '"${existing.name}" (${formatRinggit(existing.amount)} a $unit, '
          '$dates) is already recorded, and its dates overlap with this one, '
          'so it would be counted twice.'
          '${sameAmount ? '' : ' If the price changed, edit the existing one '
                    'instead, or start the new one after it ends.'}',
      confirmLabel: editing ? "Don't save" : "Don't add",
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: editing ? 'Save anyway' : 'Add anyway',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}

/// A new fixed expense would record something already added by hand. True
/// means "replace it with the fixed expense".
Future<bool?> showAlreadyRecordedDialog(
  BuildContext context,
  Expense existing,
) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.swap_horiz_rounded,
      colors: AppColors.amber,
      title: 'This is already recorded',
      message:
          '"${existing.itemName}" for ${formatRinggit(existing.totalAmount)} '
          'on ${formatExpenseDate(existing.dateTime)} is in your Additional '
          'expenses. Make it a fixed expense instead? The Additional record is '
          'replaced, so it is not counted twice.',
      confirmLabel: 'Replace with fixed',
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: 'Keep both',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
}
