import 'package:flutter/material.dart';

import 'add_expense_page.dart';
import 'expense_detail_page.dart';
import 'models/category_catalogue.dart';
import 'models/expense.dart';
import 'services/expense_service.dart';
import 'widgets/category_badge.dart';
import 'widgets/category_catalogue_builder.dart';

const Color _primaryGreen = Color(0xFF547A65);

/// UCD008 View Expense, with the date range and category filters from
/// alternative course 1.3 and a search by item name.
class ExpenseListPage extends StatefulWidget {
  const ExpenseListPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<ExpenseListPage> createState() => _ExpenseListPageState();
}

class _ExpenseListPageState extends State<ExpenseListPage> {
  final ExpenseService _expenseService = ExpenseService();
  late final Stream<List<Expense>> _expensesStream;

  final TextEditingController _searchController = TextEditingController();

  DateTimeRange? _dateRange;
  String? _categoryName;

  /// Trimmed, lower-case search text. Empty means no search.
  String _query = '';

  @override
  void initState() {
    super.initState();
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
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
    final names = expenses.map((expense) => expense.categoryName).toSet().toList()
      ..sort((first, second) => first.toLowerCase().compareTo(second.toLowerCase()));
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
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Filter by category',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            for (final category in categories)
              ListTile(
                leading: CategoryBadge(
                  iconName: catalogue.iconNameFor(categoryName: category),
                  size: 40,
                ),
                title: Text(category),
                trailing: _categoryName == category
                    ? const Icon(Icons.check, color: _primaryGreen)
                    : null,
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
        title: const Text('Delete expense?'),
        content: Text('Remove "${expense.itemName}" from your expenses?'),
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
      await _expenseService.deleteExpense(expense.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Expense deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to delete expense.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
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
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openExpenseEditor,
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: StreamBuilder<List<Expense>>(
        stream: _expensesStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _ListMessage('Unable to load expenses.');
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allExpenses = snapshot.data!;

          if (allExpenses.isEmpty) {
            return const _ListMessage(
              'No expenses recorded yet.\n'
              'Add your first purchase to start tracking.',
            );
          }

          final expenses = _applyFilters(allExpenses);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search by item name',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close),
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE0E5DE)),
                    ),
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
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${expenses.length} of ${allExpenses.length} expenses'
                          '  -  RM ${Expense.totalOf(expenses).toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _clearFilters,
                        child: const Text('Clear all'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: expenses.isEmpty
                    ? _ListMessage(
                        _query.isNotEmpty
                            ? 'No expenses match your search.'
                            : 'No expenses match your filters.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: expenses.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final expense = expenses[index];
                          final iconName = catalogue.iconNameFor(
                            categoryId: expense.categoryId,
                            categoryName: expense.categoryName,
                          );
                          return _ExpenseCard(
                            expense: expense,
                            categoryIconName: iconName,
                            onTap: () =>
                                _openExpenseDetails(expense, iconName),
                            onEdit: () => _openExpenseEditor(expense),
                            onDelete: () => _deleteExpense(expense),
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: FilterChip(
              avatar: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(rangeLabel, overflow: TextOverflow.ellipsis),
              selected: dateRange != null,
              selectedColor: const Color(0xFFE2EEE5),
              showCheckmark: false,
              onSelected: (_) => onPickDateRange(),
              onDeleted: dateRange == null ? null : onClearDateRange,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilterChip(
              avatar: const Icon(Icons.category_outlined, size: 18),
              label: Text(
                categoryName ?? 'Category',
                overflow: TextOverflow.ellipsis,
              ),
              selected: categoryName != null,
              selectedColor: const Color(0xFFE2EEE5),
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
    return Card(
      child: ListTile(
        leading: CategoryBadge(iconName: categoryIconName),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: expense.itemName),
              // The expense's source used to be the avatar icon; a small
              // receipt mark keeps that information next to the name.
              if (expense.source == ExpenseSource.receipt)
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.receipt_long_outlined,
                      size: 15,
                      color: Colors.grey,
                    ),
                  ),
                ),
            ],
          ),
        ),
        isThreeLine: true,
        subtitle: Text(
          '${expense.categoryName}\n${formatExpenseDateTime(expense)}'
          '${expense.quantity > 1 ? ' - x${expense.quantity}' : ''}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'RM ${expense.totalAmount.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

class _ListMessage extends StatelessWidget {
  const _ListMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
