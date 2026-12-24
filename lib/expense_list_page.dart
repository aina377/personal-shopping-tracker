import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_expense_page.dart';
import 'expense_detail_page.dart';
import 'fixed_expense_form.dart';
import 'models/category_catalogue.dart';
import 'models/expense.dart';
import 'models/fixed_expense.dart';
import 'services/budget_summary.dart' show formatRinggit;
import 'services/expense_service.dart';
import 'services/fixed_expense_service.dart';
import 'widgets/category_badge.dart';
import 'widgets/category_catalogue_builder.dart';
import 'widgets/ui/ui.dart';

/// UCD008 View Expense, with the date range and category filters from
/// alternative course 1.3 and a search by item name. Purchases are grouped
/// by day; swiping a row edits or deletes it.
class ExpenseListPage extends StatefulWidget {
  const ExpenseListPage({
    required this.studentId,
    this.expensesStream,
    this.fixedExpensesStream,
    super.key,
  });

  final String studentId;

  /// Injected only by tests and previews; the app streams the student's
  /// expenses from Firestore.
  final Stream<List<Expense>>? expensesStream;

  /// Injected only by tests and previews. When the expenses are injected but
  /// these are not, the student has no fixed expenses.
  final Stream<List<FixedExpense>>? fixedExpensesStream;

  @override
  State<ExpenseListPage> createState() => _ExpenseListPageState();
}

