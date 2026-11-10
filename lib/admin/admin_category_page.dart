import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';
import 'admin_messages.dart';
import 'admin_theme.dart';
import 'category_detail_sheet.dart';
import 'category_form_sheet.dart';

/// UCD011 Create, UCD012 View, UCD013 Update and UCD014 Delete Category.
///
/// Keep the class name and the constructor parameters so the route table does
/// not have to change.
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

  /// True while a delete is running, so the list does not accept a second
  /// delete on the same category.
  bool _busy = false;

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
      _showMessage('$created default categories added.');
    } catch (_) {
      _showMessage(AdminMessages.seedFailure, isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
  }

  /// UCD011.
  Future<void> _createCategory() async {
    final saved = await showCategoryFormSheet(
      context,
      adminId: widget.adminId,
      categoryService: _categoryService,
    );
    if (saved == true) _showMessage(AdminMessages.createSuccess);
  }

  /// UCD013.
  Future<void> _updateCategory(Category category) async {
    final saved = await showCategoryFormSheet(
      context,
      adminId: widget.adminId,
      categoryService: _categoryService,
      category: category,
    );
    if (saved == true) _showMessage(AdminMessages.updateSuccess);
  }

  /// UCD012: the detail view, from which the administrator may edit or delete.
  Future<void> _openCategoryDetail(Category category) async {
    final action = await showCategoryDetailSheet(context, category: category);
    switch (action) {
      case CategoryDetailAction.edit:
        await _updateCategory(category);
      case CategoryDetailAction.delete:
        await _deleteCategory(category);
      case null:
        break;
    }
  }

  /// UCD014. The in-use check inside [CategoryService.deleteCategory] returns
  /// a yes or no answer only: no expense detail, count, student name or amount
  /// is ever shown here (SRS 2.3).
  Future<void> _deleteCategory(Category category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category'),
        content: const Text(AdminMessages.deleteConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await _categoryService.deleteCategory(category.categoryId);
      _showMessage(AdminMessages.deleteSuccess);
    } on CategoryInUseException {
      _showMessage(AdminMessages.categoryInUse, isError: true);
    } catch (_) {
      _showMessage(AdminMessages.deleteFailure, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _createCategory,
        backgroundColor: adminGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New category'),
      ),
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
                return const _Message(
                  icon: Icons.cloud_off_outlined,
                  text: AdminMessages.loadFailure,
                );
              }

              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final categories = snapshot.data!;
              if (categories.isEmpty) {
                return const _Message(
                  icon: Icons.category_outlined,
                  text: AdminMessages.emptyCatalogue,
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: categories.length + 1,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${categories.length} categories in the catalogue. '
                        'Tap one to see its detail.',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    );
                  }

                  final category = categories[index - 1];
                  return _CategoryCard(
                    category: category,
                    enabled: !_busy,
                    onTap: () => _openCategoryDetail(category),
                    onEdit: () => _updateCategory(category),
                    onDelete: () => _deleteCategory(category),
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

/// One row of the UCD012 list: icon, name and description.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.enabled,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final Category category;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: enabled ? onTap : null,
        leading: CircleAvatar(
          backgroundColor: adminGreen.withValues(alpha: 0.15),
          child: Icon(category.iconData, color: adminGreen),
        ),
        title: Text(
          category.categoryName,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          category.description.isEmpty
              ? 'No description'
              : category.description,
        ),
        trailing: PopupMenuButton<CategoryDetailAction>(
          enabled: enabled,
          tooltip: 'Category actions',
          onSelected: (action) {
            switch (action) {
              case CategoryDetailAction.edit:
                onEdit();
              case CategoryDetailAction.delete:
                onDelete();
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: CategoryDetailAction.edit,
              child: Text('Edit'),
            ),
            PopupMenuItem(
              value: CategoryDetailAction.delete,
              child: Text('Delete'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
