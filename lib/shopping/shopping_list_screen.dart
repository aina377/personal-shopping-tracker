import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';

import '../budget_page.dart';
import '../models/budget.dart';
import '../models/budget_settings.dart';
import '../models/expense.dart';
import '../models/shopping_list.dart';
import '../ocr/ocr_service.dart';
import '../ocr/receipt_parser.dart';
import '../services/budget_service.dart';
import '../services/budget_summary.dart';
import '../services/expense_service.dart';
import '../services/shopping_list_service.dart';
import '../widgets/ui/ui.dart';
import 'checkout_review_sheet.dart';
import 'purchase_check_result_card.dart';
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
    this.budgetsStream,
    this.budgetSettingsStream,
    this.expensesStream,
    this.itemsStream,
    super.key,
  });

  final String studentId;

  /// Injected only by tests and previews; the app streams these from
  /// Firestore.
  final Stream<List<Budget>>? budgetsStream;
  final Stream<BudgetSettings?>? budgetSettingsStream;
  final Stream<List<Expense>>? expensesStream;
  final Stream<List<ShoppingListItem>>? itemsStream;

  /// Optional image input for UCD021. The scan option is hidden while this is
  /// null, so the screen works with manual entry alone.
  final OcrService? ocrService;

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final BudgetService _budgetService = BudgetService();
  late final ExpenseService _expenseService = ExpenseService();
  late final ShoppingListService _shoppingListService = ShoppingListService();
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;
  late final Stream<List<Expense>> _expensesStream;
  late final Stream<List<ShoppingListItem>> _itemsStream;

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
    _itemsStream =
        widget.itemsStream ?? _shoppingListService.watchItems(widget.studentId);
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
    showAppMessage(context, message);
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
  }

  /// UCD023 alternative course: "Reset" clears the whole list, so it confirms
  /// first.
  Future<void> _resetList() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const GradientIconTile(
          icon: Icons.restart_alt_rounded,
          colors: AppColors.amber,
          size: 56,
          circle: true,
        ),
        title: const Text('Reset list?'),
        content: const Text(
          'Every planned purchase will be removed from the list. No recorded '
          'expense is affected.',
          textAlign: TextAlign.center,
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
  }

  /// Asks how the next item is entered. Only shown when an [OcrService] is
  /// available.
  Future<void> _showAddOptions() async {
    final useImage = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: SectionHeader('Add an item'),
              ),
              _SheetOption(
                icon: Icons.edit_note_rounded,
                colors: AppColors.iris,
                title: 'Enter item manually',
                onTap: () => Navigator.pop(context, false),
              ),
              _SheetOption(
                icon: Icons.document_scanner_rounded,
                colors: AppColors.cyanPair,
                title: 'Scan a price tag or checkout',
                onTap: () => Navigator.pop(context, true),
              ),
            ],
          ),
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

  /// UCD021 optional image input. A price tag or product label pre-fills the
  /// add form. Checkout screenshots (Shopee, Lazada, TikTok Shop) list every
  /// item: several screenshots can be chosen together, for example the item
  /// list and the payment details, and are read as one checkout.
  Future<void> _addItemFromImage() async {
    final ocrService = widget.ocrService;
    if (ocrService == null) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: SectionHeader(
                  'Choose an image',
                  subtitle:
                      'For an online checkout, choose the screenshot of the '
                      'items and the one of the payment details together.',
                ),
              ),
              _SheetOption(
                icon: Icons.photo_camera_rounded,
                colors: AppColors.sky,
                title: 'Take a photo',
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              _SheetOption(
                icon: Icons.photo_library_rounded,
                colors: AppColors.violet,
                title: 'Choose screenshots or photos',
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;

    final List<String> paths;
    try {
      final picker = ImagePicker();
      if (source == ImageSource.camera) {
        final picked = await picker.pickImage(source: source);
        paths = picked == null ? const [] : [picked.path];
      } else {
        final picked = await picker.pickMultiImage(limit: _maxScreenshots);
        paths = picked.take(_maxScreenshots).map((file) => file.path).toList();
      }
    } on PlatformException catch (error) {
      _showMessage(error.message ?? ShoppingMessages.itemNotAdded);
      return;
    }
    if (paths.isEmpty) return;

    // Each image is read on the device. One that cannot be read is skipped,
    // so one blurry screenshot does not lose the others.
    final texts = <List<String>>[];
    try {
      for (final path in paths) {
        try {
          texts.add(await ocrService.extractText(path));
        } on OcrUnreadableException {
          continue;
        }
      }
    } on OcrPermissionDeniedException catch (error) {
      _showMessage(error.toString());
      return;
    } catch (_) {
      _showMessage(ShoppingMessages.itemNotAdded);
      return;
    }
    if (!mounted) return;

    final checkout = CheckoutScanResult.merge(texts.map(parseCheckoutLines));
    if (checkout.items.isNotEmpty) {
      final drafts = await showCheckoutReviewSheet(
        context: context,
        result: checkout,
        screenshots: texts.length,
      );
      if (drafts == null) return;
      for (final draft in drafts) {
        await _addItem(draft, ShoppingItemInputMethod.image);
      }
      if (drafts.isNotEmpty) {
        _showMessage(
          '${drafts.length} ${drafts.length == 1 ? 'item' : 'items'} added '
          'to the list.',
        );
      }
      return;
    }

    await _addSingleScannedItem(
      texts.isEmpty ? null : parseSingleItemFromLines(texts.first),
    );
  }

  /// A price tag, a product label, or a checkout screenshot without item
  /// lines (only the total): one item pre-fills the add form.
  Future<void> _addSingleScannedItem(ScannedItem? scanned) async {
    if (scanned == null || scanned.price == null) {
      // Nothing usable was read, so the student continues with manual entry.
      _showMessage(ShoppingMessages.priceNotDetected);
    }
    if (!mounted) return;

    // More than one item was found: the student chooses one. They are never
    // added together automatically.
    if (scanned != null && scanned.alternatives.length >= 2) {
      final options = scanned.alternatives;
      final chosen = await showDialog<ScannedItem>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Several items found. Choose one.'),
          children: [
            for (final option in options)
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
      initialQuantity: scanned?.quantity,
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

  /// Screenshots read in one go; a checkout rarely needs more than two.
  static const int _maxScreenshots = 5;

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
            title: const AppPageTitle(
              'Check Purchase Budget',
              overline: 'Plan ahead',
            ),
            actions: [
              if (items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton.icon(
                    onPressed: _resetList,
                    icon: const Icon(Icons.restart_alt_rounded, size: 19),
                    label: const Text('Reset'),
                  ),
                ),
            ],
          ),
          floatingActionButton: GradientFab(
            label: 'Add item',
            icon: Icons.add_shopping_cart_rounded,
            onPressed: widget.ocrService == null
                ? _addItemManually
                : _showAddOptions,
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
              return Center(
                child: SingleChildScrollView(
                  child: EmptyState(
                    icon: Icons.savings_rounded,
                    colors: AppColors.amber,
                    title: 'No active budget',
                    message:
                        'Set a weekly or monthly budget first. The check '
                        'compares your planned items with the budget you '
                        'have left in that period.',
                    action: FilledButton.icon(
                      onPressed: _openBudgetPage,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Set budget'),
                    ),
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

                // Same spending figure as the dashboard and the Budget page.
                final totalSpent = BudgetSummary.of(
                  budget,
                  expenseSnapshot.data!,
                ).totalSpent;

                final estimate = PurchaseBudgetEstimate.calculate(
                  budgetAmount: budget.amount,
                  totalSpending: totalSpent,
                  items: items,
                );

                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    8,
                    20,
                    110 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    FadeSlideIn(
                      child: PurchaseCheckResultCard(
                        estimate: estimate,
                        budgetPeriod: budget.period,
                      ),
                    ),
                    const SizedBox(height: 26),
                    SectionHeader(
                      'Shopping list',
                      subtitle:
                          'This list is saved for your next trip. No item '
                          'here is recorded as an expense.',
                    ),
                    const SizedBox(height: 14),
                    if (items.isEmpty)
                      const _EmptyListCard()
                    else
                      for (var index = 0; index < items.length; index++)
                        FadeSlideIn(
                          key: ValueKey(items[index].itemId),
                          delay: FadeSlideIn.stagger(index),
                          child: _ShoppingItemTile(
                            position: index + 1,
                            item: items[index],
                            onEdit: () => _updateItem(items[index]),
                            onDelete: () => _deleteItem(items[index]),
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

/// One planned purchase in the list.
class _ShoppingItemTile extends StatelessWidget {
  const _ShoppingItemTile({
    required this.position,
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final int position;
  final ShoppingListItem item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 2, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '$position',
                style: TextStyle(
                  color: AppColors.primaryDeep,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.itemName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'RM ${item.price.toStringAsFixed(2)} x ${item.quantity}',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'RM ${item.total.toStringAsFixed(2)}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Item actions',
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
      ),
    );
  }
}

/// A choice inside the "add an item" bottom sheets.
class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.colors,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        onTap: onTap,
        shadow: const [],
        color: AppColors.surfaceAlt,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            GradientIconTile(icon: icon, colors: colors, size: 42, glow: false),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _EmptyListCard extends StatelessWidget {
  const _EmptyListCard();

  @override
  Widget build(BuildContext context) {
    return const SoftCard(
      padding: EdgeInsets.zero,
      child: EmptyState(
        icon: Icons.shopping_cart_rounded,
        title: ShoppingMessages.emptyList,
        compact: true,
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
      child: SingleChildScrollView(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: message,
          colors: AppColors.rose,
        ),
      ),
    );
  }
}
