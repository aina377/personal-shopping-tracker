import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_category.dart';
import '../models/category_catalogue.dart';
import '../models/expense.dart';

/// An expense that a category the administrator added (or a keyword the
/// administrator added) fits better than the one it was saved with.
class CategoryMove {
  const CategoryMove({required this.expense, required this.target});

  final Expense expense;
  final Category target;

  /// Remembers that the student left this expense where it was.
  String get declineKey =>
      CategoryRecheck.declineKey(expense, target.categoryId);
}

/// Finds saved expenses that the administrator's categories and keywords now
/// fit better. It only looks; the student decides what is moved, because a
/// move changes the totals of past reports.
class CategoryRecheck {
  const CategoryRecheck._();

  static String declineKey(Expense expense, String categoryId) =>
      '${expense.id}|$categoryId';

  /// An expense is offered only when the administrator's work changed the
  /// answer: the suggestion with the catalogue as it is now differs from the
  /// suggestion with the built-in words alone, and from what the expense has.
  ///
  /// Payments recorded for a fixed expense are left out; they follow the fixed
  /// expense, not their own name. [declined] holds the keys of expenses the
  /// student chose to leave where they are.
  static List<CategoryMove> find({
    required Iterable<Expense> expenses,
    required CategoryCatalogue catalogue,
    Set<String> declined = const <String>{},
  }) {
    final builtIn = CategoryCatalogue.defaults;
    final moves = <CategoryMove>[];

    for (final expense in expenses) {
      if (expense.source == ExpenseSource.fixed) continue;

      final suggested = catalogue.suggest(expense.itemName);
      if (suggested == null || suggested == expense.categoryId) continue;
      if (suggested == builtIn.suggest(expense.itemName)) continue;
      if (declined.contains(declineKey(expense, suggested))) continue;

      final target = catalogue.find(categoryId: suggested);
      if (target == null) continue;
      moves.add(CategoryMove(expense: expense, target: target));
    }

    moves.sort((a, b) {
      final byCategory = a.target.categoryName.toLowerCase().compareTo(
        b.target.categoryName.toLowerCase(),
      );
      return byCategory != 0
          ? byCategory
          : Expense.compareNewestFirst(a.expense, b.expense);
    });
    return moves;
  }
}

/// The expenses a student chose to leave in their category, kept on the phone.
class CategoryRecheckStore {
  const CategoryRecheckStore();

  static String _key(String studentId) =>
      'category_recheck_declined_$studentId';

  Future<Set<String>> declined(String studentId) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return (preferences.getStringList(_key(studentId)) ?? const <String>[])
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> decline(String studentId, Iterable<String> keys) async {
    if (keys.isEmpty) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      final all = <String>{
        ...(preferences.getStringList(_key(studentId)) ?? const <String>[]),
        ...keys,
      };
      await preferences.setStringList(_key(studentId), all.toList());
    } catch (_) {
      // The student is simply asked again next time.
    }
  }
}
