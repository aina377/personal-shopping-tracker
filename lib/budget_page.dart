import 'dart:async';

import 'package:flutter/material.dart';

import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'models/fixed_expense.dart';
import 'services/budget_alert_service.dart';
import 'services/budget_rules.dart';
import 'services/budget_service.dart';
import 'services/budget_summary.dart';
import 'services/expense_service.dart';
import 'services/fixed_expense_service.dart';
import 'widgets/budget_minimum_ui.dart';
import 'widgets/spending_status_info.dart';
import 'widgets/ui/ui.dart';

/// UCD015 Set Budget, UCD016 View Budget and UCD017 Update / Delete Budget.
///
/// The aurora hero shows the target the dashboard follows as a large ring;
/// under it the weekly and the monthly target each have a slot, filled with
/// the target's progress or with an invitation to add one.
class BudgetPage extends StatefulWidget {
  const BudgetPage({
    required this.studentId,
    this.budgetsStream,
    this.budgetSettingsStream,
    this.expensesStream,
    this.fixedExpensesStream,
    super.key,
  });

  final String studentId;

  /// Injected only by tests and previews; the app streams these from
  /// Firestore.
  final Stream<List<Budget>>? budgetsStream;
  final Stream<BudgetSettings?>? budgetSettingsStream;
  final Stream<List<Expense>>? expensesStream;

  /// The student's fixed expenses, which set the minimum of a budget. When a
  /// test or preview injects the budgets but not these, there are none.
  final Stream<List<FixedExpense>>? fixedExpensesStream;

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

  /// The latest fixed expenses, read when the budget editor opens.
  List<FixedExpense> _fixedExpenses = const <FixedExpense>[];
  StreamSubscription<List<FixedExpense>>? _fixedExpensesSubscription;

