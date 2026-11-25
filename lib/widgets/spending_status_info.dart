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
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'What does the spending status mean?',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'The status compares what you have spent in this budget period '
              'with your budget amount.',
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            for (final status in SpendingStatus.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: spendingStatusColor(status).withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(
                      color: spendingStatusColor(status)
                          .withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GradientIconTile(
                        icon: spendingStatusIcon(status),
                        colors: spendingStatusGradient(status),
                        size: 40,
                        glow: false,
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
          ],
        ),
      ),
    ),
  );
}
