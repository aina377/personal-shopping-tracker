import 'package:flutter/material.dart';

import 'add_expense_page.dart';
import 'expense_detail_page.dart';
import 'models/expense.dart';
import 'services/expense_service.dart';

const Color _primaryGreen = Color(0xFF547A65);

/// UCD008 View Expense, with the date range and category filters from
/// alternative course 1.3.
class ExpenseListPage extends StatefulWidget {
  const ExpenseListPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<ExpenseListPage> createState() => _ExpenseListPageState();
}

class _ExpenseListPageState extends State<ExpenseListPage> {
  final ExpenseService _expenseService = ExpenseService();
  late final Stream<List<Expense>> _expensesStream;

  DateTimeRange? _dateRange;
  String? _categoryName;

  @override
  void initState() {
    super.initState();
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
  }

  bool get _hasFilter => _dateRange != null || _categoryName != null;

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

  Future<void> _pickCategory(List<String> categories) async {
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
    setState(() {
      _dateRange = null;
      _categoryName = null;
    });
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

  void _openExpenseDetails(Expense expense) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => ExpenseDetailPage(
          expense: expense,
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
              _FilterBar(
                dateRange: _dateRange,
                categoryName: _categoryName,
                onPickDateRange: _pickDateRange,
                onPickCategory: () =>
                    _pickCategory(_usedCategories(allExpenses)),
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
                    ? const _ListMessage('No expenses match your filters.')
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: expenses.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final expense = expenses[index];
                          return _ExpenseCard(
                            expense: expense,
                            onTap: () => _openExpenseDetails(expense),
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
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final Expense expense;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(
            expense.source == ExpenseSource.receipt
                ? Icons.receipt_long_outlined
                : Icons.shopping_bag_outlined,
          ),
        ),
        title: Text(expense.itemName),
        subtitle: Text(
          '${expense.categoryName} - ${formatExpenseDate(expense.dateTime)}'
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
