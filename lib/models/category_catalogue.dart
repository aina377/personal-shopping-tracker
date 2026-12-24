import '../ocr/category_keywords.dart';
import 'app_category.dart';
import 'category_memory.dart';

/// The categories a student can pick from, as the administrator maintains them.
///
/// Every student screen reads the same `categories` collection the admin
/// screens write to, so a category the administrator adds, renames or gives a
/// new icon shows up for students too. When nothing is stored yet (the admin
/// has not opened the catalogue) or Firestore cannot be reached, the 13
/// seeded defaults are used so the app is never left without categories.
class CategoryCatalogue {
  CategoryCatalogue(this.categories);

  /// Falls back to the defaults when the stored list is empty.
  factory CategoryCatalogue.fromStored(List<Category> stored) {
    return stored.isEmpty ? defaults : CategoryCatalogue(stored);
  }

  static final CategoryCatalogue defaults = CategoryCatalogue(
    Category.defaultCategories,
  );

  final List<Category> categories;

  bool contains(String? categoryId) =>
      categoryId != null &&
      categories.any((category) => category.categoryId == categoryId);

  /// Looks a category up by its identifier first, then by name. The name is the
  /// fallback for expenses saved before identifiers were stored.
  Category? find({String? categoryId, String? categoryName}) {
    if (categoryId != null && categoryId.isNotEmpty) {
      for (final category in categories) {
        if (category.categoryId == categoryId) return category;
      }
    }
    final name = categoryName?.trim().toLowerCase();
    if (name != null && name.isNotEmpty) {
      for (final category in categories) {
        if (category.categoryName.toLowerCase() == name) return category;
      }
    }
    return null;
  }

  /// Icon name for an expense; an unknown category gets the generic icon.
  String iconNameFor({String? categoryId, String? categoryName}) {
    return find(categoryId: categoryId, categoryName: categoryName)?.icon ??
        CategoryIcons.fallbackName;
  }

  /// The category to pre-select for an item name, or null when nothing in the
  /// catalogue matches (the student then chooses).
  ///
  /// Every category can be suggested, not only the 13 defaults:
  ///  * a default category uses the built-in Malay and English keyword table;
  ///  * a category the administrator created matches on the words of its name
  ///    (so "Pets" catches "Pet shampoo");
  ///  * every category also matches the keywords the administrator listed.
  ///
  /// The longest matching keyword wins. A category that is not in the catalogue
  /// (for example a default the administrator deleted) is never suggested.
  ///
  /// [memory] is what the student chose before. A name the student has
  /// categorised already keeps that category; words the table does not know
  /// are matched against the student's earlier choices.
  String? suggest(String itemName, {CategoryMemory? memory}) {
    final fromKeywords = suggestCategoryId(itemName, _table);

    // A category the administrator added later fits better than whatever the
    // student chose before it existed, so it is not overruled by memory.
    final adminMatch =
        fromKeywords != null && !categoryKeywords.containsKey(fromKeywords);
    if (adminMatch) return fromKeywords;

    final remembered = memory?.exact(itemName);
    if (remembered != null && contains(remembered)) return remembered;
    if (fromKeywords != null) return fromKeywords;

    final byWords = memory?.byWords(itemName);
    return byWords != null && contains(byWords) ? byWords : null;
  }

  late final Map<String, List<String>> _table = _buildTable();

  Map<String, List<String>> _buildTable() {
    final byId = {
      for (final category in categories) category.categoryId: category,
    };
    final table = <String, List<String>>{};

    // Defaults first and in their declared order, so a catalogue holding only
    // the defaults behaves exactly like the built-in matcher.
    for (final entry in categoryKeywords.entries) {
      final category = byId[entry.key];
      if (category == null) continue;
      table[entry.key] = <String>[
        ...entry.value,
        ..._termsOf(category.keywords),
      ];
    }

    for (final category in categories) {
      if (table.containsKey(category.categoryId)) continue;
      table[category.categoryId] = <String>[
        ..._termsOf(_nameWords(category.categoryName)),
        ..._termsOf(category.keywords),
      ];
    }
    return table;
  }

  /// Words that say nothing about the kind of purchase.
  static const Set<String> _stopWords = <String>{
    'and',
    'the',
    'for',
    'dan',
    'untuk',
    'other',
    'others',
    'lain',
    'misc',
    'miscellaneous',
    'general',
    'item',
    'items',
    'new',
    'all',
  };

  /// The words of a category name that identify it, plus the whole name when it
  /// has several words ("Pet Care" also matches as a phrase).
  static List<String> _nameWords(String name) {
    final words = normaliseKeyword(name)
        .split(' ')
        .where((word) => word.length >= 3 && !_stopWords.contains(word))
        .toList();
    final phrase = normaliseKeyword(name);
    return <String>[...words, if (words.length > 1) phrase];
  }

  /// Normalises each term and adds its singular or plural form, so "pets"
  /// also matches "pet" and "vitamin" also matches "vitamins".
  static List<String> _termsOf(Iterable<String> raw) {
    final terms = <String>{};
    for (final value in raw) {
      final term = normaliseKeyword(value);
      if (term.isEmpty) continue;
      terms.add(term);
      if (term.contains(' ') || term.length < 3) continue;
      if (term.endsWith('s') && term.length > 3) {
        terms.add(term.substring(0, term.length - 1));
      } else if (!term.endsWith('s')) {
        terms.add('${term}s');
      }
    }
    return terms.toList(growable: false);
  }
}
