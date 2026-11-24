import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../services/budget_summary.dart';

/// Explains Safe, Warning and Exceeded in plain English.
///
/// The text comes from [spendingStatusExplanation], which reads the real
/// threshold, so this sheet always matches how the status is calculated.
Future<void> showSpendingStatusInfo(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'What does the spending status mean?',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'The status compares what you have spent in this budget period '
              'with your budget amount.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 18),
            for (final status in SpendingStatus.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      spendingStatusIcon(status),
                      color: spendingStatusColor(status),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status.label,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: spendingStatusColor(status),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(spendingStatusExplanation(status)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
