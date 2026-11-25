import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/shopping_list.dart';
import '../services/budget_summary.dart';
import '../widgets/ui/ui.dart';

/// Result of UCD020 Check Purchase Budget, in two parts: the verdict on the
/// aurora hero ([PurchaseCheckHero]) and the figures behind it in the page
/// ([PurchaseCheckBreakdown]).
///
/// Both show whether (spending already recorded + the estimated list total)
/// stays within the budget, using the same Safe / Warning / Exceeded
/// thresholds and colours as the dashboard. The estimate is read only:
/// nothing here records an expense or changes the real remaining budget.
abstract final class PurchaseCheckWording {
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
}

/// The verdict on the aurora: a ring with what is already spent and what the
/// list would add, the headline, and three key figures.
class PurchaseCheckHero extends StatelessWidget {
  const PurchaseCheckHero({
    required this.estimate,
    required this.budgetPeriod,
    super.key,
  });

  final PurchaseBudgetEstimate estimate;
  final BudgetPeriod budgetPeriod;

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
    final hasItems = estimate.potentialTotal > 0;
    final period = budgetPeriod.label.toLowerCase();
    final budget = estimate.budgetAmount;
    final spentShare = budget <= 0 ? 1.0 : estimate.totalSpending / budget;
    final listShare = budget <= 0 ? 0.0 : estimate.potentialTotal / budget;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: TiltOnTouch(
            borderRadius: BorderRadius.circular(90),
            child: _DualRing(
              spentShare: spentShare,
              listShare: listShare,
              listColors: hasItems
                  ? spendingStatusHeroGradient(status)
                  : const [AppColors.lilac, AppColors.spark],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${(hasItems ? after : current).roundedPercentUsed}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.3,
                    ),
                  ),
                  Text(
                    hasItems ? 'after purchase' : 'used so far',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (hasItems) ...[
              Icon(
                spendingStatusIcon(status),
                color: spendingStatusHeroGradient(status).first,
                size: 22,
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                hasItems
                    ? PurchaseCheckWording.headlineFor(status)
                    : 'Add items to check',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          hasItems
              ? '${after.roundedPercentUsed}% of your $period budget used '
                    'after purchase'
              : 'You have used ${current.roundedPercentUsed}% of your $period '
                    'budget so far.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 18),
        GlassFactStrip(
          facts: [
            GlassFact(
              icon: Icons.receipt_long_rounded,
              label: 'Spent so far',
              value: formatRinggit(estimate.totalSpending),
            ),
            GlassFact(
              icon: Icons.shopping_cart_rounded,
              label: 'This list',
              value: formatRinggit(estimate.potentialTotal),
            ),
            GlassFact(
              icon: after.isOverBudget
                  ? Icons.trending_up_rounded
                  : Icons.savings_rounded,
              label: after.isOverBudget ? 'Over after' : 'Left after',
              value: formatRinggit(after.remaining.abs()),
            ),
          ],
        ),
      ],
    );
  }
}

/// A ring with two arcs: the spending already recorded, then the list on top
/// of it. Anything beyond the budget is clipped; the label shows the real
/// percentage.
class _DualRing extends StatelessWidget {
  const _DualRing({
    required this.spentShare,
    required this.listShare,
    required this.listColors,
    required this.child,
  });

  final double spentShare;
  final double listShare;
  final List<Color> listColors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const size = 172.0;
    final spent = spentShare.clamp(0.0, 1.0);
    final list = (spentShare + listShare).clamp(0.0, 1.0) - spent;

    return TweenAnimationBuilder<Offset>(
      tween: Tween<Offset>(begin: Offset.zero, end: Offset(spent, list)),
      duration: const Duration(milliseconds: 1300),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => CustomPaint(
        painter: _DualRingPainter(
          spent: value.dx,
          list: value.dy,
          listColors: listColors,
        ),
        child: child,
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(child: child),
      ),
    );
  }
}

class _DualRingPainter extends CustomPainter {
  const _DualRingPainter({
    required this.spent,
    required this.list,
    required this.listColors,
  });

  final double spent;
  final double list;
  final List<Color> listColors;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 15.0;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const start = -math.pi / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Colors.white.withValues(alpha: 0.14),
    );

    if (list > 0.001) {
      final from = start + 2 * math.pi * spent;
      final sweep = 2 * math.pi * list;
      final shader = SweepGradient(
        colors: listColors,
        endAngle: math.max(sweep, 0.01),
        transform: GradientRotation(from),
      ).createShader(rect);
      for (final blur in [7.0, 0.0]) {
        canvas.drawArc(
          rect,
          from,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.round
            ..shader = shader
            ..maskFilter = blur > 0
                ? MaskFilter.blur(BlurStyle.normal, blur)
                : null,
        );
      }
    }

    if (spent > 0.001) {
      canvas.drawArc(
        rect,
        start,
        2 * math.pi * spent,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.6),
      );
    }
  }

  @override
  bool shouldRepaint(_DualRingPainter oldDelegate) =>
      oldDelegate.spent != spent ||
      oldDelegate.list != list ||
      oldDelegate.listColors != listColors;
}

/// The figures behind the verdict: a stacked bar, the amounts, advice and the
/// reminder that this is only an estimate.
class PurchaseCheckBreakdown extends StatelessWidget {
  const PurchaseCheckBreakdown({required this.estimate, super.key});

  final PurchaseBudgetEstimate estimate;

  @override
  Widget build(BuildContext context) {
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

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StackedBudgetBar(
            budgetAmount: estimate.budgetAmount,
            currentSpent: estimate.totalSpending,
            estimate: estimate.potentialTotal,
            estimateColors: spendingStatusGradient(status),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _LegendDot(color: AppColors.muted),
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
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Budget ${formatRinggit(estimate.budgetAmount)}',
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                    fontWeight: FontWeight.w700,
                  ),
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
              message: PurchaseCheckWording.adviceFor(status),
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
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'This is an estimate only. It does not record an expense or '
                  'change your real budget.',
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
    );
  }
}

/// One bar showing the spending already recorded and the estimated list on
/// top of it, against the budget. Anything beyond the budget is clipped; the
/// percentage on the hero shows the real figure.
class _StackedBudgetBar extends StatelessWidget {
  const _StackedBudgetBar({
    required this.budgetAmount,
    required this.currentSpent,
    required this.estimate,
    required this.estimateColors,
  });

  final double budgetAmount;
  final double currentSpent;
  final double estimate;
  final List<Color> estimateColors;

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
            return TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (context, grow, _) => Stack(
                children: [
                  Container(color: AppColors.track),
                  Container(
                    width: width * totalShare * grow,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(colors: estimateColors),
                    ),
                  ),
                  Container(
                    width: width * currentShare * grow,
                    decoration: BoxDecoration(
                      color: AppColors.muted,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ],
              ),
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
