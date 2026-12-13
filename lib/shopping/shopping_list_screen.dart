import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, PlatformException;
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
      builder: (context) => AppDialog(
        icon: Icons.restart_alt_rounded,
        colors: AppColors.amber,
        title: 'Reset list?',
        message:
            'Every planned purchase will be removed from the list. No recorded '
            'expense is affected.',
        confirmLabel: 'Reset',
        onConfirm: () => Navigator.pop(context, true),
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
      isScrollControlled: true,
      builder: (context) => SheetBody(
        children: [
          const SheetHeader(
            icon: Icons.add_shopping_cart_rounded,
            title: 'Add an item',
            subtitle: 'Type it in, or let the phone read it from a picture.',
          ),
          const SizedBox(height: 16),
          SheetOption(
            icon: Icons.edit_note_rounded,
            colors: AppColors.iris,
            title: 'Enter item manually',
            onTap: () => Navigator.pop(context, false),
          ),
          SheetOption(
            icon: Icons.document_scanner_rounded,
            colors: AppColors.cyanPair,
            title: 'Scan a price tag or checkout',
            onTap: () => Navigator.pop(context, true),
          ),
        ],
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
      isScrollControlled: true,
      builder: (context) => SheetBody(
        children: [
          const SheetHeader(
            icon: Icons.image_search_rounded,
            title: 'Choose an image',
            subtitle:
                'For an online checkout, choose the screenshot of the items '
                'and the one of the payment details together.',
          ),
          const SizedBox(height: 16),
          SheetOption(
            icon: Icons.photo_camera_rounded,
            colors: AppColors.sky,
            title: 'Take a photo',
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          SheetOption(
            icon: Icons.photo_library_rounded,
            colors: AppColors.violet,
            title: 'Choose screenshots or photos',
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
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
    final readPaths = <String>[];
    try {
      for (final path in paths) {
        try {
          texts.add(await ocrService.extractText(path));
          readPaths.add(path);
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
      texts.isEmpty
          ? null
          : parseSingleItemFromLines(
              texts.first,
              mainPrice: ocrService is PrintedPriceReader
                  ? (ocrService as PrintedPriceReader).prominentPriceFor(
                      readPaths.first,
                    )
                  : null,
            ),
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
      final chosen = await showModalBottomSheet<ScannedItem>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SheetBody(
          children: [
            const SheetHeader(
              icon: Icons.checklist_rounded,
              title: 'Several items found. Choose one.',
            ),
            const SizedBox(height: 16),
            for (final option in options)
              SheetOption(
                icon: Icons.sell_rounded,
                title: option.itemName,
                subtitle: 'RM ${option.price?.toStringAsFixed(2)}',
                onTap: () => Navigator.pop(context, option),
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

        if (itemsSnapshot.hasError) {
          return _page(
            items: items,
            slivers: [
              _message(const _LoadError(ShoppingMessages.connectionError)),
            ],
          );
        }
        return _buildBudgetCheck(items, itemsLoaded: itemsSnapshot.hasData);
      },
    );
  }

  Widget _page({
    required List<ShoppingListItem> items,
    Widget? hero,
    required List<Widget> slivers,
  }) {
    return AuroraScrollPage(
      title: 'Check Purchase Budget',
      overline: 'Plan ahead',
      trailing: items.isEmpty
          ? null
          : GlassIconButton(
              icon: Icons.restart_alt_rounded,
              tooltip: 'Reset list',
              size: 42,
              onPressed: _resetList,
            ),
      hero: hero,
      // Room for the add button over the last item.
      bodyPadding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
      floatingActionButton: GradientFab(
        label: 'Add item',
        icon: Icons.add_shopping_cart_rounded,
        onPressed: widget.ocrService == null
            ? _addItemManually
            : _showAddOptions,
      ),
      slivers: slivers,
    );
  }

  Widget _message(Widget child) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Center(child: child),
    ),
  );

  /// UCD020: reads the active budget and the spending already recorded in that
  /// budget period, then projects the planned purchases on top of it.
  Widget _buildBudgetCheck(
    List<ShoppingListItem> items, {
    required bool itemsLoaded,
  }) {
    Widget failed() => _page(
      items: items,
      slivers: [_message(const _LoadError(ShoppingMessages.connectionError))],
    );
    Widget loading() => _page(
      items: items,
      slivers: [_message(const CircularProgressIndicator())],
    );

    return StreamBuilder<List<Budget>>(
      stream: _budgetsStream,
      builder: (context, budgetSnapshot) {
        if (budgetSnapshot.hasError) return failed();
        if (!budgetSnapshot.hasData) return loading();

        return StreamBuilder<BudgetSettings?>(
          stream: _budgetSettingsStream,
          builder: (context, settingsSnapshot) {
            if (settingsSnapshot.hasError) return failed();
            if (settingsSnapshot.connectionState == ConnectionState.waiting) {
              return loading();
            }

            final budget = Budget.activeBudgetFor(
              budgetSnapshot.data!,
              DateTime.now(),
              activeBudgetId: settingsSnapshot.data?.activeBudgetId,
            );
            if (budget == null) {
              return _page(
                items: items,
                hero: FadeSlideIn(
                  delay: const Duration(milliseconds: 60),
                  child: _NoBudgetHero(onSetBudget: _openBudgetPage),
                ),
                slivers: [_listSection(items, itemsLoaded: itemsLoaded)],
              );
            }

            return StreamBuilder<List<Expense>>(
              stream: _expensesStream,
              builder: (context, expenseSnapshot) {
                if (expenseSnapshot.hasError) return failed();
                if (!expenseSnapshot.hasData || !itemsLoaded) return loading();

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

                return _page(
                  items: items,
                  hero: FadeSlideIn(
                    delay: const Duration(milliseconds: 60),
                    child: PurchaseCheckHero(
                      estimate: estimate,
                      budgetPeriod: budget.period,
                    ),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: FadeSlideIn(
                        delay: const Duration(milliseconds: 120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            GroupLabel(
                              '${budget.period.label} budget breakdown',
                            ),
                            const SizedBox(height: 10),
                            PurchaseCheckBreakdown(estimate: estimate),
                            const SizedBox(height: 28),
                          ],
                        ),
                      ),
                    ),
                    _listSection(items, itemsLoaded: true),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  /// The saved list: a heading with its size and total, then the planned
  /// purchases in one card.
  Widget _listSection(
    List<ShoppingListItem> items, {
    required bool itemsLoaded,
  }) {
    final total = items.fold<double>(0, (sum, item) => sum + item.total);

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupLabel(
            'Shopping list',
            trailing: items.isEmpty
                ? null
                : Text(
                    '${items.length} ${items.length == 1 ? 'item' : 'items'}'
                    '  ·  ${formatRinggit(total)}',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              items.isEmpty
                  ? 'This list is saved for your next trip. No item here is '
                        'recorded as an expense.'
                  : 'Saved for your next trip, never recorded as an expense. '
                        'Tap an item to edit it, swipe it left to remove it.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!itemsLoaded)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            const _EmptyListCard()
          else
            SoftCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.lg),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      for (var index = 0; index < items.length; index++) ...[
                        if (index > 0) const Divider(indent: 66, endIndent: 16),
                        FadeSlideIn(
                          key: ValueKey(items[index].itemId),
                          delay: FadeSlideIn.stagger(index),
                          offset: const Offset(18, 0),
                          child: _ShoppingItemRow(
                            position: index + 1,
                            item: items[index],
                            onEdit: () => _updateItem(items[index]),
                            onDelete: () => _deleteItem(items[index]),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// No active budget yet: the check needs one to compare against.
class _NoBudgetHero extends StatelessWidget {
  const _NoBudgetHero({required this.onSetBudget});

  final VoidCallback onSetBudget;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              GradientIconTile(
                icon: Icons.savings_rounded,
                colors: [AppColors.spark, AppColors.lilac],
                size: 46,
              ),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                  'No active budget',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Set a weekly or monthly budget first. The check compares your '
            'planned items with the budget you have left in that period.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 13.5,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          HeroPillButton(label: 'Set budget', onPressed: onSetBudget),
        ],
      ),
    );
  }
}

/// One planned purchase. Tapping it edits it (UCD022); swiping it left
/// removes it at once (UCD023), since nothing recorded is lost.
class _ShoppingItemRow extends StatelessWidget {
  const _ShoppingItemRow({
    required this.position,
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final int position;
  final ShoppingListItem item;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final scanned = item.inputMethod == ShoppingItemInputMethod.image;

    return Dismissible(
      key: ValueKey('swipe-${item.itemId}'),
      direction: DismissDirection.endToStart,
      background: const DecoratedBox(
        decoration: BoxDecoration(gradient: AppGradients.danger),
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.delete_outline_rounded, color: Colors.white),
                SizedBox(width: 8),
                Text(
                  'Remove',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      confirmDismiss: (_) async {
        HapticFeedback.mediumImpact();
        await onDelete();
        // The row springs back; the live list removes it.
        return false;
      },
      child: Material(
        // Opaque, so the swipe background only shows where the row moved.
        color: AppColors.isDark ? const Color(0xFF181A35) : AppColors.surface,
        child: InkWell(
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: AppGradients.primary,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: AppShadows.glow(
                      AppColors.violetBright,
                      strength: 0.25,
                    ),
                  ),
                  child: Text(
                    '$position',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.itemName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (scanned) ...[
                            const SizedBox(width: 6),
                            const Tooltip(
                              message: 'Added from an image',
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
                        'RM ${item.price.toStringAsFixed(2)} × ${item.quantity}',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'RM ${item.total.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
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
        message: 'Tap "Add item" to plan what you want to buy.',
        compact: true,
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      title: message,
      colors: AppColors.rose,
    );
  }
}
