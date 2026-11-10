import 'package:flutter/material.dart';

import 'expense_detail_page.dart';
import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
import 'services/expense_service.dart';

const Color _primaryGreen = Color(0xFF547A65);

/// UCD024 View Reports.
///
/// Opens on the current budget period, or the current month when no budget is
/// set, and lets the student switch between weekly and monthly, step back to
/// an earlier period, and tap a category to see the expenses behind it.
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

  /// Null means "follow the active budget", which is the default view.
  BudgetPeriod? _selectedPeriod;

  /// How many periods back from today. 0 is the current period; the future is
  /// never shown because nothing can be recorded there yet.
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _budgetsStream = _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.studentId,
    );
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
  }

  BudgetRange _rangeFor(BudgetPeriod period) {
    return BudgetRange.forPeriodOffset(period, _offset);
  }

  void _changePeriod(BudgetPeriod period) {
    setState(() {
      _selectedPeriod = period;
      // Periods are different lengths, so an offset from the old period would
      // land somewhere meaningless.
      _offset = 0;
    });
  }

  void _showCategoryExpenses({
    required String categoryName,
    required List<Expense> expenses,
  }) {
    final categoryExpenses =
        expenses
            .where((expense) => expense.categoryName == categoryName)
            .toList()
          ..sort((first, second) => second.dateTime.compareTo(first.dateTime));

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              categoryName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              '${categoryExpenses.length} '
              '${categoryExpenses.length == 1 ? 'expense' : 'expenses'}'
              '  -  RM ${Expense.totalOf(categoryExpenses).toStringAsFixed(2)}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 12),
            for (final expense in categoryExpenses)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFE2EEE5),
                  child: Icon(
                    expense.source == ExpenseSource.receipt
                        ? Icons.receipt_long_outlined
                        : Icons.shopping_bag_outlined,
                    color: _primaryGreen,
                  ),
                ),
                title: Text(expense.itemName),
                subtitle: Text(
                  '${formatExpenseDate(expense.dateTime)}'
                  '${expense.quantity > 1 ? ' - x${expense.quantity}' : ''}',
                ),
                trailing: Text(
                  'RM ${expense.totalAmount.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (context) => ExpenseDetailPage(
                        expense: expense,
                        onEdit: () => Navigator.of(context).pop(),
                        onDelete: () => Navigator.of(context).pop(),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: StreamBuilder<List<Budget>>(
        stream: _budgetsStream,
        builder: (context, budgetSnapshot) {
          if (budgetSnapshot.hasError) return const _ReportError();
          if (!budgetSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          return StreamBuilder<BudgetSettings?>(
            stream: _budgetSettingsStream,
            builder: (context, settingsSnapshot) {
              if (settingsSnapshot.hasError) return const _ReportError();
              if (settingsSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final budget = Budget.activeBudgetFor(
                budgetSnapshot.data!,
                DateTime.now(),
                activeBudgetId: settingsSnapshot.data?.activeBudgetId,
              );
              final period =
                  _selectedPeriod ?? budget?.period ?? BudgetPeriod.monthly;
              final range = _rangeFor(period);

              // The budget figures only make sense while the report shows the
              // exact period that budget covers.
              final budgetForRange =
                  (_offset == 0 && budget != null && budget.period == period)
                  ? budget
                  : null;

              return StreamBuilder<List<Expense>>(
                stream: _expensesStream,
                builder: (context, expenseSnapshot) {
                  if (expenseSnapshot.hasError) return const _ReportError();
                  if (!expenseSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final expenses = expenseSnapshot.data!
                      .where((expense) => range.contains(expense.dateTime))
                      .toList();
                  final total = Expense.totalOf(expenses);

                  final byCategory = <String, double>{};
                  for (final expense in expenses) {
                    byCategory.update(
                      expense.categoryName,
                      (value) => value + expense.totalAmount,
                      ifAbsent: () => expense.totalAmount,
                    );
                  }
                  final categories = byCategory.entries.toList()
                    ..sort(
                      (first, second) => second.value.compareTo(first.value),
                    );

                  return ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      SegmentedButton<BudgetPeriod>(
                        segments: const [
                          ButtonSegment<BudgetPeriod>(
                            value: BudgetPeriod.weekly,
                            label: Text('Weekly'),
                          ),
                          ButtonSegment<BudgetPeriod>(
                            value: BudgetPeriod.monthly,
                            label: Text('Monthly'),
                          ),
                        ],
                        selected: <BudgetPeriod>{period},
                        onSelectionChanged: (selection) =>
                            _changePeriod(selection.first),
                      ),
                      const SizedBox(height: 16),
                      _PeriodNavigator(
                        label: '${formatExpenseDate(range.start)} - '
                            '${formatExpenseDate(range.end)}',
                        subtitle: _offset == 0
                            ? 'Current ${period == BudgetPeriod.weekly ? 'week' : 'month'}'
                            : null,
                        onPrevious: () => setState(() => _offset -= 1),
                        onNext: _offset >= 0
                            ? null
                            : () => setState(() => _offset += 1),
                      ),
                      const SizedBox(height: 20),
                      _ReportTotalCard(
                        total: total,
                        numberOfExpenses: expenses.length,
                        budget: budgetForRange,
                      ),
                      const SizedBox(height: 28),
                      const Text(
                        'Spending by category',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (categories.isNotEmpty)
                        const Text(
                          'Tap a category to see the expenses behind it.',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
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
                            onTap: () => _showCategoryExpenses(
                              categoryName: entry.key,
                              expenses: expenses,
                            ),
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

class _PeriodNavigator extends StatelessWidget {
  const _PeriodNavigator({
    required this.label,
    required this.subtitle,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final String? subtitle;
  final VoidCallback onPrevious;

  /// Null disables the button, which is how the future is kept out of reach.
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous period',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Next period',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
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
        color: _primaryGreen,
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
            '$numberOfExpenses recorded '
            '${numberOfExpenses == 1 ? 'expense' : 'expenses'}',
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
    required this.onTap,
  });

  final String category;
  final double total;
  final double allSpending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final percentage = allSpending == 0 ? 0.0 : total / allSpending;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    category,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text('RM ${total.toStringAsFixed(2)}'),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: percentage.clamp(0.0, 1.0),
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
              color: _primaryGreen,
              backgroundColor: const Color(0xFFE2EEE5),
            ),
          ],
        ),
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
  const _ReportError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Unable to load report. Please try again.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
