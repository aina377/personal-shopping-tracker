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
import '../ocr/product_code.dart';
import '../services/budget_service.dart';
import '../services/budget_summary.dart';
import '../services/duplicate_guard.dart';
import '../services/expense_service.dart';
import '../services/shopping_list_service.dart';
import '../utils/expense_format.dart' show formatExpenseDate;
import '../widgets/duplicate_dialogs.dart';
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

  // What the screen last showed, kept so a new item can be compared with the
  // list and with the spending that already counts in the budget.
  List<ShoppingListItem> _listNow = const [];
  List<Expense> _countedNow = const [];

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
    await _addUnlessRepeated([draft], ShoppingItemInputMethod.manual);
  }

  /// Compares [drafts] with the list and with the spending already recorded,
  /// asks about any repeat, then adds what is left.
  Future<void> _addUnlessRepeated(
    List<ShoppingItemDraft> drafts,
    ShoppingItemInputMethod inputMethod,
  ) async {
    if (drafts.isEmpty) return;
    var kept = await _withoutRepeats(drafts);
    if (kept == null) return;
    // Shipping, fees and discounts belong to the items of the same checkout.
    // When every item was skipped they would be left over on their own.
    if (!kept.any((draft) => !draft.isAdjustment)) kept = const [];
    if (kept.isEmpty) {
      _showMessage('Nothing was added.');
      return;
    }
    for (final draft in kept) {
      await _addItem(draft, inputMethod);
    }
    final added = kept.where((draft) => !draft.isAdjustment).length;
    if (drafts.length > 1) {
      _showMessage(
        '$added ${added == 1 ? 'item' : 'items'} added to the list.',
      );
    }
  }

  /// The drafts that are not repeats. A repeat is something already on the
  /// list (the same item code, or else the same name) or already recorded as
  /// an expense in this budget (the same name), which would count twice in the
  /// estimate or which the student may be buying again without meaning to.
  /// The price is not compared: the student wants to hear about the same item
  /// whatever it costs now. The item code, the number on a price tag or label
  /// or one the student typed, comes first because it names the product
  /// exactly. Returns null when the student closed the question.
  Future<List<ShoppingItemDraft>?> _withoutRepeats(
    List<ShoppingItemDraft> drafts, {
    String? ignoreId,
  }) async {
    // An item being edited is not a repeat of itself.
    final list = ignoreId == null
        ? _listNow
        : _listNow.where((item) => item.itemId != ignoreId).toList();
    const sameCode = 'on your list with the same item code';
    const sameItem = 'on your list';
    final repeats = <ShoppingItemDraft, String>{};
    for (final draft in drafts) {
      // Shipping, fees and discounts of a checkout are not items.
      if (draft.isAdjustment) continue;
      final withCode = DuplicateGuard.plannedWithCode(
        code: draft.referenceNumber,
        items: list,
      );
      if (withCode.isNotEmpty) {
        repeats[draft] = sameCode;
        continue;
      }
      final onList = DuplicateGuard.plannedOnList(
        name: draft.itemName,
        items: list,
        reference: draft.referenceNumber,
      );
      if (onList != null) {
        repeats[draft] = sameItem;
        continue;
      }
      final recorded = DuplicateGuard.plannedRecorded(
        name: draft.itemName,
        expenses: _countedNow,
      );
      if (recorded != null) {
        repeats[draft] = 'recorded on ${formatExpenseDate(recorded.dateTime)}';
      }
    }
    if (repeats.isEmpty) return drafts;

    final bool? skip;
    if (drafts.length == 1) {
      final draft = drafts.single;
      final where = repeats[draft]!;
      final String title;
      final String message;
      if (where == sameCode) {
        final earlier = DuplicateGuard.plannedWithCode(
          code: draft.referenceNumber,
          items: list,
        ).first;
        title = 'Already on your list';
        message =
            'The item code ${draft.referenceNumber} is already on your list '
            'as "${earlier.itemName}" at ${formatRinggit(earlier.price)}. Is '
            'this the same item?';
      } else if (where == sameItem) {
        final earlier = DuplicateGuard.plannedOnList(
          name: draft.itemName,
          items: list,
          reference: draft.referenceNumber,
        )!;
        title = 'Already on your list';
        message =
            '"${earlier.itemName}" is already on your list at '
            '${formatRinggit(earlier.price)}. Is this the same item?';
      } else {
        final earlier = DuplicateGuard.plannedRecorded(
          name: draft.itemName,
          expenses: _countedNow,
        )!;
        title = 'Already recorded';
        message =
            '"${earlier.itemName}" was already recorded as an expense on '
            '${formatExpenseDate(earlier.dateTime)} for '
            '${formatRinggit(earlier.totalAmount)}, and it counts in your '
            'budget. Is this the same item?';
      }
      skip = await showPlannedRepeatDialog(
        context,
        title: title,
        message: message,
      );
    } else {
      skip = await showPlannedRepeatDialog(
        context,
        title: 'Some items are repeated',
        message:
            'These are already on your list or recorded as expenses:\n'
            '${repeats.entries.map((e) => '• ${e.key.itemName} — ${e.value}').join('\n')}'
            '\n\nSkip them?',
        skipLabel: 'Skip them',
        addLabel: 'Add anyway',
      );
    }
    if (skip == null) return null;
    return skip
        ? [
            for (final draft in drafts)
              if (!repeats.containsKey(draft)) draft,
          ]
        : drafts;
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
        referenceNumber: draft.referenceNumber,
        isAdjustment: draft.isAdjustment,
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

    // Renaming an item, or giving it another code, can make it a copy of
    // another planned item or of something already bought.
    final changed =
        draft.itemName.trim() != item.itemName ||
        (draft.referenceNumber ?? '').trim() != (item.referenceNumber ?? '');
    if (changed) {
      final kept = await _withoutRepeats([draft], ignoreId: item.itemId);
      if (kept == null) return;
      if (kept.isEmpty) {
        _showMessage('Change not saved.');
        return;
      }
    }

    try {
      await _shoppingListService.updateItem(
        studentId: widget.studentId,
        itemId: item.itemId,
        itemName: draft.itemName,
        price: draft.price,
        quantity: draft.quantity,
        referenceNumber: draft.referenceNumber,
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
      await _addUnlessRepeated(drafts, ShoppingItemInputMethod.image);
      return;
    }

    // A price tag or product label often carries a barcode or item code,
    // which names the product exactly.
    // The bars are decoded first; the digits printed under them, or a
    // labelled code, are read from the text when the bars cannot be decoded.
    String? code;
    final reader = ocrService is BarcodeReader
        ? ocrService as BarcodeReader
        : null;
    if (reader != null) {
      for (final path in readPaths) {
        for (final value in await reader.readBarcodes(path)) {
          if (DuplicateGuard.isUsableReference(value)) {
            code = value;
            break;
          }
        }
        if (code != null) break;
      }
    }
    if (code == null) {
      for (final lines in texts) {
        code = findProductCode(lines);
        if (code != null) break;
      }
    }
    if (!mounted) return;

    await _addSingleScannedItem(
      itemCode: code,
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
  Future<void> _addSingleScannedItem(
    ScannedItem? scanned, {
    String? itemCode,
  }) async {
    if (scanned == null || scanned.price == null) {
      // Nothing usable was read, so the student continues with manual entry.
      _showMessage(ShoppingMessages.priceNotDetected);
    }
    if (!mounted) return;

    // With several items on the page the code may belong to any of them, so
    // it is only used when there was one.
    final code = scanned != null && scanned.alternatives.length >= 2
        ? null
        : itemCode;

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
      initialReference: code,
      scanNotice: scanned == null
          ? null
          : _scanNotice(scanned.itemName, scanned.price),
    );
    if (draft == null) return;

    await _addUnlessRepeated(
      [draft],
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
        _listNow = items;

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
              _countedNow = const [];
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

                _countedNow = BudgetSummary.expensesInPeriod(
                  budget,
                  expenseSnapshot.data!,
                ).toList();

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
    // Shipping, fees and discounts are part of the calculation, not things to
    // buy, so they sit under the items and are not counted or numbered.
    final planned = items.where((item) => !item.isAdjustment).toList();
    final adjustments = items.where((item) => item.isAdjustment).toList();

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupLabel(
            'Shopping list',
            trailing: items.isEmpty
                ? null
                : Text(
                    '${planned.length} ${planned.length == 1 ? 'item' : 'items'}'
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
                      for (var index = 0; index < planned.length; index++) ...[
                        if (index > 0) const Divider(indent: 66, endIndent: 16),
                        FadeSlideIn(
                          key: ValueKey(planned[index].itemId),
                          delay: FadeSlideIn.stagger(index),
                          offset: const Offset(18, 0),
                          child: _ShoppingItemRow(
                            position: index + 1,
                            item: planned[index],
                            onEdit: () => _updateItem(planned[index]),
                            onDelete: () => _deleteItem(planned[index]),
                          ),
                        ),
                      ],
                      for (final adjustment in adjustments) ...[
                        if (planned.isNotEmpty)
                          const Divider(indent: 16, endIndent: 16),
                        _AdjustmentRow(
                          key: ValueKey('adjustment-${adjustment.itemId}'),
                          item: adjustment,
                          onDelete: () => _deleteItem(adjustment),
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

/// Shipping, fees or a discount read from a checkout. It is in the
/// calculation but is not an item, so it has no number and no edit form; a
/// swipe to the left removes it.
class _AdjustmentRow extends StatelessWidget {
  const _AdjustmentRow({super.key, required this.item, required this.onDelete});

  final ShoppingListItem item;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final reduction = item.total < 0;
    return Dismissible(
      key: ValueKey('swipe-${item.itemId}'),
      direction: DismissDirection.endToStart,
      background: const DecoratedBox(
        decoration: BoxDecoration(gradient: AppGradients.danger),
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: Icon(Icons.delete_outline_rounded, color: Colors.white),
          ),
        ),
      ),
      confirmDismiss: (_) async {
        HapticFeedback.mediumImpact();
        await onDelete();
        return false;
      },
      child: Material(
        color: AppColors.isDark ? const Color(0xFF181A35) : AppColors.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  reduction
                      ? Icons.local_offer_outlined
                      : Icons.local_shipping_outlined,
                  size: 19,
                  color: AppColors.primaryDeep,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.itemName,
                      style: TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Not an item. Added to the total only.',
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
                reduction
                    ? '-${formatRinggit(-item.total)}'
                    : formatRinggit(item.total),
                style: TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  letterSpacing: -0.2,
                ),
              ),
            ],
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
