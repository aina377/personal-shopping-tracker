import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../budget_page.dart';
import '../models/budget.dart';
import '../models/budget_settings.dart';
import '../models/expense.dart';
import '../models/shopping_list.dart';
import '../ocr/ocr_service.dart';
import '../services/budget_service.dart';
import '../services/expense_service.dart';
import '../services/shopping_list_service.dart';
import 'shopping_item_editor.dart';
import 'shopping_messages.dart';

/// Check Purchase Budget and the persistent pre-purchase shopping list
/// (SRS UCD020 - UCD023).
///
/// Every planned item is stored in `shoppingLists/{studentId}/items`, so the
/// list survives closing the screen. Nothing here is written to `expenses`,
/// and the budget document is only read, never changed.
class ShoppingListScreen extends StatefulWidget {
  const ShoppingListScreen({
    required this.studentId,
    this.ocrService,
    super.key,
  });

  final String studentId;

  /// Optional image input for UCD021. The scan option is hidden while this is
  /// null, so the screen works with manual entry alone.
  final OcrService? ocrService;

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen> {
  final BudgetService _budgetService = BudgetService();
  final ExpenseService _expenseService = ExpenseService();
  final ShoppingListService _shoppingListService = ShoppingListService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;
  late final Stream<List<Expense>> _expensesStream;
  late final Stream<List<ShoppingListItem>> _itemsStream;

  /// Latest active budget and period spending, kept so the projection can be
  /// stored right after a write without waiting for a rebuild.
  Budget? _activeBudget;
  double _totalSpending = 0;

  @override
  void initState() {
    super.initState();
    _budgetsStream = _budgetService.watchStudentBudgets(widget.studentId);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.studentId,
    );
    _expensesStream = _expenseService.watchStudentExpenses(widget.studentId);
    _itemsStream = _shoppingListService.watchItems(widget.studentId);
  }

  Future<void> _openBudgetPage() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => BudgetPage(studentId: widget.studentId),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Mirrors the latest projection on the list document so `totalAmount`,
  /// `remainingBudget` and `budgetStatus` match the SDD data dictionary.
  ///
  /// The screen always recomputes the projection from the items stream, so a
  /// failure here never blocks the student and is never reported as a failure
  /// of the add, update or delete that already succeeded.
  Future<void> _persistEstimate() async {
    final budget = _activeBudget;
    if (budget == null) return;

    try {
      final items = await _shoppingListService.fetchItems(widget.studentId);
      await _shoppingListService.saveEstimate(
        studentId: widget.studentId,
        estimate: PurchaseBudgetEstimate.calculate(
          budgetAmount: budget.amount,
          totalSpending: _totalSpending,
          items: items,
        ),
      );
    } catch (_) {
      // Ignored on purpose: the stored projection only mirrors data the screen
      // already shows.
    }
  }

  /// UCD021 manual entry.
  Future<void> _addItemManually() async {
    final draft = await showShoppingItemEditor(context: context);
    if (draft == null) return;
    await _addItem(draft, ShoppingItemInputMethod.manual);
  }

  Future<void> _addItem(
    ShoppingItemDraft draft,
    ShoppingItemInputMethod inputMethod,
  ) async {
    try {
      await _shoppingListService.addItem(
        studentId: widget.studentId,
        itemName: draft.itemName,
        price: draft.price,
        quantity: draft.quantity,
        inputMethod: inputMethod,
      );
    } catch (_) {
      _showMessage(ShoppingMessages.itemNotAdded);
      return;
    }
    await _persistEstimate();
  }

  /// UCD022. Cancelling the sheet saves nothing.
  Future<void> _updateItem(ShoppingListItem item) async {
    final draft = await showShoppingItemEditor(
      context: context,
      existingItem: item,
    );
    if (draft == null) return;

    try {
      await _shoppingListService.updateItem(
        studentId: widget.studentId,
        itemId: item.itemId,
        itemName: draft.itemName,
        price: draft.price,
        quantity: draft.quantity,
      );
    } catch (_) {
      _showMessage(ShoppingMessages.itemNotUpdated);
      return;
    }
    await _persistEstimate();
  }

  /// UCD023. A planned purchase is removed immediately, without a confirmation
  /// dialog, because nothing recorded is lost.
  Future<void> _deleteItem(ShoppingListItem item) async {
    try {
      await _shoppingListService.deleteItem(
        studentId: widget.studentId,
        itemId: item.itemId,
      );
    } catch (_) {
      _showMessage(ShoppingMessages.itemNotRemoved);
      return;
    }
    await _persistEstimate();
  }