  @override
  void dispose() {
    _fixedExpensesSubscription?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final fixedStream =
        widget.fixedExpensesStream ??
        (widget.budgetsStream != null
            ? const Stream<List<FixedExpense>>.empty()
            : FixedExpenseService().watchStudentFixedExpenses(
                widget.studentId,
              ));
    _fixedExpensesSubscription = fixedStream.listen(
      (items) => _fixedExpenses = items,
      // Without them the editor simply shows no minimum.
      onError: (_) {},
    );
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
        return _ControllerOwner(
          controller: amountController,
          child: StatefulBuilder(
            builder: (context, setSheetState) {
              final periodRange = BudgetRange.forPeriod(selectedPeriod, now);
              final matchingBudget = _currentBudgetForPeriod(
                budgets,
                period: selectedPeriod,
                now: now,
                activeBudgetId: settings?.activeBudgetId,
              );
              final typed = double.tryParse(amountController.text.trim());
              final minimum = _minimumFor(
                selectedPeriod,
                budgets,
                settings: settings,
                now: now,
              );
              // Never an amount below the minimum: the first is the minimum.
              final suggestions = BudgetRules.suggestedAmounts(
                selectedPeriod,
                minimum,
              );

              return SingleChildScrollView(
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
                      SheetHeader(
                        icon: Icons.savings_rounded,
                        colors: AppColors.amber,
                        title: matchingBudget == null
                            ? 'Set a budget'
                            : 'Update budget',
                        subtitle:
                            'Your target applies to the current week or calendar '
                            'month.',
                      ),
                      const SizedBox(height: 22),
                      const GroupLabel('Budget period'),
                      const SizedBox(height: 8),
                      SlidingSegmented<BudgetPeriod>(
                        values: BudgetPeriod.values,
                        selected: selectedPeriod,
                        enabled: !saving,
                        labelOf: (period) => period.label,
                        iconOf: (period) => period == BudgetPeriod.weekly
                            ? Icons.view_week_rounded
                            : Icons.calendar_month_rounded,
                        onChanged: (period) {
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
                      if (minimum.applies) ...[
                        const SizedBox(height: 18),
                        BudgetMinimumNotice(
                          minimum: minimum,
                          periodName: selectedPeriod == BudgetPeriod.weekly
                              ? 'this week'
                              : '${_monthNames[now.month - 1]} ${now.year}',
                        ),
                      ],
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: amountController,
                        enabled: !saving,
                        autofocus: amountController.text.isEmpty,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setSheetState(() {}),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Budget amount (RM)',
                          prefixIcon: const Icon(
                            Icons.account_balance_wallet_outlined,
                          ),
                          prefixText: 'RM ',
                          fillColor: AppColors.surfaceAlt,
                        ),
                        validator: (value) {
                          final amount = double.tryParse(value?.trim() ?? '');
                          if (amount == null ||
                              !amount.isFinite ||
                              amount <= 0) {
                            return 'Enter a valid amount greater than RM 0';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      // Quick amounts: one tap fills the field.
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final amount in suggestions)
                            _AmountChip(
                              amount: amount,
                              isMinimum:
                                  minimum.applies &&
                                  amount == suggestions.first,
                              selected: typed == amount,
                              onTap: saving
                                  ? null
                                  : () => setSheetState(
                                      () => amountController.text = amount
                                          .toStringAsFixed(2),
                                    ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft.withValues(
                            alpha: AppColors.isDark ? 0.55 : 0.8,
                          ),
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.date_range_rounded,
                              size: 18,
                              color: AppColors.primaryDeep,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Covers ${_formatDate(periodRange.start)} - '
                                '${_formatDate(periodRange.end)}',
                                style: TextStyle(
                                  color: AppColors.inkSoft,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      GradientButton(
                        label: saving ? 'Saving...' : 'Save budget',
                        icon: Icons.check_circle_rounded,
                        busy: saving,
                        onPressed: () async {
                          if (!formKey.currentState!.validate()) return;
                          var amount = double.parse(
                            amountController.text.trim(),
                          );

                          // A budget lower than the minimum is not saved: the
                          // student uses the minimum or changes the amount.
                          if (minimum.applies && amount < minimum.amount) {
                            final useMinimum = await showBudgetTooLowDialog(
                              context,
                              minimum: minimum,
                              entered: amount,
                            );
                            if (!useMinimum) return;
                            amount = minimum.amount;
                            amountController.text = amount.toStringAsFixed(2);
                          }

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
                              amount: amount,
                              period: selectedPeriod,
                              existingBudget: activeBudget,
                            );
                            if (context.mounted) Navigator.pop(context);

                            // UCD019: a lower budget can put the student in
                            // Warning or Exceeded at once. The budget is
                            // saved, so a failed alert is not a failed save.
                            unawaited(
                              _alertAfter(
                                AlertCause.budgetSaved(
                                  period: selectedPeriod,
                                  amount: amount,
                                  isNew: activeBudget == null,
                                ),
                              ),
                            );

                            // A higher weekly budget can leave the monthly one
                            // too low, so it is checked once this one is saved.
                            if (selectedPeriod == BudgetPeriod.weekly &&
                                mounted) {
                              unawaited(
                                offerBudgetRaiseIfNeeded(
                                  this.context,
                                  studentId: widget.studentId,
                                  message:
                                      'Your monthly budget must cover your '
                                      'weekly budget for every week of the '
                                      'month. Raise it to:',
                                ),
                              );
                            }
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
          ),
        );
      },
    );
  }

  /// The least a [period] budget can be this week or month, from the fixed
  /// expenses and, for a monthly budget, this week's weekly budget.
  BudgetMinimum _minimumFor(
    BudgetPeriod period,
    List<Budget> budgets, {
    required BudgetSettings? settings,
    required DateTime now,
  }) {
    if (period == BudgetPeriod.weekly) {
      return BudgetRules.weeklyMinimum(fixedExpenses: _fixedExpenses, now: now);
    }

    return BudgetRules.monthlyMinimum(
      fixedExpenses: _fixedExpenses,
      now: now,
      weeklyBudget: _currentBudgetForPeriod(
        budgets,
        period: BudgetPeriod.weekly,
        now: now,
        activeBudgetId: settings?.activeBudgetId,
      )?.amount,
    );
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
      builder: (context) => AppDialog(
        icon: Icons.delete_outline_rounded,
        danger: true,
        title: 'Delete budget?',
        message:
            'This removes the ${budget.period.label.toLowerCase()} target for '
            'its current period. Expenses are not deleted.',
        confirmLabel: 'Delete',
        onConfirm: () => Navigator.pop(context, true),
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

  late final BudgetAlertService _alertService = BudgetAlertService();

  /// Raises the budget alert after a budget change. Never throws: the change
  /// itself already succeeded.
  Future<void> _alertAfter(AlertCause cause) async {
    try {
      await _alertService.evaluate(studentId: widget.studentId, cause: cause);
    } catch (_) {
      // The alerts catch up the next time an expense is saved.
    }
  }

  Future<void> _showOnDashboard(Budget budget) async {
    try {
      await _budgetService.setActiveBudget(budget);
      // Another budget can be in a different status, so the alert is checked.
      unawaited(_alertAfter(AlertCause.activeBudgetChanged(budget.period)));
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

  Widget _page({
    Widget? hero,
    Widget? trailing,
    required List<Widget> slivers,
  }) {
    return AuroraScrollPage(
      title: 'Budget',
      overline: 'Targets',
      trailing: trailing,
      hero: hero,
      slivers: slivers,
    );
  }

  Widget _message(Widget child) => _page(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Center(child: child),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Budget>>(
      stream: _budgetsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _message(
            _LoadError('Unable to load budgets.\n\n${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) {
          return _message(const CircularProgressIndicator());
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
              return _message(
                _LoadError(
                  'Unable to load the active budget selection.\n\n'
                  '${settingsSnapshot.error}',
                ),
              );
            }
            if (settingsSnapshot.connectionState == ConnectionState.waiting) {
              return _message(const CircularProgressIndicator());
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
                BudgetSummary? summaryOf(Budget budget) => expenses == null
                    ? null
                    : BudgetSummary.of(budget, expenses);
                void openEditor([BudgetPeriod? period]) => _showBudgetEditor(
                  budgets,
                  settings: settings,
                  initialPeriod:
                      period ?? selectedBudget?.period ?? BudgetPeriod.monthly,
                );

                final slots = <Widget>[];
                for (final period in BudgetPeriod.values) {
                  final targets = activeBudgets
                      .where((budget) => budget.period == period)
                      .toList();
                  if (targets.isEmpty) {
                    slots.add(
                      _AddTargetCard(
                        period: period,
                        onTap: () => openEditor(period),
                      ),
                    );
                  }
                  for (final budget in targets) {
                    slots.add(
                      _TargetCard(
                        budget: budget,
                        summary: summaryOf(budget),
                        loadFailed: expenseSnapshot.hasError,
                        now: now,
                        isOnDashboard: budget.id == selectedBudget?.id,
                        onShowOnDashboard: () => _showOnDashboard(budget),
                        onEdit: () => openEditor(budget.period),
                        onDelete: () => _deleteBudget(budget, settings),
                      ),
                    );
                  }
                }

                return _page(
                  trailing: GlassIconButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Set or update a target',
                    size: 42,
                    onPressed: openEditor,
                  ),
                  hero: FadeSlideIn(
                    delay: const Duration(milliseconds: 60),
                    child: _BudgetHero(
                      budget: selectedBudget,
                      summary: selectedBudget == null
                          ? null
                          : summaryOf(selectedBudget),
                      loadFailed: expenseSnapshot.hasError,
                      now: now,
                      onSetBudget: openEditor,
                    ),
                  ),
                  slivers: [
                    SliverList.list(
                      children: [
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 120),
                          child: GroupLabel(
                            'Your targets',
                            trailing: Text(
                              '${activeBudgets.length} of 2 set',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 140),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              'Keep a weekly and a monthly target. The one '
                              'marked "On dashboard" is shown on your home '
                              'screen; saving a target also selects it.',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        for (var index = 0; index < slots.length; index++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: FadeSlideIn(
                              delay: Duration(milliseconds: 180 + index * 80),
                              child: slots[index],
                            ),
                          ),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 360),
                          child: const _StatusGuideCard(),
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      title: 'Something went wrong',
      message: message,
      colors: AppColors.rose,
    );
  }
}

// --------------------------------------------------------------------- hero

/// The target the dashboard follows, as a large glowing ring with its key
/// figures; or an invitation to set one.
class _BudgetHero extends StatelessWidget {
  const _BudgetHero({
    required this.budget,
    required this.summary,
    required this.loadFailed,
    required this.now,
    required this.onSetBudget,
  });

  final Budget? budget;
  final BudgetSummary? summary;
  final bool loadFailed;
  final DateTime now;
  final VoidCallback onSetBudget;

  @override
  Widget build(BuildContext context) {
    final budget = this.budget;
    if (budget == null) {
      return GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                GradientIconTile(
                  icon: Icons.savings_rounded,
                  colors: [AppColors.spark, AppColors.lilac],
                  size: 46,
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'No budget yet',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Set a weekly or monthly target and this ring will show how much '
              'of it you have used.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 13.5,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),
            HeroPillButton(label: 'Set budget', onPressed: onSetBudget),
          ],
        ),
      );
    }

    final summary = this.summary;
    final status = summary?.status;
    const ringSize = 176.0;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.dashboard_rounded,
                size: 13,
                color: AppColors.spark,
              ),
              const SizedBox(width: 6),
              Text(
                '${budget.period.label} budget · on dashboard'.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        // Tilts towards the finger while touched.
        TiltOnTouch(
          borderRadius: BorderRadius.circular(ringSize / 2),
          child: BudgetRing(
            progress: summary?.progress ?? 0,
            size: ringSize,
            strokeWidth: 15,
            colors: status == null
                ? const [AppColors.lilac, AppColors.spark]
                : spendingStatusHeroGradient(status),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  summary == null ? '--' : '${summary.roundedPercentUsed}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                  ),
                ),
                Text(
                  'used',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (summary == null)
          Text(
            loadFailed
                ? 'Unable to load your spending for this period.'
                : 'Loading your spending...',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontWeight: FontWeight.w600,
            ),
          )
        else ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: formatRinggit(summary.totalSpent),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(
                  text: ' spent of ${formatRinggit(budget.amount)}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              StatusPill(
                label: summary.status.label,
                color: spendingStatusColor(summary.status),
                icon: spendingStatusIcon(summary.status),
                solid: true,
                dense: true,
              ),
              SizedBox(
                width: 34,
                height: 34,
                child: IconButton(
                  tooltip: 'What does this status mean?',
                  padding: EdgeInsets.zero,
                  onPressed: () => showSpendingStatusInfo(context),
                  icon: Icon(
                    Icons.info_outline_rounded,
                    size: 19,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        GlassFactStrip(
          facts: [
            GlassFact(
              icon: summary != null && summary.isOverBudget
                  ? Icons.trending_up_rounded
                  : Icons.account_balance_wallet_rounded,
              label: summary != null && summary.isOverBudget
                  ? 'Over budget'
                  : 'Left to spend',
              value: summary == null
                  ? '--'
                  : formatRinggit(summary.remaining.abs()),
            ),
            GlassFact(
              icon: Icons.hourglass_bottom_rounded,
              label: 'This period',
              value: budgetDaysLeftLabel(budget, now),
            ),
            GlassFact(
              icon: Icons.date_range_rounded,
              label: budget.period.label,
              value: _formatShortRange(budget.startDate, budget.endDate),
            ),
          ],
        ),
      ],
    );
  }
}

// --------------------------------------------------------------------- body

/// UCD016 View Budget for one current target: progress, status, spent and
/// left, percentage used and days left in the period. The target the dashboard
/// follows says so; any other offers "Show on dashboard", so the student
/// chooses which one the dashboard displays.
class _TargetCard extends StatelessWidget {
  const _TargetCard({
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
    final weekly = budget.period == BudgetPeriod.weekly;

    return SoftCard(
      padding: const EdgeInsets.all(16),
      borderColor: isOnDashboard
          ? AppColors.primary.withValues(alpha: 0.55)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      style: TextStyle(
                        color: AppColors.ink,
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
              _RoundAction(
                icon: Icons.edit_rounded,
                tooltip: 'Edit ${budget.period.label.toLowerCase()} budget',
                onTap: onEdit,
              ),
              const SizedBox(width: 8),
              _RoundAction(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Delete ${budget.period.label.toLowerCase()} budget',
                onTap: onDelete,
                danger: true,
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (summary == null)
            Text(
              loadFailed
                  ? 'Unable to load your spending for this period.'
                  : 'Loading your spending...',
              style: TextStyle(color: AppColors.muted),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: formatRinggit(summary.totalSpent),
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                          ),
                        ),
                        TextSpan(
                          text: '  of ${formatRinggit(budget.amount)}',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${summary.roundedPercentUsed}%',
                      style: TextStyle(
                        color: summary.statusColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      summary.isOverBudget
                          ? '${formatRinggit(-summary.remaining)} over'
                          : '${formatRinggit(summary.remaining)} left',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            GradientProgressBar(
              value: summary.progress,
              height: 10,
              colors: spendingStatusGradient(summary.status),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                StatusPill(
                  label: summary.status.label,
                  color: summary.statusColor,
                  icon: spendingStatusIcon(summary.status),
                  dense: true,
                ),
                const Spacer(),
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
          const SizedBox(height: 14),
          if (isOnDashboard)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primarySoft.withValues(
                  alpha: AppColors.isDark ? 0.6 : 0.9,
                ),
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: AppColors.primaryDeep,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'On dashboard',
                    style: TextStyle(
                      color: AppColors.primaryDeep,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'shown on your home screen',
                      style: TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: onShowOnDashboard,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
              ),
              icon: const Icon(Icons.dashboard_customize_rounded, size: 18),
              label: const Text('Show on dashboard'),
            ),
        ],
      ),
    );
  }
}

/// A small round button on a target card.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.dangerText : AppColors.primaryDeep;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        scale: 0.9,
        child: Material(
          color: danger
              ? AppColors.dangerSoft
              : AppColors.primarySoft.withValues(
                  alpha: AppColors.isDark ? 0.7 : 1,
                ),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(icon, size: 18, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// An empty slot for the weekly or the monthly target, drawn with a dashed
/// outline.
class _AddTargetCard extends StatelessWidget {
  const _AddTargetCard({required this.period, required this.onTap});

  final BudgetPeriod period;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final weekly = period == BudgetPeriod.weekly;
    final radius = BorderRadius.circular(AppRadii.lg);

    return Semantics(
      button: true,
      label: 'Add a ${period.label.toLowerCase()} target',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        child: DashedOutline(
          child: Material(
            color: AppColors.primaryTint.withValues(
              alpha: AppColors.isDark ? 0.6 : 1,
            ),
            borderRadius: radius,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.primarySoft,
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: AppColors.primaryDeep,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add a ${period.label.toLowerCase()} target',
                            style: TextStyle(
                              color: AppColors.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            weekly
                                ? 'Track your spending week by week.'
                                : 'Track your spending across the month.',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.primaryDeep,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Explains Safe, Warning and Exceeded.
class _StatusGuideCard extends StatelessWidget {
  const _StatusGuideCard();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: () => showSpendingStatusInfo(context),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          const GradientIconTile(
            icon: Icons.lightbulb_rounded,
            colors: AppColors.amber,
            size: 40,
            glow: false,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How statuses work',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'What Safe, Warning and Exceeded mean',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

/// A suggested amount in the budget form.
class _AmountChip extends StatelessWidget {
  const _AmountChip({
    required this.amount,
    required this.selected,
    required this.onTap,
    this.isMinimum = false,
  });

  final double amount;

  /// The lowest amount the budget may be, marked "min".
  final bool isMinimum;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.94,
      enabled: onTap != null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          gradient: selected ? AppGradients.primary : null,
          color: selected ? null : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.border,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(30),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(
                'RM ${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)}'
                '${isMinimum ? ' (min)' : ''}',
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.inkSoft,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _months = [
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

/// "1 Nov - 30 Nov 2026", or with both years when the period crosses one.
String _formatRange(DateTime start, DateTime end) {
  String day(DateTime date) => '${date.day} ${_months[date.month - 1]}';
  return start.year == end.year
      ? '${day(start)} - ${day(end)} ${end.year}'
      : '${day(start)} ${start.year} - ${day(end)} ${end.year}';
}

/// "1-30 Nov" or "28 Nov-4 Dec", for the hero strip.
String _formatShortRange(DateTime start, DateTime end) {
  if (start.month == end.month && start.year == end.year) {
    return '${start.day}-${end.day} ${_months[end.month - 1]}';
  }
  return '${start.day} ${_months[start.month - 1]}-'
      '${end.day} ${_months[end.month - 1]}';
}

String _formatDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}

/// Disposes [controller] only when the sheet leaves the screen. The future of
/// showModalBottomSheet completes while the sheet is still sliding away, so
/// disposing there crashes the text field that is still using it.
class _ControllerOwner extends StatefulWidget {
  const _ControllerOwner({required this.controller, required this.child});

  final TextEditingController controller;
  final Widget child;

  @override
  State<_ControllerOwner> createState() => _ControllerOwnerState();
}

class _ControllerOwnerState extends State<_ControllerOwner> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
