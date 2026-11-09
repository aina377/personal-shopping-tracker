/// A stable category identifier used by the current manual-entry fallback.
///
/// Categories will become shared Firestore records managed by an administrator.
/// These bootstrap values preserve the existing dropdown choices and give new
/// expense records a deterministic category ID until that management UI is
/// implemented and the catalogue is seeded by a trusted administrator.
class CategoryReference {
  const CategoryReference({required this.id, required this.name});

  final String id;
  final String name;

  static const bootstrap = <CategoryReference>[
    CategoryReference(id: 'food-beverages', name: 'Food & Beverages'),
    CategoryReference(id: 'transportation', name: 'Transportation'),
    CategoryReference(id: 'education', name: 'Education'),
    CategoryReference(id: 'telecommunications', name: 'Telecommunications'),
    CategoryReference(id: 'groceries', name: 'Groceries'),
    CategoryReference(id: 'personal-care', name: 'Personal Care'),
    CategoryReference(id: 'clothing', name: 'Clothing'),
    CategoryReference(id: 'online-shopping', name: 'Online Shopping'),
    CategoryReference(id: 'entertainment', name: 'Entertainment'),
    CategoryReference(id: 'health', name: 'Health'),
    CategoryReference(id: 'sports-hobbies', name: 'Sports & Hobbies'),
    CategoryReference(id: 'travel', name: 'Travel'),
    CategoryReference(id: 'accommodation', name: 'Accommodation'),
  ];

  static CategoryReference fromName(String name) {
    return bootstrap.firstWhere(
      (category) => category.name == name,
      orElse: () => const CategoryReference(
        id: 'uncategorized',
        name: 'Uncategorized',
      ),
    );
  }
}
