import 'package:flutter/material.dart';

import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
import 'services/budget_summary.dart';
import 'services/expense_service.dart';
import 'widgets/spending_status_info.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  final BudgetService _budgetService = BudgetService();
  final ExpenseService _expenseService = ExpenseService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;

  /// UCD016 View Budget needs the spending in the period, loaded the same way
  /// as the dashboard.
  late final Stream<List<Expense>> _expensesStream;

  @override
  void initState() {
    super.initState();
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
    _budgetsStream = _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.studentId,
    );
  }

  Future<void> _showBudgetEditor(
    List<Budget> budgets, {
    BudgetSettings? settings,
    BudgetPeriod initialPeriod = BudgetPeriod.monthly,
  }) async {
    final now = DateTime.now();
    final existingBudget = _currentBudgetForPeriod(
      budgets,
      period: initialPeriod,
      now: now,
      activeBudgetId: settings?.activeBudgetId,
    );
    final amountController = TextEditingController(
      text: existingBudget?.amount.toStringAsFixed(2) ?? '',
    );
    final formKey = GlobalKey<FormState>();
    var selectedPeriod = initialPeriod;
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final periodRange = BudgetRange.forPeriod(selectedPeriod, now);
            final matchingBudget = _currentBudgetForPeriod(
              budgets,
              period: selectedPeriod,
              now: now,
              activeBudgetId: settings?.activeBudgetId,
            );

            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                24 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      matchingBudget == null ? 'Set a budget' : 'Update budget',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your target applies to the current week or calendar month.',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<BudgetPeriod>(
                      initialValue: selectedPeriod,
                      decoration: const InputDecoration(
                        labelText: 'Budget period',
                        prefixIcon: Icon(Icons.calendar_month_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: BudgetPeriod.values.map((period) {
                        return DropdownMenuItem(
                          value: period,
                          child: Text(period.label),
                        );
                      }).toList(),
                      onChanged: saving
                          ? null
                          : (period) {
                              if (period == null) return;
                              final budget = _currentBudgetForPeriod(
                                budgets,
                                period: period,
                                now: now,
                                activeBudgetId: settings?.activeBudgetId,
                              );
                              setSheetState(() {
                                selectedPeriod = period;
                                amountController.text =
                                    budget?.amount.toStringAsFixed(2) ?? '';
                              });
                            },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: amountController,
                      enabled: !saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Budget amount (RM)',
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                        prefixText: 'RM ',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final amount = double.tryParse(value?.trim() ?? '');
                        if (amount == null || !amount.isFinite || amount <= 0) {
                          return 'Enter a valid amount greater than RM 0';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${_formatDate(periodRange.start)} - ${_formatDate(periodRange.end)}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              if (!formKey.currentState!.validate()) return;
                              setSheetState(() => saving = true);
                              try {
                                final activeBudget = _currentBudgetForPeriod(
                                  budgets,
                                  period: selectedPeriod,
                                  now: now,
                                  activeBudgetId: settings?.activeBudgetId,
                                );
                                await _budgetService.saveCurrentPeriodBudget(
                                  studentId: widget.studentId,
                                  amount: double.parse(
                                    amountController.text.trim(),
                                  ),
                                  period: selectedPeriod,
                                  existingBudget: activeBudget,
                                );
                                if (context.mounted) Navigator.pop(context);
                              } catch (error) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Unable to save budget.\n$error',
                                    ),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                                setSheetState(() => saving = false);
                              }
                            },
                      icon: saving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(saving ? 'Saving...' : 'Save budget'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    amountController.dispose();
  }

  Budget? _currentBudgetForPeriod(
    List<Budget> budgets, {
    required BudgetPeriod period,
    required DateTime now,
    required String? activeBudgetId,
  }) {
    final candidates = budgets
        .where(
          (budget) => budget.period == period && budget.isActiveOn(now),
        )
        .toList();

    if (activeBudgetId != null && activeBudgetId.isNotEmpty) {
      for (final candidate in candidates) {
        if (candidate.id == activeBudgetId) return candidate;
      }
    }

    return candidates.length == 1 ? candidates.single : null;
  }

  Future<void> _deleteBudget(Budget budget, BudgetSettings? settings) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete budget?'),
        content: Text(
          'This removes the ${budget.period.label.toLowerCase()} target for its current period. Expenses are not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !mounted) return;

    try {
      await _budgetService.deleteBudget(budget, settings: settings);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Budget deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to delete budget.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _showOnDashboard(Budget budget) async {
    try {
      await _budgetService.setActiveBudget(budget);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'The dashboard now shows your ${budget.period.label.toLowerCase()} budget.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to change the dashboard budget.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Budget')),
      body: StreamBuilder<List<Budget>>(
        stream: _budgetsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Unable to load budgets.\n\n${snapshot.error}'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final budgets = snapshot.data!;
          final now = DateTime.now();
          final activeBudgets =
              budgets.where((budget) => budget.isActiveOn(now)).toList();

          return StreamBuilder<BudgetSettings?>(
            stream: _budgetSettingsStream,
            builder: (context, settingsSnapshot) {
              if (settingsSnapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Unable to load the active budget selection.\n\n${settingsSnapshot.error}',
                    ),
                  ),
                );
              }
              if (settingsSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final settings = settingsSnapshot.data;
              // The budget selected for the dashboard (UCD016).
              final selectedBudget = Budget.activeBudgetFor(
                budgets,
                now,
                activeBudgetId: settings?.activeBudgetId,
              );

              return StreamBuilder<List<Expense>>(
                stream: _expensesStream,
                builder: (context, expenseSnapshot) {
                  final expenses = expenseSnapshot.data;

                  return ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      const Text(
                        'Current targets',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'You can keep a weekly and a monthly target. Choose which one the dashboard shows with "Show on dashboard". Saving a target also selects it.',
                        style: TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 20),
                      if (activeBudgets.isEmpty)
                        _EmptyBudgetState(
                          onSetBudget: () =>
                              _showBudgetEditor(budgets, settings: settings),
                        )
                      else
                        ...activeBudgets.map((budget) {
                          void onEdit() => _showBudgetEditor(
                            budgets,
                            settings: settings,
                            initialPeriod: budget.period,
                          );
                          void onDelete() => _deleteBudget(budget, settings);

                          return _BudgetCard(
                            budget: budget,
                            summary: expenses == null
                                ? null
                                : BudgetSummary.of(budget, expenses),
                            loadFailed: expenseSnapshot.hasError,
                            now: now,
                            isOnDashboard: budget.id == selectedBudget?.id,
                            onShowOnDashboard: () => _showOnDashboard(budget),
                            onEdit: onEdit,
                            onDelete: onDelete,
                          );
                        }),
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showBudgetEditor(budgets, settings: settings),
                        icon: const Icon(Icons.add),
                        label: const Text('Set or update a target'),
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

class _EmptyBudgetState extends StatelessWidget {
  const _EmptyBudgetState({required this.onSetBudget});

  final VoidCallback onSetBudget;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0EB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(Icons.account_balance_wallet_outlined, size: 38),
          const SizedBox(height: 10),
          const Text(
            'No current budget target',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Set a weekly or monthly target to monitor your spending.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: onSetBudget, child: const Text('Set budget')),
        ],
      ),
    );
  }
}

/// UCD016 View Budget for one current target: progress, status, spent and
/// left, percentage used and days left in the period. The target the dashboard
/// follows is marked "On dashboard"; any other gets a "Show on dashboard"
/// button so the student chooses which one the dashboard displays.
class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.budget,
    required this.summary,
    required this.loadFailed,
    required this.now,
    required this.isOnDashboard,
    required this.onShowOnDashboard,
    required this.onEdit,
    required this.onDelete,
  });

  final Budget budget;

  /// Null while the expenses are still loading or failed to load.
  final BudgetSummary? summary;
  final bool loadFailed;
  final DateTime now;
  final bool isOnDashboard;
  final VoidCallback onShowOnDashboard;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final summary = this.summary;
    final color = summary?.statusColor ?? Colors.grey;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(18, 10, 6, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isOnDashboard
              ? color.withValues(alpha: 0.45)
              : const Color(0xFFE0E5DE),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${budget.period.label} budget',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (isOnDashboard)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2EEE5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle,
                        size: 14,
                        color: Color(0xFF365744),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'On dashboard',
                        style: TextStyle(
                          color: Color(0xFF365744),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              _BudgetMenu(onEdit: onEdit, onDelete: onDelete),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatRinggit(budget.amount),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatDate(budget.startDate)} - '
                  '${_formatDate(budget.endDate)}  ·  '
                  '${budgetDaysLeftLabel(budget, now)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 16),
                if (summary == null)
                  Text(
                    loadFailed
                        ? 'Unable to load your spending for this period.'
                        : 'Loading your spending...',
                    style: const TextStyle(color: Colors.grey),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LinearProgressIndicator(
                            // Clamped at 100%; the text shows the real figure.
                            value: summary.progress,
                            minHeight: 10,
                            color: color,
                            backgroundColor: color.withValues(alpha: 0.15),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${summary.roundedPercentUsed}% used',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    summary.isOverBudget
                        ? '${formatRinggit(summary.totalSpent)} spent, '
                              '${formatRinggit(-summary.remaining)} over'
                        : '${formatRinggit(summary.totalSpent)} spent, '
                              '${formatRinggit(summary.remaining)} left',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              spendingStatusIcon(summary.status),
                              size: 16,
                              color: color,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              summary.status.label,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'What does this status mean?',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => showSpendingStatusInfo(context),
                        icon: const Icon(
                          Icons.info_outline,
                          size: 20,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ],
                if (!isOnDashboard) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onShowOnDashboard,
                    icon: const Icon(Icons.dashboard_outlined, size: 18),
                    label: const Text('Show on dashboard'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetMenu extends StatelessWidget {
  const _BudgetMenu({required this.onEdit, required this.onDelete});

  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        if (value == 'edit') onEdit();
        if (value == 'delete') onDelete();
      },
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }
}

String _formatDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}
