import 'package:flutter/material.dart';

import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
import 'services/expense_service.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final BudgetService _budgetService = BudgetService();
  final ExpenseService _expenseService = ExpenseService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;
  late final Stream<List<Expense>> _expensesStream;

  @override
  void initState() {
    super.initState();
    _budgetsStream = _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.studentId,
    );
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: StreamBuilder<List<Budget>>(
        stream: _budgetsStream,
        builder: (context, budgetSnapshot) {
          if (budgetSnapshot.hasError) {
            return _ReportError(
              'Unable to load report data.\n\n${budgetSnapshot.error}',
            );
          }
          if (!budgetSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          return StreamBuilder<BudgetSettings?>(
            stream: _budgetSettingsStream,
            builder: (context, settingsSnapshot) {
              if (settingsSnapshot.hasError) {
                return _ReportError(
                  'Unable to load active budget selection.\n\n${settingsSnapshot.error}',
                );
              }
              if (settingsSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final now = DateTime.now();
              final budget = Budget.activeBudgetFor(
                budgetSnapshot.data!,
                now,
                activeBudgetId: settingsSnapshot.data?.activeBudgetId,
              );
              final range =
                  budget?.range ?? BudgetRange.forPeriod(BudgetPeriod.monthly, now);

              return StreamBuilder<List<Expense>>(
                stream: _expensesStream,
                builder: (context, expenseSnapshot) {
                  if (expenseSnapshot.hasError) {
                    return _ReportError(
                      'Unable to load report data.\n\n${expenseSnapshot.error}',
                    );
                  }
                  if (!expenseSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final expenses = expenseSnapshot.data!
                      .where((expense) => range.contains(expense.dateTime))
                      .toList();
              final total = expenses.fold<double>(
                0,
                (total, expense) => total + expense.price,
              );
              final byCategory = <String, double>{};
              for (final expense in expenses) {
                byCategory.update(
                  expense.categoryName,
                  (total) => total + expense.price,
                  ifAbsent: () => expense.price,
                );
              }
              final categories = byCategory.entries.toList()
                ..sort((first, second) => second.value.compareTo(first.value));

                  return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    budget == null
                        ? 'Monthly summary'
                        : '${budget.period.label} summary',
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_formatDate(range.start)} - ${_formatDate(range.end)}',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 20),
                  _ReportTotalCard(
                    total: total,
                    numberOfExpenses: expenses.length,
                    budget: budget,
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Spending by category',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  if (categories.isEmpty)
                    const _NoReportData()
                  else
                    ...categories.map(
                      (entry) => _CategorySummaryRow(
                        category: entry.key,
                        total: entry.value,
                        allSpending: total,
                      ),
                    ),
                ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _ReportTotalCard extends StatelessWidget {
  const _ReportTotalCard({
    required this.total,
    required this.numberOfExpenses,
    required this.budget,
  });

  final double total;
  final int numberOfExpenses;
  final Budget? budget;

  @override
  Widget build(BuildContext context) {
    final remaining = budget == null ? null : budget!.amount - total;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF547A65),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Total spent', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 6),
          Text(
            'RM ${total.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 31,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '$numberOfExpenses recorded ${numberOfExpenses == 1 ? 'expense' : 'expenses'}',
            style: const TextStyle(color: Colors.white),
          ),
          if (remaining != null) ...[
            const SizedBox(height: 4),
            Text(
              remaining >= 0
                  ? 'Remaining budget: RM ${remaining.toStringAsFixed(2)}'
                  : 'Over budget: RM ${remaining.abs().toStringAsFixed(2)}',
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategorySummaryRow extends StatelessWidget {
  const _CategorySummaryRow({
    required this.category,
    required this.total,
    required this.allSpending,
  });

  final String category;
  final double total;
  final double allSpending;

  @override
  Widget build(BuildContext context) {
    final percentage = allSpending == 0 ? 0.0 : total / allSpending;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  category,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text('RM ${total.toStringAsFixed(2)}'),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: percentage.clamp(0.0, 1.0),
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: const Color(0xFF547A65),
            backgroundColor: const Color(0xFFE2EEE5),
          ),
        ],
      ),
    );
  }
}

class _NoReportData extends StatelessWidget {
  const _NoReportData();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 32),
      child: Center(child: Text('No spending is recorded for this period.')),
    );
  }
}

class _ReportError extends StatelessWidget {
  const _ReportError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}

String _formatDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}
