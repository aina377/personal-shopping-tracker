import 'package:flutter/material.dart';

import 'add_expense_page.dart';
import 'expense_detail_page.dart';
import 'models/category_catalogue.dart';
import 'models/expense.dart';
import 'services/expense_service.dart';
import 'widgets/category_badge.dart';
import 'widgets/category_catalogue_builder.dart';
import 'widgets/ui/ui.dart';

/// UCD008 View Expense, with the date range and category filters from
/// alternative course 1.3 and a search by item name.
class ExpenseListPage extends StatefulWidget {
  const ExpenseListPage({
    required this.studentId,
    this.expensesStream,
    super.key,
  });

  final String studentId;

  /// Injected only by tests and previews; the app streams the student's
  /// expenses from Firestore.
  final Stream<List<Expense>>? expensesStream;

  @override
  State<ExpenseListPage> createState() => _ExpenseListPageState();
}

class _ExpenseListPageState extends State<ExpenseListPage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final ExpenseService _expenseService = ExpenseService();
  late final Stream<List<Expense>> _expensesStream;

  final TextEditingController _searchController = TextEditingController();

  DateTimeRange? _dateRange;
  String? _categoryName;

  /// Trimmed, lower-case search text. Empty means no search.
  String _query = '';

  @override
  void initState() {
    super.initState();
    _expensesStream =
        widget.expensesStream ??
        _expenseService.watchStudentExpenses(widget.studentId);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasFilter =>
      _dateRange != null || _categoryName != null || _query.isNotEmpty;

  /// Filtering happens in memory on the student's own expenses, which are
  /// already streamed for the list. That keeps the query free of composite
  /// Firestore indexes.
  List<Expense> _applyFilters(List<Expense> expenses) {
    return expenses.where((expense) {
      final range = _dateRange;
      if (range != null) {
        final day = DateTime(
          expense.dateTime.year,
          expense.dateTime.month,
          expense.dateTime.day,
        );
        final start = DateTime(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        final end = DateTime(range.end.year, range.end.month, range.end.day);
        if (day.isBefore(start) || day.isAfter(end)) return false;
      }

      if (_categoryName != null && expense.categoryName != _categoryName) {
        return false;
      }

      // Case-insensitive partial match on the item name.
      if (_query.isNotEmpty &&
          !expense.itemName.toLowerCase().contains(_query)) {
        return false;
      }

      return true;
    }).toList();
  }

  /// Only the categories the student has actually used, so the filter can
  /// never offer a choice that returns nothing.
  List<String> _usedCategories(List<Expense> expenses) {
    final names =
        expenses.map((expense) => expense.categoryName).toSet().toList()..sort(
          (first, second) =>
              first.toLowerCase().compareTo(second.toLowerCase()),
        );
    return names;
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _dateRange,
      helpText: 'Filter by date range',
    );

    if (picked == null) return;
    setState(() => _dateRange = picked);
  }

  Future<void> _pickCategory(
    List<String> categories,
    CategoryCatalogue catalogue,
  ) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: SectionHeader(
                  'Filter by category',
                  subtitle: 'Only the categories you have used are listed.',
                ),
              ),
              for (final category in categories)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  selected: _categoryName == category,
                  selectedTileColor: AppColors.primaryTint,
                  leading: CategoryBadge(
                    iconName: catalogue.iconNameFor(categoryName: category),
                    size: 42,
                  ),
                  title: Text(category),
                  trailing: _categoryName == category
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.primary,
                        )
                      : null,
                  onTap: () => Navigator.pop(context, category),
                ),
            ],
          ),
        ),
      ),
    );

    if (selected == null) return;
    setState(() => _categoryName = selected);
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _dateRange = null;
      _categoryName = null;
      _query = '';
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<void> _openExpenseEditor([Expense? expense]) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => AddExpensePage(
          studentId: widget.studentId,
          existingExpense: expense,
        ),
      ),
    );
  }

  void _openExpenseDetails(Expense expense, String categoryIconName) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => ExpenseDetailPage(
          expense: expense,
          categoryIconName: categoryIconName,
          onEdit: () {
            Navigator.of(context).pop();
            _openExpenseEditor(expense);
          },
          onDelete: () {
            Navigator.of(context).pop();
            _deleteExpense(expense);
          },
        ),
      ),
    );
  }

  Future<void> _deleteExpense(Expense expense) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const GradientIconTile(
          icon: Icons.delete_outline_rounded,
          colors: AppColors.rose,
          size: 56,
          circle: true,
        ),
        title: const Text('Delete expense?'),
        content: Text(
          'Remove "${expense.itemName}" from your expenses?',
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
      await _expenseService.deleteExpense(expense);
      if (!mounted) return;
      showAppMessage(context, 'Expense deleted.');
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        'Unable to delete expense.\n$error',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // The same catalogue the administrator edits: a new or re-iconed category
    // shows up here as soon as it is saved.
    return CategoryCatalogueBuilder(builder: _buildScaffold);
  }

  Widget _buildScaffold(BuildContext context, CategoryCatalogue catalogue) {
    return Scaffold(
      appBar: AppBar(
        title: const AppPageTitle('Expenses', overline: 'Spending'),
      ),
      floatingActionButton: GradientFab(
        label: 'Add expense',
        onPressed: _openExpenseEditor,
      ),
      body: StreamBuilder<List<Expense>>(
        stream: _expensesStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _ListMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Unable to load expenses.',
              colors: AppColors.rose,
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allExpenses = snapshot.data!;

          if (allExpenses.isEmpty) {
            return const _ListMessage(
              icon: Icons.receipt_long_rounded,
              title: 'No expenses recorded yet.',
              message: 'Add your first purchase to start tracking.',
            );
          }

          final expenses = _applyFilters(allExpenses);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: _SummaryStrip(
                  count: expenses.length,
                  total: Expense.totalOf(expenses),
                  filtered: _hasFilter,
                  allCount: allExpenses.length,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search by item name',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close_rounded),
                          ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
              _FilterBar(
                dateRange: _dateRange,
                categoryName: _categoryName,
                onPickDateRange: _pickDateRange,
                onPickCategory: () =>
                    _pickCategory(_usedCategories(allExpenses), catalogue),
                onClearDateRange: () => setState(() => _dateRange = null),
                onClearCategory: () => setState(() => _categoryName = null),
              ),
              if (_hasFilter)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${expenses.length} of ${allExpenses.length} expenses'
                          '  -  RM ${Expense.totalOf(expenses).toStringAsFixed(2)}',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _clearFilters,
                        icon: const Icon(
                          Icons.filter_alt_off_rounded,
                          size: 18,
                        ),
                        label: const Text('Clear all'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: expenses.isEmpty
                    ? _ListMessage(
                        icon: Icons.search_off_rounded,
                        colors: AppColors.amber,
                        title: _query.isNotEmpty
                            ? 'No expenses match your search.'
                            : 'No expenses match your filters.',
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          8,
                          20,
                          110 + MediaQuery.paddingOf(context).bottom,
                        ),
                        itemCount: expenses.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final expense = expenses[index];
                          final iconName = catalogue.iconNameFor(
                            categoryId: expense.categoryId,
                            categoryName: expense.categoryName,
                          );
                          return FadeSlideIn(
                            key: ValueKey(expense.id),
                            delay: FadeSlideIn.stagger(index),
                            child: _ExpenseCard(
                              expense: expense,
                              categoryIconName: iconName,
                              onTap: () =>
                                  _openExpenseDetails(expense, iconName),
                              onEdit: () => _openExpenseEditor(expense),
                              onDelete: () => _deleteExpense(expense),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Gradient strip with the number of expenses and their total.
class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.count,
    required this.total,
    required this.filtered,
    required this.allCount,
  });

  final int count;
  final double total;
  final bool filtered;
  final int allCount;

  @override
  Widget build(BuildContext context) {
    return GradientHeroCard(
      radius: AppRadii.lg,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColors.spark,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  filtered ? 'Total shown' : 'Total recorded',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedAmount(
                    value: total,
                    duration: const Duration(milliseconds: 900),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                count == 1 ? 'expense' : 'expenses',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.dateRange,
    required this.categoryName,
    required this.onPickDateRange,
    required this.onPickCategory,
    required this.onClearDateRange,
    required this.onClearCategory,
  });

  final DateTimeRange? dateRange;
  final String? categoryName;
  final VoidCallback onPickDateRange;
  final VoidCallback onPickCategory;
  final VoidCallback onClearDateRange;
  final VoidCallback onClearCategory;

  @override
  Widget build(BuildContext context) {
    final rangeLabel = dateRange == null
        ? 'Date range'
        : '${formatExpenseDate(dateRange!.start)} - '
              '${formatExpenseDate(dateRange!.end)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: Row(
        children: [
          Flexible(
            child: FilterChip(
              avatar: const Icon(Icons.date_range_rounded, size: 18),
              label: Text(rangeLabel, overflow: TextOverflow.ellipsis),
              selected: dateRange != null,
              showCheckmark: false,
              onSelected: (_) => onPickDateRange(),
              onDeleted: dateRange == null ? null : onClearDateRange,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FilterChip(
              avatar: const Icon(Icons.category_rounded, size: 18),
              label: Text(
                categoryName ?? 'Category',
                overflow: TextOverflow.ellipsis,
              ),
              selected: categoryName != null,
              showCheckmark: false,
              onSelected: (_) => onPickCategory(),
              onDeleted: categoryName == null ? null : onClearCategory,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({
    required this.expense,
    required this.categoryIconName,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final Expense expense;

  /// Icon name of the expense's category, from the shared catalogue.
  final String categoryIconName;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 2, 14),
      child: Row(
        children: [
          CategoryBadge(iconName: categoryIconName, size: 50),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        expense.itemName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    // The expense's source used to be the avatar icon; a
                    // small receipt mark keeps that information next to the
                    // name.
                    if (expense.source == ExpenseSource.receipt) ...[
                      const SizedBox(width: 6),
                      const Tooltip(
                        message: 'Scanned from a receipt',
                        child: Icon(
                          Icons.document_scanner_rounded,
                          size: 15,
                          color: AppColors.cyan,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  expense.categoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${formatExpenseDateTime(expense)}'
                        '${expense.quantity > 1 ? '  ·  x${expense.quantity}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'RM ${expense.totalAmount.toStringAsFixed(2)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Expense actions',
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
                    Icon(
                      Icons.edit_rounded,
                      size: 20,
                      color: AppColors.primaryDeep,
                    ),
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
          ),
        ],
      ),
    );
  }
}

class _ListMessage extends StatelessWidget {
  const _ListMessage({
    required this.icon,
    required this.title,
    this.message,
    this.colors = AppColors.iris,
  });

  final IconData icon;
  final String title;
  final String? message;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: EmptyState(
          icon: icon,
          title: title,
          message: message,
          colors: colors,
        ),
      ),
    );
  }
}
