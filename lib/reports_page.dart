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

const Color _primaryGreen = Color(0xFF547A65);
const Color _border = Color(0xFFE7EAE5);

/// Categorical hues in fixed order (validated for colour-vision deficiency
/// against the white card surface). The first seven categories by spending
/// take these in order; any further categories share the neutral "Other"
/// grey, so a hue is never generated or reused.
const List<Color> _categoryColors = <Color>[
  Color(0xFF2A78D6),
  Color(0xFFEB6834),
  Color(0xFF1BAF7A),
  Color(0xFFEDA100),
  Color(0xFFE87BA4),
  Color(0xFF008300),
  Color(0xFF6250D6),
];
const Color _otherCategoryColor = Color(0xFF9AA39D);

Color _colorForRank(int rank) =>
    rank < _categoryColors.length ? _categoryColors[rank] : _otherCategoryColor;

/// UCD024 View Reports.
///
/// Opens on the current budget period, or the current month when no budget is
/// set, and lets the student switch between weekly and monthly, step back to
/// an earlier period, tap a category to see the expenses behind it, and
/// export the period as a PDF or an Excel file.
class ReportsPage extends StatefulWidget {
  const ReportsPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final BudgetService _budgetService = BudgetService();
  final ExpenseService _expenseService = ExpenseService();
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
    _budgetsStream = _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.studentId,
    );
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }

  void _showCategoryExpenses({
    required String categoryName,
    required List<Expense> expenses,
  }) {
    final categoryExpenses =
        expenses
            .where((expense) => expense.categoryName == categoryName)
            .toList()
          ..sort(Expense.compareNewestFirst);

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
                  '${formatExpenseDateTime(expense)}'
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
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          if (_exporting)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            PopupMenuButton<ReportExportFormat>(
              tooltip: 'Export report',
              icon: const Icon(Icons.ios_share_outlined),
              onSelected: _export,
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: ReportExportFormat.pdf,
                  child: ListTile(
                    leading: Icon(Icons.picture_as_pdf_outlined),
                    title: Text('Export as PDF'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: ReportExportFormat.excel,
                  child: ListTile(
                    leading: Icon(Icons.table_chart_outlined),
                    title: Text('Export as Excel (.xlsx)'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        SegmentedButton<BudgetPeriod>(
          segments: const [
            ButtonSegment<BudgetPeriod>(
              value: BudgetPeriod.weekly,
              label: Text('Weekly'),
              icon: Icon(Icons.view_week_outlined),
            ),
            ButtonSegment<BudgetPeriod>(
              value: BudgetPeriod.monthly,
              label: Text('Monthly'),
              icon: Icon(Icons.calendar_month_outlined),
            ),
          ],
          selected: <BudgetPeriod>{report.period},
          onSelectionChanged: (selection) => _changePeriod(selection.first),
        ),
        const SizedBox(height: 12),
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
        _TotalCard(report: report),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.receipt_long_outlined,
                label: 'Expenses',
                value: '${report.numberOfExpenses}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatCard(
                icon: Icons.functions,
                label: 'Average per expense',
                value: 'RM ${report.averagePerExpense.toStringAsFixed(2)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _StatCard(
          icon: Icons.emoji_events_outlined,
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
        const SizedBox(height: 24),
        _SectionTitle(
          report.period == BudgetPeriod.weekly
              ? 'Spending by day'
              : 'Spending by week',
          subtitle: report.period == BudgetPeriod.weekly
              ? 'Monday to Sunday. Tap a bar for the amount.'
              : 'W1 is the 1st to the 7th, W2 the 8th to the 14th, and so on. '
                    'Tap a bar for the amount.',
        ),
        const SizedBox(height: 10),
        _ChartCard(
          child: report.isEmpty
              ? const _NoReportData()
              : _TrendChart(buckets: report.buckets),
        ),
        const SizedBox(height: 24),
        _SectionTitle(
          'Spending by category',
          subtitle: report.isEmpty
              ? null
              : 'Tap a category to see the expenses behind it.',
        ),
        const SizedBox(height: 10),
        _ChartCard(
          child: report.isEmpty
              ? const _NoReportData()
              : _CategoryBreakdown(
                  report: report,
                  onCategoryTap: (category) => _showCategoryExpenses(
                    categoryName: category,
                    expenses: report.expenses,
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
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
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                if (onToday != null)
                  TextButton(
                    onPressed: onToday,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: _primaryGreen,
                    ),
                    child: const Text('Back to current period'),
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
            'RM ${report.total.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 31,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (remaining != null && budget != null) ...[
            const SizedBox(height: 10),
            Text(
              remaining >= 0
                  ? 'RM ${remaining.toStringAsFixed(2)} left of your '
                        'RM ${budget.toStringAsFixed(2)} budget'
                  : 'RM ${remaining.abs().toStringAsFixed(2)} over your '
                        'RM ${budget.toStringAsFixed(2)} budget',
              style: const TextStyle(color: Colors.white),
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
    required this.label,
    required this.value,
    this.detail,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFE2EEE5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: _primaryGreen),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: const TextStyle(color: Colors.black54, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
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
    // Head-room above the tallest bar, rounded to a readable step.
    final top = maxTotal <= 0 ? 10.0 : _niceCeiling(maxTotal * 1.15);

    return SizedBox(
      height: 190,
      child: BarChart(
        BarChartData(
          maxY: top,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: top / 4,
            getDrawingHorizontalLine: (value) =>
                const FlLine(color: Color(0xFFEDEFEC), strokeWidth: 1),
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
                  value == 0 ? '0' : value.toStringAsFixed(0),
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= buckets.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      buckets[index].label,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (group) => const Color(0xFF2F3A33),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final bucket = buckets[group.x];
                final range = bucket.start == bucket.end
                    ? formatExpenseDate(bucket.start)
                    : '${formatExpenseDate(bucket.start)} - '
                          '${formatExpenseDate(bucket.end)}';
                return BarTooltipItem(
                  '$range\nRM ${bucket.total.toStringAsFixed(2)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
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
                    width: buckets.length > 5 ? 16 : 22,
                    color: _primaryGreen,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static double _niceCeiling(double value) {
    for (final step in const [10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0]) {
      if (value <= step * 4) return (value / step).ceil() * step;
    }
    return (value / 1000).ceil() * 1000;
  }
}

/// Donut of spending by category with a legend that names every slice, its
/// amount and its share, so the chart is never read from colour alone.
class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({required this.report, required this.onCategoryTap});

  final SpendingReport report;
  final ValueChanged<String> onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final categories = report.categoryTotals;

    return Column(
      children: [
        SizedBox(
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 58,
                  startDegreeOffset: -90,
                  sections: [
                    for (var rank = 0; rank < categories.length; rank++)
                      PieChartSectionData(
                        value: categories[rank].total,
                        color: _colorForRank(rank),
                        radius: 34,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  Text(
                    'RM ${report.total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var rank = 0; rank < categories.length; rank++)
          InkWell(
            onTap: () => onCategoryTap(categories[rank].categoryName),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _colorForRank(rank),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      categories[rank].categoryName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${categories[rank].percentOf(report.total).toStringAsFixed(0)}%',
                    style: const TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 84,
                    child: Text(
                      'RM ${categories[rank].total.toStringAsFixed(2)}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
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
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Icon(Icons.insert_chart_outlined, size: 40, color: Colors.grey),
          SizedBox(height: 10),
          Text(
            'No spending is recorded for this period.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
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
