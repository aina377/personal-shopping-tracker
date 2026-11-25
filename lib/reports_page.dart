import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'expense_detail_page.dart';
import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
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
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    categoryName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${categoryExpenses.length} '
              '${categoryExpenses.length == 1 ? 'expense' : 'expenses'}'
              '  -  RM ${Expense.totalOf(categoryExpenses).toStringAsFixed(2)}',
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const AppPageTitle('Reports', overline: 'Insights'),
        actions: [
          if (_exporting)
            const Padding(
              padding: EdgeInsets.all(20),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: PopupMenuButton<ReportExportFormat>(
                tooltip: 'Export report',
                onSelected: _export,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: ReportExportFormat.pdf,
                    child: ListTile(
                      leading: Icon(
                        Icons.picture_as_pdf_rounded,
                        color: Color(0xFFE11D48),
                      ),
                      title: Text('Export as PDF'),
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
                      title: Text('Export as Excel (.xlsx)'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.ios_share_rounded,
                        size: 18,
                        color: AppColors.primaryDeep,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Export',
                        style: TextStyle(
                          color: AppColors.primaryDeep,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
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
              final range = BudgetRange.forPeriodOffset(period, _offset);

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

                  final report = SpendingReport.build(
                    period: period,
                    range: range,
                    allExpenses: expenseSnapshot.data!,
                    budgetAmount: budgetForRange?.amount,
                  );
                  _currentReport = report;

                  return _buildReport(report);
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildReport(SpendingReport report) {
    final periodNoun = report.period == BudgetPeriod.weekly ? 'week' : 'month';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
      children: [
        SegmentedButton<BudgetPeriod>(
          segments: const [
            ButtonSegment<BudgetPeriod>(
              value: BudgetPeriod.weekly,
              label: Text('Weekly'),
              icon: Icon(Icons.view_week_rounded),
            ),
            ButtonSegment<BudgetPeriod>(
              value: BudgetPeriod.monthly,
              label: Text('Monthly'),
              icon: Icon(Icons.calendar_month_rounded),
            ),
          ],
          selected: <BudgetPeriod>{report.period},
          showSelectedIcon: false,
          onSelectionChanged: (selection) => _changePeriod(selection.first),
        ),
        const SizedBox(height: 14),
        _PeriodNavigator(
          label:
              '${formatExpenseDate(report.range.start)} - '
              '${formatExpenseDate(report.range.end)}',
          subtitle: _offset == 0
              ? 'This $periodNoun'
              : _offset == -1
              ? 'Last $periodNoun'
              : '${-_offset} ${periodNoun}s ago',
          onPrevious: () => setState(() => _offset -= 1),
          onNext: _offset >= 0 ? null : () => setState(() => _offset += 1),
          onToday: _offset == 0 ? null : () => setState(() => _offset = 0),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(child: _TotalCard(report: report)),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 80),
          child: Row(
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.receipt_long_rounded,
                  colors: AppColors.violet,
                  label: 'Expenses',
                  value: '${report.numberOfExpenses}',
                  vertical: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  icon: Icons.functions_rounded,
                  colors: AppColors.sky,
                  label: 'Average per expense',
                  value: 'RM ${report.averagePerExpense.toStringAsFixed(2)}',
                  vertical: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          child: _StatCard(
            icon: Icons.emoji_events_rounded,
            colors: AppColors.amber,
            label: 'Highest category',
            value: report.highestCategory == null
                ? '-'
                : report.highestCategory!.categoryName,
            detail: report.highestCategory == null
                ? null
                : 'RM ${report.highestCategory!.total.toStringAsFixed(2)}  ·  '
                      '${report.highestCategory!.percentOf(report.total).round()}% '
                      'of spending',
          ),
        ),
        const SizedBox(height: 28),
        SectionHeader(
          report.period == BudgetPeriod.weekly
              ? 'Spending by day'
              : 'Spending by week',
          subtitle: report.period == BudgetPeriod.weekly
              ? 'Monday to Sunday. Tap a bar for the amount.'
              : 'W1 is the 1st to the 7th, W2 the 8th to the 14th, and so on. '
                    'Tap a bar for the amount.',
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          delay: const Duration(milliseconds: 200),
          child: _ChartCard(
            child: report.isEmpty
                ? const _NoReportData()
                : _TrendChart(buckets: report.buckets),
          ),
        ),
        const SizedBox(height: 28),
        SectionHeader(
          'Spending by category',
          subtitle: report.isEmpty
              ? null
              : 'Tap a category to see the expenses behind it.',
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          delay: const Duration(milliseconds: 260),
          child: _ChartCard(
            child: report.isEmpty
                ? const _NoReportData()
                : _CategoryBreakdown(
                    report: report,
                    onCategoryTap: (category, color) => _showCategoryExpenses(
                      categoryName: category,
                      expenses: report.expenses,
                      color: color,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _PeriodNavigator extends StatelessWidget {
  const _PeriodNavigator({
    required this.label,
    required this.subtitle,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final String label;
  final String subtitle;
  final VoidCallback onPrevious;

  /// Null disables the button, which is how the future is kept out of reach.
  final VoidCallback? onNext;

  /// Null while the current period is already shown.
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData icon, String tooltip, VoidCallback? onPressed) {
      return IconButton.filledTonal(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.primarySoft,
          foregroundColor: AppColors.primaryDeep,
          disabledBackgroundColor: AppColors.disabledFill,
          disabledForegroundColor: AppColors.disabledInk,
        ),
        icon: Icon(icon),
      );
    }

    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          arrow(Icons.chevron_left_rounded, 'Previous period', onPrevious),
          Expanded(
            child: Column(
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: AppColors.primaryDeep,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (onToday != null)
                  TextButton(
                    onPressed: onToday,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Back to current period'),
                  ),
              ],
            ),
          ),
          arrow(Icons.chevron_right_rounded, 'Next period', onNext),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.report});

  final SpendingReport report;

  @override
  Widget build(BuildContext context) {
    final budget = report.budgetAmount;
    final remaining = budget == null ? null : budget - report.total;
    final share = budget == null || budget <= 0 ? null : report.total / budget;

    return GradientHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Total spent',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              const Icon(Icons.insights_rounded, color: AppColors.spark),
            ],
          ),
          const SizedBox(height: 6),
          AnimatedAmount(
            value: report.total,
            duration: const Duration(milliseconds: 1100),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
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
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.colors,
    required this.label,
    required this.value,
    this.detail,
    this.vertical = false,
  });

  final IconData icon;
  final List<Color> colors;
  final String label;
  final String value;
  final String? detail;

  /// Icon above the text, for the half-width tiles.
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    if (vertical) {
      return SoftCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GradientIconTile(icon: icon, colors: colors, size: 40),
            const SizedBox(height: 14),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          GradientIconTile(icon: icon, colors: colors, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    letterSpacing: -0.3,
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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

/// One series (amount spent) per day or week, in the app's primary colour.
class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.buckets});

  final List<SpendingBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final maxTotal = buckets.fold<double>(
      0,
      (max, bucket) => bucket.total > max ? bucket.total : max,
    );
    // Head-room above the tallest bar, in four readable steps.
    final step = maxTotal <= 0 ? 2.5 : _niceStep(maxTotal * 1.1 / 4);
    final top = step * 4;

    return SizedBox(
      height: 200,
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
                reservedSize: 26,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= buckets.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      buckets[index].label,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.inkSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (group) => AppColors.ink,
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
                return BarTooltipItem(
                  '$range\nRM ${bucket.total.toStringAsFixed(2)}',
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
                    gradient: const LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xFF6366F1), Color(0xFFC4B5FD)],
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
class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({required this.report, required this.onCategoryTap});

  final SpendingReport report;
  final void Function(String category, Color color) onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final categories = report.categoryTotals;

    return Column(
      children: [
        SizedBox(
          height: 210,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 62,
                  startDegreeOffset: -90,
                  sections: [
                    for (var rank = 0; rank < categories.length; rank++)
                      PieChartSectionData(
                        value: categories[rank].total,
                        color: _colorForRank(rank),
                        radius: rank == 0 ? 38 : 32,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Total',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'RM ${report.total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    '${categories.length} '
                    '${categories.length == 1 ? 'category' : 'categories'}',
                    style: TextStyle(
                      color: AppColors.primaryDeep,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var rank = 0; rank < categories.length; rank++)
          InkWell(
            onTap: () => onCategoryTap(
              categories[rank].categoryName,
              _colorForRank(rank),
            ),
            borderRadius: BorderRadius.circular(AppRadii.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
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
                          style: const TextStyle(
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
                          style: const TextStyle(fontWeight: FontWeight.w800),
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
                      trackColor: AppColors.track,
                    ),
                  ),
                ],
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
    return const Center(
      child: EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Unable to load report. Please try again.',
        colors: AppColors.rose,
      ),
    );
  }
}