class _ExpenseListPageState extends State<ExpenseListPage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final ExpenseService _expenseService = ExpenseService();
  late final FixedExpenseService _fixedExpenseService = FixedExpenseService();
  late final Stream<List<Expense>> _expensesStream;
  late final Stream<List<FixedExpense>> _fixedExpensesStream;

  /// Additional purchases, or the commitments that repeat.
  ExpenseKind _tab = ExpenseKind.additional;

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
    _fixedExpensesStream =
        widget.fixedExpensesStream ??
        (widget.expensesStream != null
            ? const Stream<List<FixedExpense>>.empty()
            : _fixedExpenseService.watchStudentFixedExpenses(widget.studentId));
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
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SheetBody(
          children: [
            const SheetHeader(
              icon: Icons.category_rounded,
              title: 'Filter by category',
              subtitle: 'Only the categories you have used are listed.',
            ),
            const SizedBox(height: 16),
            for (final category in categories)
              SheetOption(
                leading: CategoryBadge(
                  iconName: catalogue.iconNameFor(categoryName: category),
                  size: 42,
                ),
                title: category,
                selected: _categoryName == category,
                onTap: () => Navigator.pop(context, category),
              ),
          ],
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
          // From the Fixed tab a new expense starts as a fixed one.
          initialKind: _tab,
        ),
      ),
    );
  }

  Future<void> _openFixedEditor(FixedExpense fixed) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) =>
            FixedExpenseForm(studentId: widget.studentId, existing: fixed),
      ),
    );
  }

  Future<void> _deleteFixed(FixedExpense fixed) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_outline_rounded,
        danger: true,
        title: 'Delete fixed expense?',
        message:
            'No more payments of "${fixed.name}" will be recorded. The '
            'payments already recorded stay in your expenses.',
        confirmLabel: 'Delete',
        onConfirm: () => Navigator.pop(context, true),
      ),
    );

    if (shouldDelete != true || !mounted) return;

    try {
      await _fixedExpenseService.deleteFixedExpense(fixed);
      if (!mounted) return;
      showAppMessage(context, 'Fixed expense deleted.');
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        'Unable to delete the fixed expense.\n$error',
        isError: true,
      );
    }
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
      builder: (context) => AppDialog(
        icon: Icons.delete_outline_rounded,
        danger: true,
        title: 'Delete expense?',
        message: 'Remove "${expense.itemName}" from your expenses?',
        confirmLabel: 'Delete',
        onConfirm: () => Navigator.pop(context, true),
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
    return StreamBuilder<List<Expense>>(
      stream: _expensesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _page(
            slivers: const [
              _ListMessage(
                icon: Icons.cloud_off_rounded,
                title: 'Unable to load expenses.',
                colors: AppColors.rose,
              ),
            ],
          );
        }
        if (!snapshot.hasData) {
          return _page(
            slivers: const [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            ],
          );
        }

        // A payment the app recorded for a fixed expense is listed under Fixed;
        // Additional holds what the student bought.
        final everything = snapshot.data!;
        final allExpenses = everything
            .where((expense) => expense.source != ExpenseSource.fixed)
            .toList();
        if (_tab == ExpenseKind.fixed) {
          return _buildFixedTab(
            catalogue,
            everything
                .where((expense) => expense.source == ExpenseSource.fixed)
                .toList(),
          );
        }

        if (allExpenses.isEmpty) {
          return _page(
            slivers: const [
              _ListMessage(
                icon: Icons.receipt_long_rounded,
                title: 'No expenses recorded yet.',
                message: 'Add your first purchase to start tracking.',
              ),
            ],
          );
        }

        final expenses = _applyFilters(allExpenses);
        final days = _groupByDay(expenses);

        return _page(
          hero: _ExpensesHero(
            expenses: expenses,
            filtered: _hasFilter,
            searchController: _searchController,
            hasQuery: _query.isNotEmpty,
            onQueryChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
            onClearSearch: _clearSearch,
            dateRange: _dateRange,
            categoryName: _categoryName,
            onPickDateRange: _pickDateRange,
            onPickCategory: () =>
                _pickCategory(_usedCategories(allExpenses), catalogue),
            onClearDateRange: () => setState(() => _dateRange = null),
            onClearCategory: () => setState(() => _categoryName = null),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: _hasFilter
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: GroupLabel(
                              '${expenses.length} of ${allExpenses.length} '
                              'expenses',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _clearFilters,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(
                              Icons.filter_alt_off_rounded,
                              size: 18,
                            ),
                            label: const Text('Clear all'),
                          ),
                        ],
                      ),
                    )
                  : const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: _SwipeHint(),
                    ),
            ),
            if (expenses.isEmpty)
              _ListMessage(
                icon: Icons.search_off_rounded,
                colors: AppColors.amber,
                title: _query.isNotEmpty
                    ? 'No expenses match your search.'
                    : 'No expenses match your filters.',
              )
            else
              SliverList.builder(
                itemCount: days.length,
                itemBuilder: (context, index) {
                  final day = days[index];
                  return FadeSlideIn(
                    key: ValueKey(day.day),
                    delay: FadeSlideIn.stagger(index, stepMs: 70),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: _DayGroup(
                        day: day,
                        catalogue: catalogue,
                        onOpen: _openExpenseDetails,
                        onEdit: _openExpenseEditor,
                        onDelete: _deleteExpense,
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  /// The Fixed tab: the commitments, then the payments recorded for them.
  Widget _buildFixedTab(CategoryCatalogue catalogue, List<Expense> payments) {
    return StreamBuilder<List<FixedExpense>>(
      stream: _fixedExpensesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _page(
            slivers: const [
              _ListMessage(
                icon: Icons.cloud_off_rounded,
                title: 'Unable to load fixed expenses.',
                colors: AppColors.rose,
              ),
            ],
          );
        }
        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return _page(
            slivers: const [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            ],
          );
        }

        final fixedExpenses = snapshot.data ?? const <FixedExpense>[];
        final days = _groupByDay(payments);

        if (fixedExpenses.isEmpty && payments.isEmpty) {
          return _page(
            slivers: const [
              _ListMessage(
                icon: Icons.event_repeat_rounded,
                title: 'No fixed expenses yet.',
                message:
                    'Add rent, a bill or an instalment once, and the app '
                    'records every payment for you.',
              ),
            ],
          );
        }

        return _page(
          hero: _FixedHero(fixedExpenses: fixedExpenses),
          slivers: [
            for (final group in _fixedGroups(fixedExpenses)) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _FixedGroupHeader(group: group),
                ),
              ),
              SliverList.builder(
                itemCount: group.items.length,
                itemBuilder: (context, index) {
                  final fixed = group.items[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _FixedCard(
                      fixed: fixed,
                      iconName: catalogue.iconNameFor(
                        categoryId: fixed.categoryId,
                        categoryName: fixed.categoryName,
                      ),
                      onEdit: () => _openFixedEditor(fixed),
                      onDelete: () => _deleteFixed(fixed),
                    ),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 6)),
            ],
            if (days.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 12, bottom: 12),
                  child: GroupLabel('Payments recorded'),
                ),
              ),
              SliverList.builder(
                itemCount: days.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: _DayGroup(
                    day: days[index],
                    catalogue: catalogue,
                    onOpen: _openExpenseDetails,
                    onEdit: _openExpenseEditor,
                    onDelete: _deleteExpense,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _page({Widget? hero, required List<Widget> slivers}) {
    return AuroraScrollPage(
      title: 'Expenses',
      overline: 'Spending',
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlidingSegmented<ExpenseKind>(
            values: ExpenseKind.values,
            selected: _tab,
            onDark: true,
            labelOf: (kind) => kind.label,
            onChanged: (kind) => setState(() => _tab = kind),
          ),
          if (hero != null) ...[const SizedBox(height: 16), hero],
        ],
      ),
      // Room for the add button over the last row.
      bodyPadding: const EdgeInsets.fromLTRB(20, 22, 20, 110),
      floatingActionButton: GradientFab(
        label: 'Add expense',
        onPressed: _openExpenseEditor,
      ),
      slivers: slivers,
    );
  }
}

/// The expenses of one day, in the order they are listed.
class _Day {
  _Day(this.day);

  final DateTime day;
  final List<Expense> expenses = [];

  double get total => Expense.totalOf(expenses);
}

/// Groups consecutive expenses by purchase day. The list is newest first, so
/// each day appears once.
List<_Day> _groupByDay(List<Expense> expenses) {
  final days = <_Day>[];
  for (final expense in expenses) {
    final day = expense.purchaseDay;
    if (days.isEmpty || days.last.day != day) days.add(_Day(day));
    days.last.expenses.add(expense);
  }
  return days;
}

// --------------------------------------------------------------------- hero

/// The total of what is listed, a glass search field and the filters, on the
/// aurora.
class _ExpensesHero extends StatelessWidget {
  const _ExpensesHero({
    required this.expenses,
    required this.filtered,
    required this.searchController,
    required this.hasQuery,
    required this.onQueryChanged,
    required this.onClearSearch,
    required this.dateRange,
    required this.categoryName,
    required this.onPickDateRange,
    required this.onPickCategory,
    required this.onClearDateRange,
    required this.onClearCategory,
  });

  final List<Expense> expenses;
  final bool filtered;
  final TextEditingController searchController;
  final bool hasQuery;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearSearch;
  final DateTimeRange? dateRange;
  final String? categoryName;
  final VoidCallback onPickDateRange;
  final VoidCallback onPickCategory;
  final VoidCallback onClearDateRange;
  final VoidCallback onClearCategory;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = Expense.totalOf(
      expenses.where(
        (expense) =>
            expense.dateTime.year == now.year &&
            expense.dateTime.month == now.month,
      ),
    );
    final scanned = expenses
        .where((expense) => expense.source == ExpenseSource.receipt)
        .length;
    final rangeLabel = dateRange == null
        ? 'Date range'
        : '${formatExpenseDate(dateRange!.start)} - '
              '${formatExpenseDate(dateRange!.end)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          delay: const Duration(milliseconds: 40),
          child: Column(
            children: [
              Text(
                filtered ? 'Total shown' : 'Total recorded',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedAmount(
                  value: Expense.totalOf(expenses),
                  duration: const Duration(milliseconds: 900),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: GlassFactStrip(
            facts: [
              GlassFact(
                icon: Icons.receipt_long_rounded,
                label: expenses.length == 1 ? 'Expense' : 'Expenses',
                value: '${expenses.length}',
              ),
              GlassFact(
                icon: Icons.calendar_month_rounded,
                label: 'This month',
                value: formatRinggit(thisMonth),
              ),
              GlassFact(
                icon: Icons.document_scanner_rounded,
                label: 'From receipts',
                value: '$scanned',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          child: GlassSearchField(
            controller: searchController,
            hintText: 'Search by item name',
            hasText: hasQuery,
            onChanged: onQueryChanged,
            onClear: onClearSearch,
          ),
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          delay: const Duration(milliseconds: 180),
          child: Row(
            children: [
              Flexible(
                child: _GlassFilterChip(
                  icon: Icons.date_range_rounded,
                  label: rangeLabel,
                  selected: dateRange != null,
                  onTap: onPickDateRange,
                  onClear: onClearDateRange,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: _GlassFilterChip(
                  icon: Icons.category_rounded,
                  label: categoryName ?? 'Category',
                  selected: categoryName != null,
                  onTap: onPickCategory,
                  onClear: onClearCategory,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A filter on the aurora: glass when off, white when on, with a cross that
/// clears it.
class _GlassFilterChip extends StatelessWidget {
  const _GlassFilterChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onClear,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.primaryDark : Colors.white;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Pressable(
        scale: 0.96,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: Colors.white.withValues(alpha: selected ? 1 : 0.18),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(30),
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 9, selected ? 6 : 14, 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: foreground),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 4),
                      Tooltip(
                        message: 'Clear',
                        child: InkWell(
                          onTap: onClear,
                          customBorder: const CircleBorder(),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.cancel_rounded,
                              size: 18,
                              color: foreground.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: foreground.withValues(alpha: 0.7),
                      ),
                    ],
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

// --------------------------------------------------------------------- list

class _SwipeHint extends StatelessWidget {
  const _SwipeHint();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.swipe_rounded, size: 16, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Swipe a purchase right to edit it, or left to delete it.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// A day's heading and total, then its purchases in one card.
class _DayGroup extends StatelessWidget {
  const _DayGroup({
    required this.day,
    required this.catalogue,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final _Day day;
  final CategoryCatalogue catalogue;
  final void Function(Expense expense, String iconName) onOpen;
  final Future<void> Function([Expense? expense]) onEdit;
  final Future<void> Function(Expense expense) onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _dayLabel(day.day),
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              Text(
                'RM ${day.total.toStringAsFixed(2)}',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        SoftCard(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (var index = 0; index < day.expenses.length; index++) ...[
                    if (index > 0) const Divider(indent: 74, endIndent: 16),
                    _SwipeableExpense(
                      expense: day.expenses[index],
                      iconName: catalogue.iconNameFor(
                        categoryId: day.expenses[index].categoryId,
                        categoryName: day.expenses[index].categoryName,
                      ),
                      onOpen: onOpen,
                      onEdit: onEdit,
                      onDelete: onDelete,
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

/// One purchase. Swiping right edits it and swiping left deletes it after
/// the usual confirmation; either way the row springs back, and the live list
/// removes a deleted row itself.
class _SwipeableExpense extends StatelessWidget {
  const _SwipeableExpense({
    required this.expense,
    required this.iconName,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final Expense expense;
  final String iconName;
  final void Function(Expense expense, String iconName) onOpen;
  final Future<void> Function([Expense? expense]) onEdit;
  final Future<void> Function(Expense expense) onDelete;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey('swipe-${expense.id}'),
      background: const _SwipeBackground(
        alignment: Alignment.centerLeft,
        icon: Icons.edit_rounded,
        label: 'Edit',
        colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
      ),
      secondaryBackground: const _SwipeBackground(
        alignment: Alignment.centerRight,
        icon: Icons.delete_outline_rounded,
        label: 'Delete',
        colors: [Color(0xFFFB7185), Color(0xFFE11D48)],
      ),
      confirmDismiss: (direction) async {
        HapticFeedback.mediumImpact();
        if (direction == DismissDirection.startToEnd) {
          onEdit(expense);
        } else {
          await onDelete(expense);
        }
        return false;
      },
      child: _ExpenseRow(
        expense: expense,
        iconName: iconName,
        onTap: () => onOpen(expense, iconName),
      ),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.alignment,
    required this.icon,
    required this.label,
    required this.colors,
  });

  final Alignment alignment;
  final IconData icon;
  final String label;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final leading = alignment == Alignment.centerLeft;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: leading ? Alignment.centerLeft : Alignment.centerRight,
          end: leading ? Alignment.centerRight : Alignment.centerLeft,
          colors: colors,
        ),
      ),
      child: Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 21),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.expense,
    required this.iconName,
    required this.onTap,
  });

  final Expense expense;

  /// Icon name of the expense's category, from the shared catalogue.
  final String iconName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isFixed = expense.source == ExpenseSource.fixed;
    final details = [
      expense.categoryName,
      if (isFixed)
        'Fixed · ${(expense.fixedFrequency ?? FixedFrequency.monthly).label.toLowerCase()}'
      else
        formatExpenseTime(expense),
      if (expense.quantity > 1) 'x${expense.quantity}',
    ].join('  ·  ');

    return Material(
      // Opaque, so the swipe background only shows where the row has moved.
      color: AppColors.isDark ? const Color(0xFF181A35) : AppColors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
          child: Row(
            children: [
              CategoryBadge(iconName: iconName, size: 46),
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
                        if (isFixed) ...[
                          const SizedBox(width: 6),
                          const Tooltip(
                            message: 'Recorded by a fixed expense',
                            child: Icon(
                              Icons.event_repeat_rounded,
                              size: 15,
                              color: AppColors.cyan,
                            ),
                          ),
                        ],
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
                      details,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'RM ${expense.totalAmount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One section of the Fixed tab: the weekly commitments, the monthly ones, or
/// those that have finished.
class _FixedGroup {
  const _FixedGroup(this.title, this.icon, this.items, {this.perUnit});

  final String title;
  final IconData icon;
  final List<FixedExpense> items;

  /// What the section costs for its period, for example "RM 12.00 a week".
  /// Null for finished commitments.
  final String? perUnit;
}

/// Splits the commitments so the student sees at a glance which are paid every
/// week and which every month. Empty sections are left out.
List<_FixedGroup> _fixedGroups(
  List<FixedExpense> fixedExpenses, {
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  final running = fixedExpenses.where((fixed) => !fixed.isFinishedOn(today));
  final weekly = running
      .where((fixed) => fixed.frequency == FixedFrequency.weekly)
      .toList();
  final monthly = running
      .where((fixed) => fixed.frequency == FixedFrequency.monthly)
      .toList();
  final finished = fixedExpenses
      .where((fixed) => fixed.isFinishedOn(today))
      .toList();

  double total(List<FixedExpense> items) =>
      items.fold(0.0, (sum, fixed) => sum + fixed.amount);

  return [
    if (weekly.isNotEmpty)
      _FixedGroup(
        'Weekly',
        Icons.view_week_rounded,
        weekly,
        perUnit: '${formatRinggit(total(weekly))} a week',
      ),
    if (monthly.isNotEmpty)
      _FixedGroup(
        'Monthly',
        Icons.calendar_month_rounded,
        monthly,
        perUnit: '${formatRinggit(total(monthly))} a month',
      ),
    if (finished.isNotEmpty)
      _FixedGroup('Finished', Icons.event_available_rounded, finished),
  ];
}

class _FixedGroupHeader extends StatelessWidget {
  const _FixedGroupHeader({required this.group});

  final _FixedGroup group;

  @override
  Widget build(BuildContext context) {
    final perUnit = group.perUnit;
    return Row(
      children: [
        Icon(group.icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(child: GroupLabel(group.title)),
        if (perUnit != null)
          Text(
            perUnit,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

/// What the commitments come to: due this month, and per week and per month.
class _FixedHero extends StatelessWidget {
  const _FixedHero({required this.fixedExpenses});

  final List<FixedExpense> fixedExpenses;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final running = fixedExpenses.where((fixed) => !fixed.isFinishedOn(now));

    var dueThisMonth = 0.0;
    var perWeek = 0.0;
    var perMonth = 0.0;
    for (final fixed in running) {
      dueThisMonth +=
          fixed.amount * fixed.dueCountBetween(monthStart, monthEnd);
      if (fixed.frequency == FixedFrequency.weekly) {
        perWeek += fixed.amount;
      } else {
        perMonth += fixed.amount;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          delay: const Duration(milliseconds: 40),
          child: Column(
            children: [
              Text(
                'Due this month',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedAmount(
                  value: dueThisMonth,
                  duration: const Duration(milliseconds: 900),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: GlassFactStrip(
            facts: [
              GlassFact(
                icon: Icons.event_repeat_rounded,
                label: 'Running',
                value: '${running.length}',
              ),
              GlassFact(
                icon: Icons.view_week_rounded,
                label: 'Each week',
                value: formatRinggit(perWeek),
              ),
              GlassFact(
                icon: Icons.calendar_month_rounded,
                label: 'Each month',
                value: formatRinggit(perMonth),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One commitment: what it is, what it costs, until when and what is next.
class _FixedCard extends StatelessWidget {
  const _FixedCard({
    required this.fixed,
    required this.iconName,
    required this.onEdit,
    required this.onDelete,
  });

  final FixedExpense fixed;
  final String iconName;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final finished = fixed.isFinishedOn(today);
    final next = finished ? null : fixed.nextDueOnOrAfter(today);
    final unit = fixed.frequency == FixedFrequency.weekly ? 'week' : 'month';
    final end = fixed.endDate;
    final status = finished
        ? 'Finished on ${formatExpenseDate(end!)}'
        : next == null
        ? 'Until ${formatExpenseDate(end!)}'
        : end == null
        ? 'Next ${formatExpenseDate(next)}  ·  no end date'
        : 'Next ${formatExpenseDate(next)}  ·  until '
              '${formatExpenseDate(end)}';

    return Opacity(
      opacity: finished ? 0.6 : 1,
      child: SoftCard(
        onTap: onEdit,
        padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
        child: Row(
          children: [
            CategoryBadge(iconName: iconName, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fixed.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${fixed.categoryName}  ·  ${fixed.frequency.label}',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    status,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRinggit(fixed.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'per $unit',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_vert_rounded, color: AppColors.muted),
              onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (context) => const [
                PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
                PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// An empty or error state in place of the list.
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
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 24),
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

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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

/// "Today", "Yesterday", or "Mon, 23 Nov" (with the year when it is not this
/// year).
String _dayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final difference = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (difference == 0) return 'Today';
  if (difference == 1) return 'Yesterday';
  final label =
      '${_weekdays[day.weekday - 1]}, ${day.day} ${_months[day.month - 1]}';
  return day.year == now.year ? label : '$label ${day.year}';
}
