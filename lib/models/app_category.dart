import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Shared expense category managed by the administrator (SDD class 203).
///
/// Document IDs intentionally reuse the slugs that older expense records
/// already store in `categoryId` (for example `food-beverages`), so seeding the
/// `categories` collection does not orphan any existing expense.
class Category {
  const Category({
    required this.categoryId,
    required this.adminId,
    required this.categoryName,
    required this.description,
    required this.icon,
    required this.createdAt,
    required this.updatedAt,
  });

  final String categoryId;
  final String adminId;
  final String categoryName;
  final String description;
  final String icon;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  IconData get iconData => CategoryIcons.resolve(icon);

  factory Category.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return Category(
      categoryId: document.id,
      adminId: data['adminId']?.toString() ?? '',
      categoryName: data['categoryName']?.toString() ?? 'Uncategorized',
      description: data['description']?.toString() ?? '',
      icon: data['icon']?.toString() ?? CategoryIcons.fallbackName,
      createdAt: _asDate(data['createdAt']),
      updatedAt: _asDate(data['updatedAt']),
    );
  }

  Map<String, dynamic> toCreateData() {
    return <String, dynamic>{
      'adminId': adminId,
      'categoryName': categoryName,
      'description': description,
      'icon': icon,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toUpdateData() {
    return <String, dynamic>{
      'categoryName': categoryName,
      'description': description,
      'icon': icon,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// Catalogue seeded into Firestore the first time an administrator opens the
  /// category screen. The names match the dropdown the application shipped with.
  static const List<CategorySeed> defaults = <CategorySeed>[
    CategorySeed('food-beverages', 'Food & Beverages', 'Meals, drinks and cafe spending', 'restaurant'),
    CategorySeed('transportation', 'Transportation', 'Bus, e-hailing, fuel and parking', 'directions_bus'),
    CategorySeed('education', 'Education', 'Books, printing and academic materials', 'school'),
    CategorySeed('telecommunications', 'Telecommunications', 'Prepaid reloads, postpaid and internet', 'sim_card'),
    CategorySeed('groceries', 'Groceries', 'Daily household and kitchen supplies', 'local_grocery_store'),
    CategorySeed('personal-care', 'Personal Care', 'Skincare, toiletries and grooming', 'spa'),
    CategorySeed('clothing', 'Clothing', 'Clothes, shoes and accessories', 'checkroom'),
    CategorySeed('online-shopping', 'Online Shopping', 'Purchases from online marketplaces', 'shopping_cart'),
    CategorySeed('entertainment', 'Entertainment', 'Movies, games and subscriptions', 'movie'),
    CategorySeed('health', 'Health', 'Clinic visits, medicine and supplements', 'local_hospital'),
    CategorySeed('sports-hobbies', 'Sports & Hobbies', 'Gym, sports gear and hobby spending', 'sports_soccer'),
    CategorySeed('travel', 'Travel', 'Trips home and holiday travel', 'flight'),
    CategorySeed('accommodation', 'Accommodation', 'Rent, hostel fees and utilities', 'home_work'),
  ];

  /// Shown when an expense refers to a category the administrator deleted or
  /// that has not been seeded yet.
  static const Category unknown = Category(
    categoryId: 'uncategorized',
    adminId: '',
    categoryName: 'Uncategorized',
    description: '',
    icon: CategoryIcons.fallbackName,
    createdAt: null,
    updatedAt: null,
  );

  static DateTime? _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}

/// A default category definition used only for seeding.
class CategorySeed {
  const CategorySeed(this.id, this.name, this.description, this.icon);

  final String id;
  final String name;
  final String description;
  final String icon;
}

/// Maps the stored icon name onto a constant [IconData].
///
/// A constant lookup table is required because Flutter tree-shakes icon fonts
/// and cannot resolve icons built from runtime strings.
class CategoryIcons {
  const CategoryIcons._();

  static const String fallbackName = 'category';

  static const Map<String, IconData> available = <String, IconData>{
    'category': Icons.category_outlined,
    'restaurant': Icons.restaurant_outlined,
    'directions_bus': Icons.directions_bus_outlined,
    'school': Icons.school_outlined,
    'sim_card': Icons.sim_card_outlined,
    'local_grocery_store': Icons.local_grocery_store_outlined,
    'spa': Icons.spa_outlined,
    'checkroom': Icons.checkroom_outlined,
    'shopping_cart': Icons.shopping_cart_outlined,
    'movie': Icons.movie_outlined,
    'local_hospital': Icons.local_hospital_outlined,
    'sports_soccer': Icons.sports_soccer_outlined,
    'flight': Icons.flight_outlined,
    'home_work': Icons.home_work_outlined,
    'pets': Icons.pets_outlined,
    'card_giftcard': Icons.card_giftcard_outlined,
    'savings': Icons.savings_outlined,
    'build': Icons.build_outlined,
  };

  static IconData resolve(String name) {
    return available[name] ?? available[fallbackName]!;
  }
}
