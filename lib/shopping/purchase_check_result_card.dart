import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/shopping_list.dart';
import '../services/budget_summary.dart';
import '../widgets/ui/ui.dart';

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
    final gradient = hasItems
        ? spendingStatusGradient(status)
        : const [Color(0xFF818CF8), Color(0xFF0E7490)];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Status header.
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
            ),
            child: Stack(
              children: [
                const Positioned(
                  right: -30,
                  top: -40,
                  child: DecorRing(size: 130, opacity: 0.14, stroke: 22),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Icon(
                          hasItems
                              ? spendingStatusIcon(status)
                              : Icons.shopping_cart_checkout_rounded,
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
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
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
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StackedBudgetBar(
                  budgetAmount: estimate.budgetAmount,
                  currentSpent: estimate.totalSpending,
                  estimate: estimate.potentialTotal,
                  estimateColor: color,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const _LegendDot(color: Color(0xFF9CA3C0)),
                    const SizedBox(width: 6),
                    Text(
                      'Already spent',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSoft,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 14),
                    _LegendDot(color: color),
                    const SizedBox(width: 6),
                    Text(
                      'This list',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSoft,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Budget ${formatRinggit(estimate.budgetAmount)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSoft,
                        fontWeight: FontWeight.w700,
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
                const Divider(height: 22),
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
                  InfoBanner(
                    icon: Icons.lightbulb_rounded,
                    color: color,
                    message: adviceFor(status),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.muted,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'This is an estimate only. It does not record an '
                        'expense or change your real budget.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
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
        height: 16,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              children: [
                Container(color: AppColors.track),
                Container(
                  width: width * totalShare,
                  color: estimateColor,
                ),
                Container(
                  width: width * currentShare,
                  color: const Color(0xFF9CA3C0),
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
      fontSize: emphasis ? 17 : 14,
      fontWeight: emphasis ? FontWeight.w800 : FontWeight.w700,
      color: color ?? AppColors.ink,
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
                  : TextStyle(
                      color: AppColors.inkSoft,
                      fontWeight: FontWeight.w500,
                    ),
            ),
          ),
          Text(value, style: style),
        ],
      ),
    );
  }
}
