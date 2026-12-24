import 'package:flutter/material.dart';

import '../models/category_catalogue.dart';
import '../services/category_recheck.dart';
import '../services/category_service.dart';
import '../services/expense_service.dart';
import '../services/budget_summary.dart' show formatRinggit;
import '../utils/expense_format.dart' show formatExpenseDate;
import 'ui/ui.dart';

/// After the administrator adds a category or a keyword, offers to move the
/// student's past expenses that now fit another category better. Nothing is
/// moved without the student's say. Quiet when there is nothing to offer or
/// when anything cannot be read.
Future<void> offerCategoryRecheck(
  BuildContext context, {
  required String studentId,
  ExpenseService? expenseService,
  CategoryRecheckStore store = const CategoryRecheckStore(),
}) async {
  final List<CategoryMove> moves;
  final CategoryCatalogue catalogue;
  try {
    final service = expenseService ?? ExpenseService();
    catalogue = CategoryCatalogue.fromStored(
      await CategoryService().fetchCategories(),
    );
    moves = CategoryRecheck.find(
      expenses: await service.fetchStudentExpenses(studentId),
      catalogue: catalogue,
      declined: await store.declined(studentId),
    );
  } catch (_) {
    return;
  }
  if (moves.isEmpty || !context.mounted) return;

  final chosen = await showCategoryRecheckSheet(
    context,
    moves: moves,
    catalogue: catalogue,
  );
  if (chosen == null) return; // "Not now": asked again next time.

  final left = moves
      .where((move) => !chosen.contains(move.expense.id))
      .map((move) => move.declineKey);
  await store.decline(studentId, left);

  final selected = moves.where((move) => chosen.contains(move.expense.id));
  if (selected.isEmpty) return;
  try {
    await (expenseService ?? ExpenseService()).moveToCategories([
      for (final move in selected)
        (expense: move.expense, category: move.target),
    ]);
    if (!context.mounted) return;
    showAppMessage(
      context,
      selected.length == 1
          ? '1 expense moved to its new category.'
          : '${selected.length} expenses moved to their new categories.',
    );
  } catch (_) {
    if (!context.mounted) return;
    showAppMessage(
      context,
      'Unable to move the expenses. Please try again later.',
      isError: true,
    );
  }
}

/// Shows the expenses that could move, grouped by the new category, all
/// ticked. Returns the ids the student wants moved, or null for "Not now".
Future<Set<String>?> showCategoryRecheckSheet(
  BuildContext context, {
  required List<CategoryMove> moves,
  required CategoryCatalogue catalogue,
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _RecheckSheet(moves: moves, catalogue: catalogue),
  );
}

class _RecheckSheet extends StatefulWidget {
  const _RecheckSheet({required this.moves, required this.catalogue});

  final List<CategoryMove> moves;
  final CategoryCatalogue catalogue;

  @override
  State<_RecheckSheet> createState() => _RecheckSheetState();
}

class _RecheckSheetState extends State<_RecheckSheet> {
  late final Set<String> _selected = {
    for (final move in widget.moves) move.expense.id,
  };

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<CategoryMove>>{};
    for (final move in widget.moves) {
      groups.putIfAbsent(move.target.categoryId, () => []).add(move);
    }

    return SheetBody(
      children: [
        const SheetHeader(
          icon: Icons.drive_file_move_rounded,
          title: 'Some past expenses fit better',
          subtitle:
              'Your categories were updated. Choose which expenses to move; '
              'your reports follow the new category.',
        ),
        const SizedBox(height: 14),
        for (final group in groups.values) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: GroupLabel(
              '${group.first.target.categoryName}  (${group.length})',
            ),
          ),
          for (final move in group)
            _MoveRow(
              move: move,
              selected: _selected.contains(move.expense.id),
              onChanged: (value) => setState(() {
                value == true
                    ? _selected.add(move.expense.id)
                    : _selected.remove(move.expense.id);
              }),
            ),
        ],
        const SizedBox(height: 16),
        GradientButton(
          label: _selected.isEmpty
              ? 'Move none'
              : 'Move ${_selected.length} selected',
          icon: Icons.check_circle_rounded,
          onPressed: () => Navigator.pop(context, Set<String>.of(_selected)),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
      ],
    );
  }
}

class _MoveRow extends StatelessWidget {
  const _MoveRow({
    required this.move,
    required this.selected,
    required this.onChanged,
  });

  final CategoryMove move;
  final bool selected;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final expense = move.expense;
    return CheckboxListTile(
      value: selected,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        expense.itemName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700),
      ),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: expense.categoryName),
            const TextSpan(text: '  →  '),
            TextSpan(
              text: move.target.categoryName,
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            TextSpan(text: '\n${formatExpenseDate(expense.dateTime)}'),
          ],
        ),
        style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
      ),
      secondary: Text(
        formatRinggit(expense.totalAmount),
        style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800),
      ),
    );
  }
}