  /// UCD023 alternative course: "Reset" clears the whole list, so it confirms
  /// first.
  Future<void> _resetList() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset list?'),
        content: const Text(
          'Every planned purchase will be removed from the list. No recorded '
          'expense is affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _shoppingListService.resetList(widget.studentId);
    } catch (_) {
      _showMessage(ShoppingMessages.itemNotRemoved);
      return;
    }
    await _persistEstimate();
  }

  /// Asks how the next item is entered. Only shown when an [OcrService] is
  /// available.
  Future<void> _showAddOptions() async {
    final useImage = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Enter item manually'),
              onTap: () => Navigator.pop(context, false),
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Scan a price tag or label'),
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (useImage == null || !mounted) return;

    if (useImage) {
      await _addItemFromImage();
    } else {
      await _addItemManually();
    }
  }

  /// UCD021 optional image input: a price tag, product label or checkout
  /// screenshot is read on the device and pre-fills the add form.
  Future<void> _addItemFromImage() async {
    final ocrService = widget.ocrService;
    if (ocrService == null) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    ScannedItem? scanned;
    try {
      final picked = await ImagePicker().pickImage(source: source);
      if (picked == null) return;
      scanned = await ocrService.parseSingleItem(picked.path);
    } on OcrPermissionDeniedException catch (error) {
      _showMessage(error.toString());
      return;
    } on OcrUnreadableException {
      // Nothing could be read, so the student continues with manual entry.
      _showMessage(ShoppingMessages.priceNotDetected);
    } catch (_) {
      _showMessage(ShoppingMessages.itemNotAdded);
      return;
    }

    if (scanned != null && scanned.price == null) {
      _showMessage(ShoppingMessages.priceNotDetected);
    }
    if (!mounted) return;

    // More than one item was found: the student chooses one. They are never
    // added together automatically.
    if (scanned != null && scanned.alternatives.length >= 2) {
      final chosen = await showDialog<ScannedItem>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Several items found. Choose one.'),
          children: [
            for (final option in scanned!.alternatives)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, option),
                child: Text(
                  '${option.itemName} - RM ${option.price?.toStringAsFixed(2)}',
                ),
              ),
          ],
        ),
      );
      if (chosen == null || !mounted) return;
      scanned = chosen;
    }

    final draft = await showShoppingItemEditor(
      context: context,
      initialName: scanned?.itemName,
      initialPrice: scanned?.price,
      scanNotice: scanned == null
          ? null
          : _scanNotice(scanned.itemName, scanned.price),
    );
    if (draft == null) return;

    await _addItem(
      draft,
      scanned == null
          ? ShoppingItemInputMethod.manual
          : ShoppingItemInputMethod.image,
    );
  }

  String? _scanNotice(String name, double? price) {
    if (name.isEmpty && price == null) {
      return 'Name and price could not be detected. Please enter them.';
    }
    if (name.isEmpty) {
      return 'Item name could not be detected. Please enter it.';
    }
    return 'Check the name, price and quantity before adding to the list.';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ShoppingListItem>>(
      stream: _itemsStream,
      builder: (context, itemsSnapshot) {
        final items = itemsSnapshot.data ?? const <ShoppingListItem>[];

        return Scaffold(
          appBar: AppBar(
            title: const Text('Check Purchase Budget'),
            actions: [
              if (items.isNotEmpty)
                TextButton(onPressed: _resetList, child: const Text('Reset')),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: widget.ocrService == null
                ? _addItemManually
                : _showAddOptions,
            icon: const Icon(Icons.add),
            label: const Text('Add item'),
          ),
          body: itemsSnapshot.hasError
              ? const _LoadError(message: ShoppingMessages.connectionError)
              : _buildBudgetCheck(items, itemsLoaded: itemsSnapshot.hasData),
        );
      },
    );
  }

  /// UCD020: reads the active budget and the spending already recorded in that
  /// budget period, then projects the planned purchases on top of it.
  Widget _buildBudgetCheck(
    List<ShoppingListItem> items, {
    required bool itemsLoaded,
  }) {
    return StreamBuilder<List<Budget>>(
      stream: _budgetsStream,
      builder: (context, budgetSnapshot) {
        if (budgetSnapshot.hasError) {
          return const _LoadError(message: ShoppingMessages.connectionError);
        }
        if (!budgetSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        return StreamBuilder<BudgetSettings?>(
          stream: _budgetSettingsStream,
          builder: (context, settingsSnapshot) {
            if (settingsSnapshot.hasError) {
              return const _LoadError(
                message: ShoppingMessages.connectionError,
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
              _activeBudget = null;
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
                  return const _LoadError(
                    message: ShoppingMessages.connectionError,
                  );
                }
                if (!expenseSnapshot.hasData || !itemsLoaded) {
                  return const Center(child: CircularProgressIndicator());
                }

                final totalSpent = Expense.totalOf(
                  expenseSnapshot.data!.where(
                    (expense) => budget.isActiveOn(expense.dateTime),
                  ),
                );
                _activeBudget = budget;
                _totalSpending = totalSpent;

                final estimate = PurchaseBudgetEstimate.calculate(
                  budgetAmount: budget.amount,
                  totalSpending: totalSpent,
                  items: items,
                );

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    _BudgetCheckSummary(estimate: estimate),
                    const SizedBox(height: 24),
                    const Text(
                      'Shopping list',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'This list is saved for your next trip. No item here is recorded as an expense.',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 14),
                    if (items.isEmpty)
                      const _EmptyListCard()
                    else
                      ...items.map(
                        (item) => Card(
                          child: ListTile(
                            title: Text(item.itemName),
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
                                    if (value == 'edit') _updateItem(item);
                                    if (value == 'delete') _deleteItem(item);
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
                        ),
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

class _BudgetCheckSummary extends StatelessWidget {
  const _BudgetCheckSummary({required this.estimate});

  final PurchaseBudgetEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final color = switch (estimate.status) {
      SpendingStatus.safe => const Color(0xFF547A65),
      SpendingStatus.warning => Colors.orange.shade800,
      SpendingStatus.exceeded => Colors.red.shade700,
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
            '${estimate.status.label} projected spending',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Remaining now: RM ${(estimate.budgetAmount - estimate.totalSpending).toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            'Potential purchases: RM ${estimate.potentialTotal.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            'Remaining after purchase: RM ${estimate.remainingBudget.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white),
          ),
          const Divider(color: Colors.white54, height: 24),
          Text(
            'Projected: RM ${estimate.projectedTotal.toStringAsFixed(2)} / RM ${estimate.budgetAmount.toStringAsFixed(2)}',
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
            Text(ShoppingMessages.emptyList),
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
