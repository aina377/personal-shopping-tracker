import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_category.dart';

/// Data access for the shared `categories` collection (SDD CategoryDA).
///
/// Only an administrator may write to this collection; students read it to
/// populate the expense category dropdown. The Firestore rules in
/// `firestore.rules` enforce that split.
class CategoryService {
  CategoryService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _categories =>
      _firestore.collection('categories');

  /// UCD012: the catalogue ordered by name.
  Stream<List<Category>> watchCategories() {
    return _categories.snapshots().map((snapshot) {
      final categories = snapshot.docs.map(Category.fromFirestore).toList()
        ..sort(
          (first, second) => first.categoryName.toLowerCase().compareTo(
            second.categoryName.toLowerCase(),
          ),
        );
      return categories;
    });
  }

  Future<List<Category>> fetchCategories() async {
    final snapshot = await _categories.get();
    return snapshot.docs.map(Category.fromFirestore).toList()
      ..sort(
        (first, second) => first.categoryName.toLowerCase().compareTo(
          second.categoryName.toLowerCase(),
        ),
      );
  }

  /// UCD011. Throws [DuplicateCategoryException] when the name already exists,
  /// which the UI reports as "This category already exists."
  Future<String> createCategory({
    required String adminId,
    required String categoryName,
    required String description,
    required String icon,
    List<String> keywords = const <String>[],
  }) async {
    final name = categoryName.trim();
    if (await _nameExists(name)) {
      throw const DuplicateCategoryException();
    }

    final document = _categories.doc();
    await document.set(
      Category(
        categoryId: document.id,
        adminId: adminId,
        categoryName: name,
        description: description.trim(),
        icon: icon,
        keywords: keywords,
        createdAt: null,
        updatedAt: null,
      ).toCreateData(),
    );
    return document.id;
  }

  /// UCD013.
  Future<void> updateCategory({
    required String categoryId,
    required String adminId,
    required String categoryName,
    required String description,
    required String icon,
    List<String> keywords = const <String>[],
  }) async {
    final name = categoryName.trim();
    if (await _nameExists(name, exceptCategoryId: categoryId)) {
      throw const DuplicateCategoryException();
    }

    await _categories
        .doc(categoryId)
        .update(
          Category(
            categoryId: categoryId,
            adminId: adminId,
            categoryName: name,
            description: description.trim(),
            icon: icon,
            keywords: keywords,
            createdAt: null,
            updatedAt: null,
          ).toUpdateData(),
        );
  }

  /// UCD014. A category still referenced by an expense cannot be deleted, so
  /// existing expense records stay consistent.
  Future<void> deleteCategory(String categoryId) async {
    if (await isCategoryInUse(categoryId)) {
      throw const CategoryInUseException();
    }
    await _categories.doc(categoryId).delete();
  }

  /// SDD 5.3.2.5.
  Future<bool> isCategoryInUse(String categoryId) async {
    final snapshot = await _firestore
        .collection('expenses')
        .where('categoryId', isEqualTo: categoryId)
        .limit(1)
        .get();
    return snapshot.docs.isNotEmpty;
  }

  /// Writes the 13 default categories the application shipped with, reusing
  /// their existing slugs as document IDs so older expenses keep their link.
  /// Categories that already exist are left untouched.
  Future<int> seedDefaultCategories({required String adminId}) async {
    final existing = await _categories.get();
    final existingIds = existing.docs.map((document) => document.id).toSet();
    final missing = Category.defaults
        .where((seed) => !existingIds.contains(seed.id))
        .toList();

    if (missing.isEmpty) return 0;

    final batch = _firestore.batch();
    for (final seed in missing) {
      batch.set(
        _categories.doc(seed.id),
        Category(
          categoryId: seed.id,
          adminId: adminId,
          categoryName: seed.name,
          description: seed.description,
          icon: seed.icon,
          createdAt: null,
          updatedAt: null,
        ).toCreateData(),
      );
    }
    await batch.commit();
    return missing.length;
  }

  Future<bool> _nameExists(String name, {String? exceptCategoryId}) async {
    // Compared in lower case, so "Pets" and "pets" cannot both exist. The
    // catalogue is small, so reading it all is cheaper than an index.
    final snapshot = await _categories.get();

    return snapshot.docs.any(
      (document) =>
          document.id != exceptCategoryId &&
          sameCategoryName(
            document.data()['categoryName']?.toString() ?? '',
            name,
          ),
    );
  }

  /// True when two category names are the same apart from letter case and
  /// surrounding or repeated spaces.
  static bool sameCategoryName(String first, String second) {
    String clean(String value) =>
        value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    return clean(first) == clean(second);
  }
}

class DuplicateCategoryException implements Exception {
  const DuplicateCategoryException();

  @override
  String toString() => 'This category already exists.';
}

class CategoryInUseException implements Exception {
  const CategoryInUseException();

  @override
  String toString() =>
      'This category is used by existing expenses and cannot be deleted.';
}
