import 'package:flutter/material.dart';

import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
import 'services/budget_summary.dart';
import 'services/expense_service.dart';
import 'widgets/spending_status_info.dart';
import 'widgets/ui/ui.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({
    required this.studentId,
    this.budgetsStream,
    this.budgetSettingsStream,
    this.expensesStream,
    super.key,
  });

  final String studentId;

  /// Injected only by tests and previews; the app streams these from
  /// Firestore.
  final Stream<List<Budget>>? budgetsStream;
  final Stream<BudgetSettings?>? budgetSettingsStream;
  final Stream<List<Expense>>? expensesStream;

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final BudgetService _budgetService = BudgetService();
  late final ExpenseService _expenseService = ExpenseService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;

  /// UCD016 View Budget needs the spending in the period, loaded the same way
  /// as the dashboard.
  late final Stream<List<Expense>> _expensesStream;

  @override
  void initState() {
    super.initState();
    _expensesStream =
        widget.expensesStream ??
        _expenseService.watchStudentExpenses(widget.studentId);
    _budgetsStream =
        widget.budgetsStream ??
        _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream =
        widget.budgetSettingsStream ??
        _budgetService.watchStudentBudgetSettings(widget.studentId);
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
                0,
                24,
                24 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const GradientIconTile(
                          icon: Icons.savings_rounded,
                          colors: AppColors.amber,
                          size: 48,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                matchingBudget == null
                                    ? 'Set a budget'
                                    : 'Update budget',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Your target applies to the current week or '
                                'calendar month.',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Budget period',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<BudgetPeriod>(
                      segments: [
                        for (final period in BudgetPeriod.values)
                          ButtonSegment<BudgetPeriod>(
                            value: period,
                            label: Text(period.label),
                            icon: Icon(
                              period == BudgetPeriod.weekly
                                  ? Icons.view_week_rounded
                                  : Icons.calendar_month_rounded,
                            ),
                          ),
                      ],
                      selected: {selectedPeriod},
                      showSelectedIcon: false,
                      onSelectionChanged: saving
                          ? null
                          : (selection) {
                              final period = selection.first;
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
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: amountController,
                      enabled: !saving,
                      autofocus: amountController.text.isEmpty,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Budget amount (RM)',
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                        prefixText: 'RM ',
                        fillColor: AppColors.surfaceAlt,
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
                    Row(
                      children: [
                        Icon(
                          Icons.date_range_rounded,
                          size: 16,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${_formatDate(periodRange.start)} - ${_formatDate(periodRange.end)}',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    GradientButton(
                      label: saving ? 'Saving...' : 'Save budget',
                      icon: Icons.check_circle_rounded,
                      busy: saving,
                      onPressed: () async {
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
                            amount: double.parse(amountController.text.trim()),
                            period: selectedPeriod,
                            existingBudget: activeBudget,
                          );
                          if (context.mounted) Navigator.pop(context);
                        } catch (error) {
                          if (!context.mounted) return;
                          showAppMessage(
                            context,
                            'Unable to save budget.\n$error',
                            isError: true,
                          );
                          setSheetState(() => saving = false);
                        }
                      },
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
        .where((budget) => budget.period == period && budget.isActiveOn(now))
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
        icon: const GradientIconTile(
          icon: Icons.delete_outline_rounded,
          colors: AppColors.rose,
          size: 56,
          circle: true,
        ),
        title: const Text('Delete budget?'),
        content: Text(
          'This removes the ${budget.period.label.toLowerCase()} target for its current period. Expenses are not deleted.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              minimumSize: const Size(96, 46),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !mounted) return;

    try {
      await _budgetService.deleteBudget(budget, settings: settings);
      if (!mounted) return;
      showAppMessage(context, 'Budget deleted.');
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        'Unable to delete budget.\n$error',
        isError: true,
      );
    }
  }

  Future<void> _showOnDashboard(Budget budget) async {
    try {
      await _budgetService.setActiveBudget(budget);
      if (!mounted) return;
      showAppMessage(
        context,
        'The dashboard now shows your ${budget.period.label.toLowerCase()} budget.',
      );
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        'Unable to change the dashboard budget.\n$error',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const AppPageTitle('Budget', overline: 'Targets')),
      body: StreamBuilder<List<Budget>>(
        stream: _budgetsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError('Unable to load budgets.\n\n${snapshot.error}');
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final budgets = snapshot.data!;
          final now = DateTime.now();
          final activeBudgets = budgets
              .where((budget) => budget.isActiveOn(now))
              .toList();

          return StreamBuilder<BudgetSettings?>(
            stream: _budgetSettingsStream,
            builder: (context, settingsSnapshot) {
              if (settingsSnapshot.hasError) {
                return _LoadError(
                  'Unable to load the active budget selection.\n\n${settingsSnapshot.error}',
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
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      const FadeSlideIn(
                        child: SectionHeader(
                          'Current targets',
                          subtitle:
                              'You can keep a weekly and a monthly target. '
                              'Choose which one the dashboard shows with '
                              '"Show on dashboard". Saving a target also '
                              'selects it.',
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (activeBudgets.isEmpty)
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 80),
                          child: _EmptyBudgetState(
                            onSetBudget: () =>
                                _showBudgetEditor(budgets, settings: settings),
                          ),
                        )
                      else
                        for (
                          var index = 0;
                          index < activeBudgets.length;
                          index++
                        )
                          FadeSlideIn(
                            delay: Duration(milliseconds: 80 + index * 90),
                            child: _BudgetCard(
                              budget: activeBudgets[index],
                              summary: expenses == null
                                  ? null
                                  : BudgetSummary.of(
                                      activeBudgets[index],
                                      expenses,
                                    ),
                              loadFailed: expenseSnapshot.hasError,
                              now: now,
                              isOnDashboard:
                                  activeBudgets[index].id == selectedBudget?.id,
                              onShowOnDashboard: () =>
                                  _showOnDashboard(activeBudgets[index]),
                              onEdit: () => _showBudgetEditor(
                                budgets,
                                settings: settings,
                                initialPeriod: activeBudgets[index].period,
                              ),
                              onDelete: () =>
                                  _deleteBudget(activeBudgets[index], settings),
                            ),
                          ),
                      const SizedBox(height: 8),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 260),
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _showBudgetEditor(budgets, settings: settings),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                          ),
                          icon: const Icon(Icons.add_circle_outline_rounded),
                          label: const Text('Set or update a target'),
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

class _LoadError extends StatelessWidget {
  const _LoadError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Something went wrong',
          message: message,
          colors: AppColors.rose,
        ),
      ),
    );
  }
}

class _EmptyBudgetState extends StatelessWidget {
  const _EmptyBudgetState({required this.onSetBudget});

  final VoidCallback onSetBudget;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: EdgeInsets.zero,
      child: EmptyState(
        icon: Icons.savings_rounded,
        colors: AppColors.amber,
        title: 'No current budget target',
        message: 'Set a weekly or monthly target to monitor your spending.',
        compact: true,
        action: FilledButton.icon(
          onPressed: onSetBudget,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Set budget'),
        ),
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
    final color = summary?.statusColor ?? AppColors.muted;
    final weekly = budget.period == BudgetPeriod.weekly;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 6, 18),
        borderColor: isOnDashboard
            ? color.withValues(alpha: 0.4)
            : AppColors.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GradientIconTile(
                  icon: weekly
                      ? Icons.view_week_rounded
                      : Icons.calendar_month_rounded,
                  colors: weekly ? AppColors.sky : AppColors.violet,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${budget.period.label} budget',
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatRange(budget.startDate, budget.endDate),
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isOnDashboard)
                  StatusPill(
                    label: 'On dashboard',
                    color: AppColors.primaryDeep,
                    icon: Icons.check_circle_rounded,
                    dense: true,
                  ),
                _BudgetMenu(onEdit: onEdit, onDelete: onDelete),
              ],
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Target',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              formatRinggit(budget.amount),
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.hourglass_bottom_rounded,
                                  size: 14,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  budgetDaysLeftLabel(budget, now),
                                  style: TextStyle(
                                    color: AppColors.inkSoft,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (summary != null)
                        BudgetRing(
                          // Clamped at 100%; the label shows the real figure.
                          progress: summary.progress,
                          size: 92,
                          strokeWidth: 9,
                          colors: spendingStatusGradient(summary.status),
                          trackColor: color.withValues(alpha: 0.12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${summary.roundedPercentUsed}%',
                                style: TextStyle(
                                  color: color,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              Text(
                                'used',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (summary == null)
                    Text(
                      loadFailed
                          ? 'Unable to load your spending for this period.'
                          : 'Loading your spending...',
                      style: TextStyle(color: AppColors.muted),
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(
                          child: _MiniStat(
                            label: 'Spent',
                            value: formatRinggit(summary.totalSpent),
                            icon: Icons.shopping_bag_rounded,
                            color: AppColors.inkSoft,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MiniStat(
                            label: summary.isOverBudget ? 'Over' : 'Left',
                            value: summary.isOverBudget
                                ? formatRinggit(-summary.remaining)
                                : formatRinggit(summary.remaining),
                            icon: summary.isOverBudget
                                ? Icons.trending_up_rounded
                                : Icons.savings_rounded,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        StatusPill(
                          label: summary.status.label,
                          color: color,
                          icon: spendingStatusIcon(summary.status),
                        ),
                        IconButton(
                          tooltip: 'What does this status mean?',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => showSpendingStatusInfo(context),
                          icon: Icon(
                            Icons.info_outline_rounded,
                            size: 20,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (!isOnDashboard) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: onShowOnDashboard,
                      icon: const Icon(
                        Icons.dashboard_customize_rounded,
                        size: 18,
                      ),
                      label: const Text('Show on dashboard'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadii.sm + 2),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color == AppColors.inkSoft ? AppColors.ink : color,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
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
      tooltip: 'Budget actions',
      icon: Icon(Icons.more_vert_rounded, color: AppColors.muted),
      onSelected: (value) {
        if (value == 'edit') onEdit();
        if (value == 'delete') onDelete();
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              Icon(Icons.edit_rounded, size: 20, color: AppColors.primaryDeep),
              SizedBox(width: 12),
              Text('Edit'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: AppColors.danger,
              ),
              SizedBox(width: 12),
              Text('Delete', style: TextStyle(color: AppColors.danger)),
            ],
          ),
        ),
      ],
    );
  }
}

/// "1 Nov - 30 Nov 2026", or with both years when the period crosses one.
String _formatRange(DateTime start, DateTime end) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String day(DateTime date) => '${date.day} ${months[date.month - 1]}';
  return start.year == end.year
      ? '${day(start)} - ${day(end)} ${end.year}'
      : '${day(start)} ${start.year} - ${day(end)} ${end.year}';
}

String _formatDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}
