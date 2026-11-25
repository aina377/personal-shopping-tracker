import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../services/budget_summary.dart';
import 'ui/ui.dart';

/// Explains Safe, Warning and Exceeded in plain English.
///
/// The text comes from [spendingStatusExplanation], which reads the real
/// threshold, so this sheet always matches how the status is calculated.
Future<void> showSpendingStatusInfo(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SheetBody(
      children: [
        const SheetHeader(
          icon: Icons.speed_rounded,
          title: 'What does the spending status mean?',
          subtitle:
              'The status compares what you have spent in this budget period '
              'with your budget amount.',
          child: _ThresholdScale(),
        ),
        const SizedBox(height: 16),
        for (final status in SpendingStatus.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FadeSlideIn(
              delay: FadeSlideIn.stagger(status.index, stepMs: 80),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: spendingStatusColor(status).withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(
                    color: spendingStatusColor(status).withValues(alpha: 0.22),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GradientIconTile(
                      icon: spendingStatusIcon(status),
                      colors: spendingStatusGradient(status),
                      size: 42,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: spendingStatusColor(status),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            spendingStatusExplanation(status),
                            style: TextStyle(
                              color: AppColors.inkSoft,
                              fontSize: 13,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The budget drawn as one bar split where the status changes, from the real
/// threshold in [SpendingStatus].
class _ThresholdScale extends StatelessWidget {
  const _ThresholdScale();

  @override
  Widget build(BuildContext context) {
    final warning = (SpendingStatus.warningRatio * 100).round();
    const over = 20;

    Widget band(SpendingStatus status, int flex) => Expanded(
      flex: flex,
      child: Container(
        height: 10,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          gradient: LinearGradient(colors: spendingStatusHeroGradient(status)),
        ),
      ),
    );

    Widget mark(String text, int flex) => Expanded(
      flex: flex,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.visible,
        softWrap: false,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.75),
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return Column(
      children: [
        Row(
          children: [
            band(SpendingStatus.safe, warning),
            band(SpendingStatus.warning, 100 - warning),
            band(SpendingStatus.exceeded, over),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            mark('0%', warning),
            mark('$warning%', 100 - warning),
            mark('100%+', over),
          ],
        ),
      ],
    );
  }
}
