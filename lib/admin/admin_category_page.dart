import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';

/// UCD011 to UCD014.
///
/// Phase 1 provides the catalogue seeding and the read-only list. Phase 2
/// (admin) adds the create, update and delete actions on top of it. Keep the
/// class name and the constructor parameters so the route table does not have
/// to change.
class AdminCategoryPage extends StatefulWidget {
  const AdminCategoryPage({required this.adminId, super.key});

  final String adminId;

  @override
  State<AdminCategoryPage> createState() => _AdminCategoryPageState();
}

class _AdminCategoryPageState extends State<AdminCategoryPage> {
  final CategoryService _categoryService = CategoryService();
  late final Stream<List<Category>> _categoriesStream;

  /// Result of the one-time seeding, reported once the first build completes.
  Future<int>? _seeding;

  @override
  void initState() {
    super.initState();
    _categoriesStream = _categoryService.watchCategories();
    _seedOnFirstOpen();
  }

  /// Writes the 13 default categories the first time an administrator opens
  /// this screen. Categories that already exist are left untouched, so this is
  /// safe to run on every open.
  Future<void> _seedOnFirstOpen() async {
    final seeding = _categoryService.seedDefaultCategories(
      adminId: widget.adminId,
    );
    setState(() => _seeding = seeding);

    try {
      final created = await seeding;
      if (!mounted || created == 0) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$created default categories added.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Connection error. Default categories could not be saved.\n$error',
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Categories')),
      body: FutureBuilder<int>(
        future: _seeding,
        builder: (context, seedSnapshot) {
          if (seedSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          return StreamBuilder<List<Category>>(
            stream: _categoriesStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _Message(
                  'Unable to load categories. Please try again.\n\n'
                  '${snapshot.error}',
                );
              }

              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final categories = snapshot.data!;
              if (categories.isEmpty) {
                return const _Message('No categories available.');
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: categories.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final category = categories[index];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Icon(category.iconData)),
                      title: Text(category.categoryName),
                      subtitle: category.description.isEmpty
                          ? null
                          : Text(category.description),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
