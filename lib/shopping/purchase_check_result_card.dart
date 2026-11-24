import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/shopping_list.dart';
import '../services/budget_summary.dart';

/// Result of UCD020 Check Purchase Budget.
///
/// Shows whether (spending already recorded + the estimated list total) stays
/// within the budget, using the same Safe / Warning / Exceeded thresholds and
/// colours as the dashboard. The estimate is read only: nothing here records
/// an expense or changes the real remaining budget.
class PurchaseCheckResultCard extends StatelessWidget {
  const PurchaseCheckResultCard({
    required this.estimate,
    required this.budgetPeriod,
    super.key,
  });

  final PurchaseBudgetEstimate estimate;
  final BudgetPeriod budgetPeriod;

  static String headlineFor(SpendingStatus status) {
    return switch (status) {
      SpendingStatus.safe => 'Within budget',
      SpendingStatus.warning => 'Approaching the limit',
      SpendingStatus.exceeded => 'Over budget',
    };
  }

  static String adviceFor(SpendingStatus status) {
    return switch (status) {
      SpendingStatus.safe =>
        'You can buy everything on this list and still stay comfortably '
            'within your budget.',
      SpendingStatus.warning =>
        'You can afford this list, but it brings you close to your limit. '
            'Remove anything you do not need right now.',
      SpendingStatus.exceeded =>
        'This list costs more than you have left. Remove or swap some items '
            'before you buy.',
    };
  }

  @override
  Widget build(BuildContext context) {
    // Same calculation as the dashboard, applied to the projected spending.
    final current = BudgetSummary(
      budgetAmount: estimate.budgetAmount,
      totalSpent: estimate.totalSpending,
    );
    final after = BudgetSummary(
      budgetAmount: estimate.budgetAmount,
      totalSpent: estimate.projectedTotal,
    );
    final status = after.status;
    final color = spendingStatusColor(status);
    final hasItems = estimate.potentialTotal > 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Status header.
          Container(
            color: color.withValues(alpha: 0.10),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    spendingStatusIcon(status),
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
                        hasItems
                            ? headlineFor(status)
                            : 'Add items to check',
                        style: TextStyle(
                          color: hasItems ? color : Colors.black87,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasItems
                            ? '${after.roundedPercentUsed}% of your '
                                  '${budgetPeriod.label.toLowerCase()} budget '
                                  'used after purchase'
                            : 'You have used ${current.roundedPercentUsed}% '
                                  'of your ${budgetPeriod.label.toLowerCase()} '
                                  'budget so far.',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StackedBudgetBar(
                  budgetAmount: estimate.budgetAmount,
                  currentSpent: estimate.totalSpending,
                  estimate: estimate.potentialTotal,
                  estimateColor: color,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _LegendDot(color: const Color(0xFF8A9A90)),
                    const SizedBox(width: 6),
                    const Text(
                      'Already spent',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(width: 14),
                    _LegendDot(color: color),
                    const SizedBox(width: 6),
                    const Text(
                      'This list',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const Spacer(),
                    Text(
                      'Budget ${formatRinggit(estimate.budgetAmount)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _FigureRow(
                  label: 'Spent so far',
                  value: formatRinggit(estimate.totalSpending),
                ),
                _FigureRow(
                  label: 'Estimated total of this list',
                  value: formatRinggit(estimate.potentialTotal),
                ),
                _FigureRow(
                  label: 'Remaining budget now',
                  value: current.isOverBudget
                      ? 'Over by ${formatRinggit(-current.remaining)}'
                      : formatRinggit(current.remaining),
                ),
                const Divider(height: 20),
                _FigureRow(
                  label: 'Remaining after purchase',
                  value: after.isOverBudget
                      ? 'Over by ${formatRinggit(-after.remaining)}'
                      : formatRinggit(after.remaining),
                  emphasis: true,
                  color: color,
                ),
                if (hasItems) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lightbulb_outline, color: color, size: 20),
                        const SizedBox(width: 8),
                        Expanded(child: Text(adviceFor(status))),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: Colors.grey),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'This is an estimate only. It does not record an '
                        'expense or change your real budget.',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One bar showing the spending already recorded and the estimated list on
/// top of it, against the budget. Anything beyond the budget is clipped; the
/// percentage in the header shows the real figure.
class _StackedBudgetBar extends StatelessWidget {
  const _StackedBudgetBar({
    required this.budgetAmount,
    required this.currentSpent,
    required this.estimate,
    required this.estimateColor,
  });

  final double budgetAmount;
  final double currentSpent;
  final double estimate;
  final Color estimateColor;

  @override
  Widget build(BuildContext context) {
    final currentShare = budgetAmount <= 0
        ? 1.0
        : (currentSpent / budgetAmount).clamp(0.0, 1.0);
    final totalShare = budgetAmount <= 0
        ? 1.0
        : ((currentSpent + estimate) / budgetAmount).clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 14,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              children: [
                Container(color: const Color(0xFFE7ECE8)),
                Container(
                  width: width * totalShare,
                  color: estimateColor,
                ),
                Container(
                  width: width * currentShare,
                  color: const Color(0xFF8A9A90),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _FigureRow extends StatelessWidget {
  const _FigureRow({
    required this.label,
    required this.value,
    this.emphasis = false,
    this.color,
  });

  final String label;
  final String value;
  final bool emphasis;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: emphasis ? 16 : 14,
      fontWeight: emphasis ? FontWeight.bold : FontWeight.w500,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: emphasis
                  ? style
                  : const TextStyle(color: Colors.black54),
            ),
          ),
          Text(value, style: style),
        ],
      ),
    );
  }
}
