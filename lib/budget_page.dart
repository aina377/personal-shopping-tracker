import 'package:flutter/material.dart';

import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'services/budget_service.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  final BudgetService _budgetService = BudgetService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;

  @override
  void initState() {
    super.initState();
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
              return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Current targets',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Set one active target at a time. Saving a weekly or monthly target explicitly selects it for the dashboard.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              if (activeBudgets.isEmpty)
                _EmptyBudgetState(
                  onSetBudget: () => _showBudgetEditor(
                    budgets,
                    settings: settings,
                  ),
                )
              else
                ...activeBudgets.map((budget) {
                  return _BudgetTile(
                    budget: budget,
                    onEdit: () => _showBudgetEditor(
                      budgets,
                      settings: settings,
                      initialPeriod: budget.period,
                    ),
                    onDelete: () => _deleteBudget(budget, settings),
                  );
                }),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => _showBudgetEditor(
                  budgets,
                  settings: settings,
                ),
                icon: const Icon(Icons.add),
                label: const Text('Set or update a target'),
              ),
            ],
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

class _BudgetTile extends StatelessWidget {
  const _BudgetTile({
    required this.budget,
    required this.onEdit,
    required this.onDelete,
  });

  final Budget budget;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: const CircleAvatar(
          child: Icon(Icons.account_balance_wallet_outlined),
        ),
        title: Text(
          '${budget.period.label} - RM ${budget.amount.toStringAsFixed(2)}',
        ),
        subtitle: Text(
          '${_formatDate(budget.startDate)} - ${_formatDate(budget.endDate)}',
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') onEdit();
            if (value == 'delete') onDelete();
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'edit', child: Text('Edit')),
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}
