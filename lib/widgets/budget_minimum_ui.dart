import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../services/budget_rules.dart';
import '../services/budget_service.dart';
import '../services/budget_summary.dart' show formatRinggit;
import '../services/fixed_expense_service.dart';
import 'ui/ui.dart';

/// Explains the least a budget may be, before the student types an amount:
/// the figure first, then every part of it.
class BudgetMinimumNotice extends StatelessWidget {
  const BudgetMinimumNotice({
    required this.minimum,
    required this.periodName,
    super.key,
  });

  final BudgetMinimum minimum;

  /// The week or month the budget covers, for example "December 2026".
  final String periodName;

  @override
  Widget build(BuildContext context) {
    final isWeekly = minimum.period == BudgetPeriod.weekly;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.primaryTint.withValues(
          alpha: AppColors.isDark ? 0.6 : 1,
        ),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 18,
                color: AppColors.primaryDeep,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Minimum for $periodName: ${formatRinggit(minimum.amount)}',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isWeekly
                ? 'Your fixed expenses are paid from this budget, so it '
                      'cannot be lower than what you pay every week.'
                : 'This month must cover your weekly budget for every week '
                      'in it, and the fixed expenses you pay each month.',
            style: TextStyle(
              color: AppColors.inkSoft,
              fontSize: 12.5,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          for (final line in minimum.lines)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      line.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatRinggit(line.amount),
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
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

/// The popup shown when a budget is lower than its minimum. Returns true when
/// the student chose to use the minimum, false to change the amount.
Future<bool> showBudgetTooLowDialog(
  BuildContext context, {
  required BudgetMinimum minimum,
  required double entered,
}) async {
  final isWeekly = minimum.period == BudgetPeriod.weekly;
  final use = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.account_balance_wallet_outlined,
      colors: AppColors.amber,
      title: 'Budget too low',
      message:
          'A ${minimum.period.label.toLowerCase()} budget of '
          '${formatRinggit(entered)} is below your minimum of '
          '${formatRinggit(minimum.amount)}. '
          '${isWeekly ? 'It must cover what you pay every week.' : 'It must cover your weekly budget and your monthly fixed expenses.'}',
      content: _MinimumLines(minimum: minimum),
      confirmLabel: 'Use ${formatRinggit(minimum.amount)}',
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: 'Change amount',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
  return use ?? false;
}

class _MinimumLines extends StatelessWidget {
  const _MinimumLines({required this.minimum});

  final BudgetMinimum minimum;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (final line in minimum.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      line.label,
                      style: TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatRinggit(line.amount),
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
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

/// After a fixed expense is saved, or a weekly budget changes, checks whether
/// a current budget is now lower than its minimum, and offers to raise it.
///
/// The change that caused it is always kept: a commitment is real whether or
/// not the budget covers it. Raising is the student's choice.
Future<void> offerBudgetRaiseIfNeeded(
  BuildContext context, {
  required String studentId,
  String message =
      'Your fixed expenses are saved. To cover them, raise your budget:',
}) async {
  final BudgetService budgetService;
  final List<BudgetShortfall> shortfalls;
  try {
    budgetService = BudgetService();
    final budgets = await budgetService.fetchStudentBudgets(studentId);
    final settings = await budgetService.fetchStudentBudgetSettings(studentId);
    final fixedExpenses = await FixedExpenseService().fetchStudentFixedExpenses(
      studentId,
    );
    shortfalls = BudgetRules.shortfalls(
      budgets: budgets,
      fixedExpenses: fixedExpenses,
      now: DateTime.now(),
      activeBudgetId: settings?.activeBudgetId,
    );
  } catch (_) {
    // The expense is already saved; the budget page shows the same rule.
    return;
  }
  if (shortfalls.isEmpty || !context.mounted) return;

  final raise = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      icon: Icons.trending_up_rounded,
      colors: AppColors.amber,
      title: 'Your budget is now too low',
      message: message,
      content: Column(
        children: [
          for (final item in shortfalls)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.budget.period.label} budget',
                      style: TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${formatRinggit(item.budget.amount)}  →  '
                    '${formatRinggit(item.minimum.amount)}',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      confirmLabel: 'Raise budget',
      onConfirm: () => Navigator.pop(context, true),
      cancelLabel: 'Later',
      onCancel: () => Navigator.pop(context, false),
    ),
  );
  if (raise != true) return;

  try {
    for (final item in shortfalls) {
      await budgetService.saveCurrentPeriodBudget(
        studentId: studentId,
        amount: item.minimum.amount,
        period: item.budget.period,
        existingBudget: item.budget,
        makeActive: false,
      );
    }
    if (context.mounted) showAppMessage(context, 'Budget raised.');
  } catch (error) {
    if (context.mounted) {
      showAppMessage(
        context,
        'Unable to raise the budget.\n$error',
        isError: true,
      );
    }
  }
}
