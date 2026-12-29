import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'expense_detail_page.dart';
import 'legal/terms_of_use.dart';
import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
import 'services/budget_summary.dart';
import 'services/expense_service.dart';
import 'services/report_export_service.dart';
import 'services/spending_report.dart';
import 'widgets/ui/ui.dart';

/// Categorical hues in fixed order, checked for colour-vision deficiency
/// against the white card surface. The first seven categories by spending
/// take these in order; any further categories share the neutral "Other"
/// grey, so a hue is never generated or reused. The legend names every slice,
/// so a category is never read from colour alone.
const List<Color> _categoryColors = <Color>[
  Color(0xFF6250D6),
  Color(0xFFEB6834),
  Color(0xFF0E9FC0),
  Color(0xFFEDA100),
  Color(0xFFE87BA4),
  Color(0xFF2A78D6),
  Color(0xFFB4469A),
];
const Color _otherCategoryColor = Color(0xFF9AA0B5);

Color _colorForRank(int rank) =>
    rank < _categoryColors.length ? _categoryColors[rank] : _otherCategoryColor;

/// UCD024 View Reports.
///
/// Opens on the current budget period, or the current month when no budget is
/// set, and lets the student switch between weekly and monthly, step back to
/// an earlier period, tap a category to see the expenses behind it, and
/// export the period as a PDF or an Excel file.
class ReportsPage extends StatefulWidget {
  const ReportsPage({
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
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final BudgetService _budgetService = BudgetService();
  late final ExpenseService _expenseService = ExpenseService();
  final ReportExportService _exportService = const ReportExportService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;
  late final Stream<List<Expense>> _expensesStream;

  /// Null means "follow the active budget", which is the default view.
  BudgetPeriod? _selectedPeriod;

  /// How many periods back from today. 0 is the current period; the future is
  /// never shown because nothing can be recorded there yet.
  int _offset = 0;

  /// Lets a tap on a month name on the chart scroll back up to the report.
  final ScrollController _scroll = ScrollController();

  /// The calendar year shown on the month-by-month chart. Null is this year.
  int? _chartYear;

  /// The report on screen, kept for the export action in the app bar.
  SpendingReport? _currentReport;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _budgetsStream =
        widget.budgetsStream ??
        _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream =
        widget.budgetSettingsStream ??
        _budgetService.watchStudentBudgetSettings(widget.studentId);
    _expensesStream =
        widget.expensesStream ??
        _expenseService.watchStudentExpenses(widget.studentId);
  }

  void _changePeriod(BudgetPeriod period) {
    setState(() {
      _selectedPeriod = period;
      // Periods are different lengths, so an offset from the old period would
      // land somewhere meaningless.
      _offset = 0;
    });
  }

  /// Opens the monthly report of [month] in [year] and scrolls up to it.
  void _openMonth(int year, int month) {
    final now = DateTime.now();
    setState(() {
      _selectedPeriod = BudgetPeriod.monthly;
      _offset = -((now.year * 12 + now.month) - (year * 12 + month));
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _export(ReportExportFormat format) async {
    final report = _currentReport;
    if (report == null || _exporting) return;

    setState(() => _exporting = true);
    try {
      await _exportService.exportAndShare(report, format);
    } on ReportExportException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Unable to share the report. Please try again.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    showAppMessage(context, message, isError: true);
  }

  void _showCategoryExpenses({
    required String categoryName,
    required List<Expense> expenses,
    required Color color,
  }) {
    final categoryExpenses =
        expenses
            .where((expense) => expense.categoryName == categoryName)
            .toList()
          ..sort(Expense.compareNewestFirst);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            SheetHeader(
              icon: Icons.donut_small_rounded,
              colors: [color.withValues(alpha: 0.75), color],
              title: categoryName,
              subtitle:
                  '${categoryExpenses.length} '
                  '${categoryExpenses.length == 1 ? 'expense' : 'expenses'}'
                  '  ·  RM '
                  '${Expense.totalOf(categoryExpenses).toStringAsFixed(2)}',
            ),
            const SizedBox(height: 14),
            for (final expense in categoryExpenses)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shadow: const [],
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
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          expense.source == ExpenseSource.receipt
                              ? Icons.receipt_long_rounded
                              : Icons.shopping_bag_rounded,
                          color: color,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              expense.itemName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatExpenseDateTime(expense)}'
                              '${expense.quantity > 1 ? ' - x${expense.quantity}' : ''}',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'RM ${expense.totalAmount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _exportButton() {
    if (_exporting) {
      return Container(
        width: 42,
        height: 42,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: const CircularProgressIndicator(
          strokeWidth: 2,
          color: Colors.white,
        ),
      );
    }

    return PopupMenuButton<ReportExportFormat>(
      tooltip: 'Export report',
      offset: const Offset(0, 52),
      onSelected: _export,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: ReportExportFormat.pdf,
          child: ListTile(
            leading: const Icon(
              Icons.picture_as_pdf_rounded,
              color: Color(0xFFE11D48),
            ),
            title: const Text('Export as PDF'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: ReportExportFormat.excel,
          child: ListTile(
            leading: Icon(
              Icons.table_chart_rounded,
              color: AppColors.successText,
            ),
            title: const Text('Export as Excel (.xlsx)'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
      child: const GlassIconButton(
        icon: Icons.ios_share_rounded,
        size: 42,
        onPressed: null,
      ),
    );
  }

  Widget _page({Widget? hero, required List<Widget> slivers}) {
    return PrimaryScrollController(
      controller: _scroll,
      child: AuroraScrollPage(
        title: 'Reports',
        overline: 'Insights',
        trailing: _exportButton(),
        hero: hero,
        slivers: slivers,
      ),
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
      builder: (context, budgetSnapshot) {
        if (budgetSnapshot.hasError) return _message(const _ReportError());
        if (!budgetSnapshot.hasData) {
          return _message(const CircularProgressIndicator());
        }

        return StreamBuilder<BudgetSettings?>(
          stream: _budgetSettingsStream,
          builder: (context, settingsSnapshot) {
            if (settingsSnapshot.hasError) {
              return _message(const _ReportError());
            }
            if (settingsSnapshot.connectionState == ConnectionState.waiting) {
              return _message(const CircularProgressIndicator());
            }

            final budget = Budget.activeBudgetFor(
              budgetSnapshot.data!,
              DateTime.now(),
              activeBudgetId: settingsSnapshot.data?.activeBudgetId,
            );
            final period =
                _selectedPeriod ?? budget?.period ?? BudgetPeriod.monthly;
            final range = BudgetRange.forPeriodOffset(period, _offset);

            // Each report is compared with the budget of its own period, so
            // weekly and monthly both show without switching the dashboard.
            final budgetForRange = Budget.budgetForRange(
              budgetSnapshot.data!,
              period,
              range,
              activeBudgetId: settingsSnapshot.data?.activeBudgetId,
            );

            return StreamBuilder<List<Expense>>(
              stream: _expensesStream,
              builder: (context, expenseSnapshot) {
                if (expenseSnapshot.hasError) {
                  return _message(const _ReportError());
                }
                if (!expenseSnapshot.hasData) {
                  return _message(const CircularProgressIndicator());
                }

                final report = SpendingReport.build(
                  period: period,
                  range: range,
                  allExpenses: expenseSnapshot.data!,
                  budgetAmount: budgetForRange?.amount,
                );
                _currentReport = report;

                return _buildReport(
                  report,
                  expenseSnapshot.data!,
                  budgetSnapshot.data!,
                  settingsSnapshot.data?.activeBudgetId,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildReport(
    SpendingReport report,
    List<Expense> allExpenses,
    List<Budget> budgets,
    String? activeBudgetId,
  ) {
    final periodNoun = report.period == BudgetPeriod.weekly ? 'week' : 'month';
    final highest = report.highestCategory;

    return _page(
      hero: _ReportHero(
        report: report,
        periodLabel:
            '${formatExpenseDate(report.range.start)} - '
            '${formatExpenseDate(report.range.end)}',
        periodSubtitle: _offset == 0
            ? 'This $periodNoun'
            : _offset == -1
            ? 'Last $periodNoun'
            : '${-_offset} ${periodNoun}s ago',
        onPeriodChanged: _changePeriod,
        onPrevious: () => setState(() => _offset -= 1),
        onNext: _offset >= 0 ? null : () => setState(() => _offset += 1),
        onToday: _offset == 0 ? null : () => setState(() => _offset = 0),
      ),
      slivers: [
        SliverList.list(
          children: [
            const FadeSlideIn(
              delay: Duration(milliseconds: 60),
              child: RecordingReminder(),
            ),
            const SizedBox(height: 14),
            FadeSlideIn(
              delay: const Duration(milliseconds: 80),
              child: Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      icon: Icons.receipt_long_rounded,
                      colors: AppColors.violet,
                      label: 'Expenses',
                      value: '${report.numberOfExpenses}',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatTile(
                      icon: Icons.functions_rounded,
                      colors: AppColors.sky,
                      label: 'Average per expense',
                      value:
                          'RM ${report.averagePerExpense.toStringAsFixed(2)}',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              delay: const Duration(milliseconds: 140),
              child: _TopCategoryCard(
                name: highest?.categoryName,
                total: highest?.total,
                share: highest == null || report.total <= 0
                    ? 0
                    : highest.total / report.total,
              ),
            ),
            const SizedBox(height: 30),
            SectionHeader(
              report.period == BudgetPeriod.weekly
                  ? 'Spending by day'
                  : 'Spending by week',
              subtitle: report.period == BudgetPeriod.weekly
                  ? 'Monday to Sunday. Tap a bar for the amount.'
                  : 'W1 is the 1st to the 7th, W2 the 8th to the 14th, and '
                        'so on. Tap a bar for the amount.',
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              delay: const Duration(milliseconds: 200),
              child: _ChartCard(
                child: report.isEmpty
                    ? const _NoReportData()
                    : _TrendChart(buckets: report.buckets, total: report.total),
              ),
            ),
            const SizedBox(height: 30),
            const SectionHeader(
              'Spending by month',
              subtitle:
                  'Tap a bar for the amount. Tap a month name to open its '
                  'report.',
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              delay: const Duration(milliseconds: 230),
              child: _MonthChartCard(
                year: _chartYear ?? DateTime.now().year,
                buckets: monthlyBuckets(
                  year: _chartYear ?? DateTime.now().year,
                  expenses: allExpenses,
                  budgets: budgets,
                  activeBudgetId: activeBudgetId,
                ),
                onOpenMonth: (month) =>
                    _openMonth(_chartYear ?? DateTime.now().year, month),
                onPreviousYear: () => setState(
                  () => _chartYear = (_chartYear ?? DateTime.now().year) - 1,
                ),
                onNextYear:
                    (_chartYear ?? DateTime.now().year) >= DateTime.now().year
                    ? null
                    : () => setState(
                        () => _chartYear =
                            (_chartYear ?? DateTime.now().year) + 1,
                      ),
              ),
            ),
            const SizedBox(height: 30),
            SectionHeader(
              'Spending by category',
              subtitle: report.isEmpty
                  ? null
                  : 'Tap a slice to focus on it, or a row to see its '
                        'expenses.',
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              delay: const Duration(milliseconds: 260),
              child: _ChartCard(
                child: report.isEmpty
                    ? const _NoReportData()
                    : _CategoryBreakdown(
                        // A new period starts with no slice focused.
                        key: ValueKey(report.range.start),
                        report: report,
                        onCategoryTap: (category, color) =>
                            _showCategoryExpenses(
                              categoryName: category,
                              expenses: report.expenses,
                              color: color,
                            ),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// --------------------------------------------------------------------- hero

/// Weekly or monthly, the period being shown, and its total against the
/// budget, all on the aurora.
class _ReportHero extends StatelessWidget {
  const _ReportHero({
    required this.report,
    required this.periodLabel,
    required this.periodSubtitle,
    required this.onPeriodChanged,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final SpendingReport report;
  final String periodLabel;
  final String periodSubtitle;
  final ValueChanged<BudgetPeriod> onPeriodChanged;
  final VoidCallback onPrevious;

  /// Null disables the button, which is how the future is kept out of reach.
  final VoidCallback? onNext;

  /// Null while the current period is already shown.
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    final budget = report.budgetAmount;
    final counted = report.spentAgainstBudget;
    final remaining = budget == null ? null : budget - counted;
    final share = budget == null || budget <= 0 ? null : counted / budget;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          delay: const Duration(milliseconds: 40),
          child: SlidingSegmented<BudgetPeriod>(
            onDark: true,
            values: const [BudgetPeriod.weekly, BudgetPeriod.monthly],
            selected: report.period,
            labelOf: (period) => period.label,
            iconOf: (period) => period == BudgetPeriod.weekly
                ? Icons.view_week_rounded
                : Icons.calendar_month_rounded,
            onChanged: onPeriodChanged,
          ),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: Row(
            children: [
              _GlassArrow(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Previous period',
                onPressed: onPrevious,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      periodLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      periodSubtitle,
                      style: const TextStyle(
                        color: AppColors.spark,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              _GlassArrow(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Next period',
                onPressed: onNext,
              ),
            ],
          ),
        ),
        if (onToday != null) ...[
          const SizedBox(height: 8),
          Center(
            child: HeroPillButton(
              label: 'Back to current period',
              icon: Icons.restore_rounded,
              onPressed: onToday!,
            ),
          ),
        ],
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          // Tilts towards the finger while touched.
          child: TiltOnTouch(
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Total spent',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${report.numberOfExpenses} '
                        '${report.numberOfExpenses == 1 ? 'expense' : 'expenses'}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: AnimatedAmount(
                      value: report.total,
                      duration: const Duration(milliseconds: 1100),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.4,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (remaining != null && budget != null && share != null) ...[
                    const SizedBox(height: 14),
                    GradientProgressBar(
                      value: share,
                      height: 8,
                      colors: remaining >= 0
                          ? const [AppColors.lilac, AppColors.spark]
                          : const [Color(0xFFFDA4AF), Color(0xFFF43F5E)],
                      trackColor: Colors.white.withValues(alpha: 0.18),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      remaining >= 0
                          ? 'RM ${remaining.toStringAsFixed(2)} left of your '
                                'RM ${budget.toStringAsFixed(2)} budget'
                          : 'RM ${remaining.abs().toStringAsFixed(2)} over your '
                                'RM ${budget.toStringAsFixed(2)} budget',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (report.setAsideFromBudget > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'RM ${report.setAsideFromBudget.toStringAsFixed(2)} of '
                        'monthly fixed payments is not counted in a weekly '
                        'budget.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ] else ...[
                    const SizedBox(height: 6),
                    Text(
                      'No budget covers this exact period.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Round glass arrow; faded and inert when [onPressed] is null.
class _GlassArrow extends StatelessWidget {
  const _GlassArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: onPressed == null ? 0.35 : 1,
      child: GlassIconButton(
        icon: icon,
        tooltip: tooltip,
        size: 42,
        onPressed: onPressed,
      ),
    );
  }
}

// --------------------------------------------------------------------- body

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.colors,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final List<Color> colors;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    return SoftCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Stack(
          children: [
            Positioned(
              right: -46,
              top: -46,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colors.last.withValues(alpha: dark ? 0.3 : 0.12),
                      colors.last.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GradientIconTile(icon: icon, colors: colors, size: 40),
                  const SizedBox(height: 14),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The category with the most spending, with its share as a small ring.
class _TopCategoryCard extends StatelessWidget {
  const _TopCategoryCard({
    required this.name,
    required this.total,
    required this.share,
  });

  /// Null when nothing was spent in the period.
  final String? name;
  final double? total;

  /// 0..1 of the period's spending.
  final double share;

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    final total = this.total;

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          const GradientIconTile(
            icon: Icons.emoji_events_rounded,
            colors: AppColors.amber,
            size: 44,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Top category',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  name ?? '-',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16.5,
                    letterSpacing: -0.3,
                  ),
                ),
                if (total != null)
                  Text(
                    'RM ${total.toStringAsFixed(2)} spent',
                    style: TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          if (name != null)
            BudgetRing(
              progress: share,
              size: 60,
              strokeWidth: 6,
              colors: AppColors.amber,
              trackColor: AppColors.track,
              child: Text(
                '${(share * 100).round()}%',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 20, 16, 14),
      child: child,
    );
  }
}

/// One series (amount spent) per day or week, in the app's primary colour,
/// with a dashed line at the average so a heavy day stands out.
class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.buckets,
    required this.total,
    this.showAverage = true,
    this.onMonthTap,
  });

  final List<SpendingBucket> buckets;
  final double total;

  /// Set on the month-by-month chart: the names are drawn upright from the
  /// bottom up so twelve of them fit, each opens that month's report, and the
  /// tooltip and colours follow the budget status of the month.
  final ValueChanged<int>? onMonthTap;
  bool get _monthly => onMonthTap != null;

  /// Off on the month-by-month chart, where months still to come are empty
  /// and would drag an average down.
  final bool showAverage;

  @override
  Widget build(BuildContext context) {
    final maxTotal = buckets.fold<double>(
      0,
      (max, bucket) => bucket.total > max ? bucket.total : max,
    );
    // Head-room above the tallest bar, in four readable steps.
    final step = maxTotal <= 0 ? 2.5 : _niceStep(maxTotal * 1.1 / 4);
    final top = step * 4;
    final average = !showAverage || buckets.isEmpty
        ? 0.0
        : total / buckets.length;
    final averageColor = AppColors.isDark
        ? AppColors.pink
        : const Color(0xFFDB2777);

    final chart = SizedBox(
      height: 210,
      child: BarChart(
        BarChartData(
          maxY: top,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: top / 4,
            getDrawingHorizontalLine: (value) => FlLine(
              color: AppColors.track,
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
          ),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (average > 0)
                HorizontalLine(
                  y: average,
                  color: averageColor.withValues(alpha: 0.85),
                  strokeWidth: 1.5,
                  dashArray: [6, 4],
                  label: HorizontalLineLabel(
                    show: true,
                    alignment: Alignment.topRight,
                    padding: const EdgeInsets.only(right: 2, bottom: 3),
                    style: TextStyle(
                      color: averageColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                    labelResolver: (_) =>
                        'avg RM ${average.toStringAsFixed(2)}',
                  ),
                ),
            ],
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: top / 4,
                getTitlesWidget: (value, meta) => Text(
                  value == value.roundToDouble()
                      ? value.toStringAsFixed(0)
                      : value.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: _monthly ? 46 : 26,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= buckets.length) {
                    return const SizedBox.shrink();
                  }
                  final bucket = buckets[index];
                  final future = bucket.start.isAfter(DateTime.now());
                  final label = Text(
                    bucket.label,
                    style: TextStyle(
                      fontSize: 11,
                      color: future ? AppColors.muted : AppColors.inkSoft,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                  if (!_monthly) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: label,
                    );
                  }
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: future
                        ? null
                        : () => onMonthTap!(bucket.start.month),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
                      child: RotatedBox(quarterTurns: 3, child: label),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            // A touch anywhere in a bar's column counts, not only on the
            // coloured part, so a short or empty bar can still be tapped.
            allowTouchBarBackDraw: true,
            touchExtraThreshold: const EdgeInsets.symmetric(horizontal: 6),
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (group) =>
                  AppColors.isDark ? AppColors.surfaceHigh : AppColors.ink,
              tooltipBorderRadius: BorderRadius.circular(12),
              tooltipPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final bucket = buckets[group.x];
                final range = bucket.start == bucket.end
                    ? formatExpenseDate(bucket.start)
                    : '${formatExpenseDate(bucket.start)} - '
                          '${formatExpenseDate(bucket.end)}';
                final budget = bucket.budgetAmount;
                final status = bucket.status;
                final budgetLine = !_monthly
                    ? ''
                    : budget == null || status == null
                    ? '\nNo budget set'
                    : '\nBudget RM ${budget.toStringAsFixed(2)} · '
                          '${BudgetSummary(budgetAmount: budget, totalSpent: bucket.total).roundedPercentUsed}'
                          '% used\n${spendingStatusBudgetLabel(status)}';
                return BarTooltipItem(
                  '$range\nRM ${bucket.total.toStringAsFixed(2)}$budgetLine',
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
          ),
          barGroups: [
            for (var index = 0; index < buckets.length; index++)
              BarChartGroupData(
                x: index,
                barRods: [
                  BarChartRodData(
                    toY: buckets[index].total,
                    width: buckets.length > 5 ? 18 : 26,
                    // The heaviest day or week glows brighter.
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: buckets[index].status != null
                          ? spendingStatusGradient(buckets[index].status!)
                          : _monthly
                          // A month with no budget has no status, so it is
                          // grey and cannot be mistaken for Safe.
                          ? [
                              AppColors.muted.withValues(alpha: 0.75),
                              AppColors.muted.withValues(alpha: 0.35),
                            ]
                          : maxTotal > 0 && buckets[index].total == maxTotal
                          ? const [Color(0xFF7C3AED), Color(0xFFF0ABFC)]
                          : const [Color(0xFF6366F1), Color(0xFFC4B5FD)],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8),
                      bottom: Radius.circular(3),
                    ),
                    backDrawRodData: BackgroundBarChartRodData(
                      show: true,
                      toY: top,
                      color: AppColors.track,
                    ),
                  ),
                ],
              ),
          ],
        ),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Says what the numbers on the left axis measure.
        Text(
          'Amount spent (RM)',
          style: TextStyle(
            color: AppColors.inkSoft,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 14),
        chart,
      ],
    );
  }

  /// The smallest round number (1, 1.5, 2, 2.5, 3, 4, 5, 6 or 8 times a
  /// power of ten) that is at least [raw], so the axis reads 0, 30, 60, 90...
  static double _niceStep(double raw) {
    // Whole ringgit steps, so every axis label is a whole number.
    if (raw <= 1) return 1;
    var magnitude = 1.0;
    while (magnitude * 10 <= raw) {
      magnitude *= 10;
    }
    while (magnitude > raw && magnitude > 0.01) {
      magnitude /= 10;
    }
    for (final factor in const [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0]) {
      if (factor * magnitude >= raw) return factor * magnitude;
    }
    return magnitude * 10;
  }
}

/// Donut of spending by category with a legend that names every slice, its
/// amount and its share, so the chart is never read from colour alone.
/// Tapping a slice focuses it: the others dim and the centre names it.
class _CategoryBreakdown extends StatefulWidget {
  const _CategoryBreakdown({
    required this.report,
    required this.onCategoryTap,
    super.key,
  });

  final SpendingReport report;
  final void Function(String category, Color color) onCategoryTap;

  @override
  State<_CategoryBreakdown> createState() => _CategoryBreakdownState();
}

class _CategoryBreakdownState extends State<_CategoryBreakdown> {
  /// The focused slice, or -1 for none.
  int _focused = -1;

  void _onPieTouch(FlTouchEvent event, PieTouchResponse? response) {
    if (event is! FlTapUpEvent) return;
    final index = response?.touchedSection?.touchedSectionIndex ?? -1;
    setState(() => _focused = index == _focused ? -1 : index);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final categories = report.categoryTotals;
    final focused = _focused >= 0 && _focused < categories.length
        ? categories[_focused]
        : null;

    return Column(
      children: [
        SizedBox(
          height: 220,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 64,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(touchCallback: _onPieTouch),
                  sections: [
                    for (var rank = 0; rank < categories.length; rank++)
                      PieChartSectionData(
                        value: categories[rank].total,
                        color: _colorForRank(rank).withValues(
                          alpha: _focused < 0 || _focused == rank ? 1 : 0.28,
                        ),
                        radius: _focused == rank
                            ? 46
                            : rank == 0 && _focused < 0
                            ? 38
                            : 32,
                        showTitle: false,
                      ),
                  ],
                ),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
              ),
              IgnorePointer(
                child: SizedBox(
                  width: 112,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey(_focused),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          focused?.categoryName ?? 'Total',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: focused == null
                                ? AppColors.muted
                                : _colorForRank(_focused),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'RM ${(focused?.total ?? report.total).toStringAsFixed(2)}',
                            style: TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        Text(
                          focused == null
                              ? '${categories.length} '
                                    '${categories.length == 1 ? 'category' : 'categories'}'
                              : '${focused.percentOf(report.total).round()}% of spending',
                          style: TextStyle(
                            color: AppColors.primaryDeep,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var rank = 0; rank < categories.length; rank++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: _focused == rank
                  ? _colorForRank(rank).withValues(alpha: 0.1)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
            child: InkWell(
              onTap: () => widget.onCategoryTap(
                categories[rank].categoryName,
                _colorForRank(rank),
              ),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _colorForRank(rank),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            categories[rank].categoryName,
                            style: TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          '${categories[rank].percentOf(report.total).toStringAsFixed(0)}%',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 86,
                          child: Text(
                            'RM ${categories[rank].total.toStringAsFixed(2)}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 22, right: 18),
                      child: GradientProgressBar(
                        value: report.total <= 0
                            ? 0
                            : categories[rank].total / report.total,
                        height: 6,
                        colors: [
                          _colorForRank(rank).withValues(alpha: 0.55),
                          _colorForRank(rank),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NoReportData extends StatelessWidget {
  const _NoReportData();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.insert_chart_rounded,
      title: 'No spending is recorded for this period.',
      colors: AppColors.sky,
      compact: true,
    );
  }
}

class _ReportError extends StatelessWidget {
  const _ReportError();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.cloud_off_rounded,
      title: 'Unable to load report. Please try again.',
      colors: AppColors.rose,
    );
  }
}

/// Twelve bars, one per month of a year, with arrows to move between years.
/// A month with a monthly budget is coloured by its spending status (Safe,
/// Warning or Exceeded), the same as the dashboard and the budget alerts.
class _MonthChartCard extends StatelessWidget {
  const _MonthChartCard({
    required this.year,
    required this.buckets,
    required this.onPreviousYear,
    required this.onNextYear,
    required this.onOpenMonth,
  });

  final int year;
  final List<SpendingBucket> buckets;
  final ValueChanged<int> onOpenMonth;
  final VoidCallback onPreviousYear;

  /// Null on the current year; the future has nothing to show.
  final VoidCallback? onNextYear;

  @override
  Widget build(BuildContext context) {
    final yearTotal = buckets.fold<double>(0, (sum, b) => sum + b.total);

    Widget dot(List<Color> colors, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: AppColors.inkSoft,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );

    return _ChartCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous year',
                onPressed: onPreviousYear,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '$year',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Total RM ${yearTotal.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Next year',
                onPressed: onNextYear,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (yearTotal <= 0)
            const _NoReportData()
          else ...[
            _TrendChart(
              buckets: buckets,
              total: yearTotal,
              showAverage: false,
              onMonthTap: onOpenMonth,
            ),
            const SizedBox(height: 12),
            // All three colours are always listed, so the colours can be read
            // before any month has gone over.
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 6,
              children: [
                for (final status in SpendingStatus.values)
                  dot(
                    spendingStatusGradient(status),
                    '${spendingStatusBudgetLabel(status)} (${status.label})',
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Warning starts at '
              '${(SpendingStatus.warningRatio * 100).round()}% of the budget. '
              'Over budget means above 100%.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
