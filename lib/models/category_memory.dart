import 'expense.dart';

/// What the student has already told the app about categories.
///
/// The keyword table can never know every product there is. When a name is not
/// in it, the category the student chose for the same name (or for the same
/// words) before is the best guess there is, so the app learns from the
/// expenses already saved. Everything stays on the phone: it only reads the
/// student's own expenses.
class CategoryMemory {
  CategoryMemory._(this._byName, this._byWord);

  /// Nothing learned yet.
  static final CategoryMemory empty = CategoryMemory._(
    const <String, String>{},
    const <String, Map<String, int>>{},
  );

  /// The category of each earlier name; the newest expense wins.
  final Map<String, String> _byName;

  /// For each word, how many times each category was chosen for it.
  final Map<String, Map<String, int>> _byWord;

  /// A word must have been seen at least this often, and with one category in
  /// at least this share of the cases, before it decides a category alone.
  static const int _minimumSightings = 2;
  static const double _minimumShare = 0.75;

  static const Set<String> _ignoredWords = <String>{
    'and',
    'dan',
    'the',
    'for',
    'with',
    'set',
    'pack',
    'pcs',
    'biji',
    'botol',
    'bil',
  };

  factory CategoryMemory.fromExpenses(Iterable<Expense> expenses) {
    final usable =
        expenses
            .where(
              (expense) =>
                  expense.categoryId.isNotEmpty &&
                  expense.categoryId != 'uncategorized' &&
                  _key(expense.itemName).isNotEmpty,
            )
            .toList()
          ..sort((a, b) => b.dateTime.compareTo(a.dateTime));

    final byName = <String, String>{};
    final byWord = <String, Map<String, int>>{};
    for (final expense in usable) {
      byName.putIfAbsent(_key(expense.itemName), () => expense.categoryId);
      for (final word in _words(expense.itemName)) {
        final counts = byWord.putIfAbsent(word, () => <String, int>{});
        counts[expense.categoryId] = (counts[expense.categoryId] ?? 0) + 1;
      }
    }
    return CategoryMemory._(byName, byWord);
  }

  /// The category last chosen for exactly this name, ignoring case and
  /// punctuation.
  String? exact(String itemName) => _byName[_key(itemName)];

  /// The category the words of [itemName] point to, when they point clearly to
  /// one. A single earlier choice is not enough to decide for a whole word.
  String? byWords(String itemName) {
    final votes = <String, int>{};
    for (final word in _words(itemName)) {
      final counts = _byWord[word];
      if (counts == null) continue;
      final total = counts.values.fold<int>(0, (sum, count) => sum + count);
      if (total < _minimumSightings) continue;

      final top = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
      if (top.value / total < _minimumShare) continue;
      votes[top.key] = (votes[top.key] ?? 0) + top.value;
    }
    if (votes.isEmpty) return null;
    return votes.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  static String _key(String name) =>
      name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static Iterable<String> _words(String name) {
    return name
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where(
          (word) =>
              word.length >= 3 &&
              !_ignoredWords.contains(word) &&
              !RegExp(r'^\d+$').hasMatch(word),
        )
        .toSet();
  }
}
