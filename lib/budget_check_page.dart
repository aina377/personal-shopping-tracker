import 'package:flutter/material.dart';

import 'budget_page.dart';
import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'services/budget_service.dart';
import 'services/expense_service.dart';

class BudgetCheckPage extends StatefulWidget {
  const BudgetCheckPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<BudgetCheckPage> createState() => _BudgetCheckPageState();
}

class _BudgetCheckPageState extends State<BudgetCheckPage> {
  final BudgetService _budgetService = BudgetService();
  final ExpenseService _expenseService = ExpenseService();
  final ValueNotifier<List<_ShoppingListItem>> _items = ValueNotifier(const []);
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;
  late final Stream<List<Expense>> _expensesStream;

  @override
  void initState() {
    super.initState();
    _budgetsStream = _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.studentId,
    );
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
  }

  @override
  void dispose() {
    _items.dispose();
    super.dispose();
  }

  Future<void> _openBudgetPage() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => BudgetPage(studentId: widget.studentId),
      ),
    );
  }

  Future<void> _showItemEditor({int? index}) async {
    final existingItem = index == null ? null : _items.value[index];
    final itemNameController = TextEditingController(
      text: existingItem?.name ?? '',
    );
    final priceController = TextEditingController(
      text: existingItem?.price.toStringAsFixed(2) ?? '',
    );
    final quantityController = TextEditingController(
      text: '${existingItem?.quantity ?? 1}',
    );
    final formKey = GlobalKey<FormState>();

    final updatedItem = await showModalBottomSheet<_ShoppingListItem>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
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
                existingItem == null ? 'Add potential purchase' : 'Update item',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'This is a temporary list. It will not record an actual expense.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: itemNameController,
                decoration: const InputDecoration(
                  labelText: 'Item name',
                  prefixIcon: Icon(Icons.shopping_bag_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter an item name'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Price per item (RM)',
                  prefixIcon: Icon(Icons.payments_outlined),
                  prefixText: 'RM ',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final price = double.tryParse(value?.trim() ?? '');
                  return price == null || !price.isFinite || price <= 0
                      ? 'Enter a valid price greater than RM 0'
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quantity',
                  prefixIcon: Icon(Icons.numbers_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final quantity = int.tryParse(value?.trim() ?? '');
                  return quantity == null || quantity <= 0
                      ? 'Enter a quantity of at least 1'
                      : null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  final item = _ShoppingListItem(
                    name: itemNameController.text.trim(),
                    price: double.parse(priceController.text.trim()),
                    quantity: int.parse(quantityController.text.trim()),
                  );
                  Navigator.pop(context, item);
                },
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  existingItem == null ? 'Add to list' : 'Save changes',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    itemNameController.dispose();
    priceController.dispose();
    quantityController.dispose();

    if (updatedItem == null || !mounted) return;

    final items = List<_ShoppingListItem>.of(_items.value);
    if (index == null) {
      items.add(updatedItem);
    } else {
      items[index] = updatedItem;
    }
    _items.value = items;
  }

  void _removeItem(int index) {
    final items = List<_ShoppingListItem>.of(_items.value)..removeAt(index);
    _items.value = items;
  }

  void _resetList() {
    if (_items.value.isEmpty) return;
    _items.value = const [];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Check Purchase Budget'),
        actions: [
          ValueListenableBuilder<List<_ShoppingListItem>>(
            valueListenable: _items,
            builder: (context, items, child) {
              if (items.isEmpty) return const SizedBox.shrink();
              return TextButton(
                onPressed: _resetList,
                child: const Text('Reset'),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showItemEditor,
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: StreamBuilder<List<Budget>>(
        stream: _budgetsStream,
        builder: (context, budgetSnapshot) {
          if (budgetSnapshot.hasError) {
            return _LoadError(
              message: 'Unable to load your budget.\n\n${budgetSnapshot.error}',
            );
          }
          if (!budgetSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          return StreamBuilder<BudgetSettings?>(
            stream: _budgetSettingsStream,
            builder: (context, settingsSnapshot) {
              if (settingsSnapshot.hasError) {
                return _LoadError(
                  message:
                      'Unable to load active budget selection.\n\n${settingsSnapshot.error}',
                );
              }
              if (settingsSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final budget = Budget.activeBudgetFor(
                budgetSnapshot.data!,
                DateTime.now(),
                activeBudgetId: settingsSnapshot.data?.activeBudgetId,
              );
              if (budget == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 44,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Set and select a current budget before checking a potential purchase.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _openBudgetPage,
                          child: const Text('Set budget'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return StreamBuilder<List<Expense>>(
                stream: _expensesStream,
                builder: (context, expenseSnapshot) {
                  if (expenseSnapshot.hasError) {
                    return _LoadError(
                      message:
                          'Unable to load expenses.\n\n${expenseSnapshot.error}',
                    );
                  }
                  if (!expenseSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final totalSpent = expenseSnapshot.data!
                      .where((expense) => budget.isActiveOn(expense.dateTime))
                      .fold<double>(
                        0,
                        (total, expense) => total + expense.price,
                      );

                  return ValueListenableBuilder<List<_ShoppingListItem>>(
                    valueListenable: _items,
                    builder: (context, items, child) {
                      final potentialTotal = items.fold<double>(
                        0,
                        (total, item) => total + item.total,
                      );
                      final projectedTotal = totalSpent + potentialTotal;
                      final remaining = budget.amount - totalSpent;
                      final status = _budgetStatus(
                        projectedTotal,
                        budget.amount,
                      );

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        children: [
                          _BudgetCheckSummary(
                            budget: budget,
                            remaining: remaining,
                            potentialTotal: potentialTotal,
                            projectedTotal: projectedTotal,
                            status: status,
                          ),
                          const SizedBox(height: 24),
                          const Text(
                            'Temporary shopping list',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Closing or resetting this screen discards the list. No item here is saved as an expense.',
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 14),
                          if (items.isEmpty)
                            const _EmptyListCard()
                          else
                            ...items.asMap().entries.map((entry) {
                              final index = entry.key;
                              final item = entry.value;
                              return Card(
                                child: ListTile(
                                  title: Text(item.name),
                                  subtitle: Text(
                                    'RM ${item.price.toStringAsFixed(2)} x ${item.quantity}',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'RM ${item.total.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (value) {
                                          if (value == 'edit') {
                                            _showItemEditor(index: index);
                                          }
                                          if (value == 'delete') {
                                            _removeItem(index);
                                          }
                                        },
                                        itemBuilder: (context) => const [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Text('Edit'),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Delete'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      );
                    },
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

class _BudgetCheckSummary extends StatelessWidget {
  const _BudgetCheckSummary({
    required this.budget,
    required this.remaining,
    required this.potentialTotal,
    required this.projectedTotal,
    required this.status,
  });

  final Budget budget;
  final double remaining;
  final double potentialTotal;
  final double projectedTotal;
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'Safe' => const Color(0xFF547A65),
      'Warning' => Colors.orange.shade800,
      _ => Colors.red.shade700,
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$status projected spending',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Remaining now: RM ${remaining.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            'Potential purchases: RM ${potentialTotal.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white),
          ),
          const Divider(color: Colors.white54, height: 24),
          Text(
            'Projected: RM ${projectedTotal.toStringAsFixed(2)} / RM ${budget.amount.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyListCard extends StatelessWidget {
  const _EmptyListCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(Icons.shopping_cart_outlined, size: 36),
            SizedBox(height: 10),
            Text('No potential purchases added yet.'),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}

class _ShoppingListItem {
  const _ShoppingListItem({
    required this.name,
    required this.price,
    required this.quantity,
  });

  final String name;
  final double price;
  final int quantity;

  double get total => price * quantity;
}

String _budgetStatus(double total, double budgetAmount) {
  if (total > budgetAmount) return 'Exceeded';
  if (total / budgetAmount >= 0.8) return 'Warning';
  return 'Safe';
}
