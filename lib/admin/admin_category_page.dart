import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';
import '../widgets/category_badge.dart';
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
  final TextEditingController _searchController = TextEditingController();
  late final Stream<List<Category>> _categoriesStream;

  /// Result of the one-time seeding, reported once the first build completes.
  Future<int>? _seeding;

  /// True while a delete is running, so the list does not accept a second
  /// delete on the same category.
  bool _busy = false;

  /// Trimmed, lower-case search text. Empty means no search.
  String _query = '';

  @override
  void initState() {
    super.initState();
    _categoriesStream = _categoryService.watchCategories();
    _seedOnFirstOpen();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
    showAdminMessage(context, message, isError: isError);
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
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.delete_outline,
            color: Colors.red.shade700,
            size: 28,
          ),
        ),
        title: const Text('Delete category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CategoryBadge(iconName: category.icon, size: 48),
            const SizedBox(height: 10),
            Text(
              category.categoryName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 10),
            const Text(
              AdminMessages.deleteConfirmation,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Delete'),
                  ),
                ),
              ],
            ),
          ],
        ),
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

  List<Category> _applySearch(List<Category> categories) {
    if (_query.isEmpty) return categories;
    return categories.where((category) {
      return category.categoryName.toLowerCase().contains(_query) ||
          category.description.toLowerCase().contains(_query);
    }).toList();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: adminBackground,
      appBar: AppBar(
        backgroundColor: adminBackground,
        title: const AdminAppBarTitle('Categories'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _createCategory,
        backgroundColor: adminGreen,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        icon: const Icon(Icons.add),
        label: const Text('New category'),
      ),
      body: FutureBuilder<int>(
        future: _seeding,
        builder: (context, seedSnapshot) {
          if (seedSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: adminGreen),
            );
          }

          return StreamBuilder<List<Category>>(
            stream: _categoriesStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const _StateMessage(
                  icon: Icons.cloud_off_outlined,
                  title: AdminMessages.loadFailure,
                );
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: adminGreen),
                );
              }

              final categories = snapshot.data!;
              if (categories.isEmpty) {
                return _StateMessage(
                  icon: Icons.category_outlined,
                  title: AdminMessages.emptyCatalogue,
                  message: 'Create the first category students can use.',
                  actionLabel: 'Create category',
                  onAction: _createCategory,
                );
              }

              final visible = _applySearch(categories);

              return Column(
                children: [
                  _SearchBar(
                    controller: _searchController,
                    hasText: _query.isNotEmpty,
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                    onClear: _clearSearch,
                  ),
                  _CountHeader(
                    shown: visible.length,
                    total: categories.length,
                    filtered: _query.isNotEmpty,
                  ),
                  Expanded(
                    child: visible.isEmpty
                        ? const _StateMessage(
                            icon: Icons.search_off_outlined,
                            title: 'No categories match your search.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                            itemCount: visible.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final category = visible[index];
                              return _CategoryCard(
                                category: category,
                                enabled: !_busy,
                                onTap: () => _openCategoryDetail(category),
                                onEdit: () => _updateCategory(category),
                                onDelete: () => _deleteCategory(category),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.hasText,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, {double width = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search categories',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: onClear,
                  icon: const Icon(Icons.close),
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: border(const Color(0xFFE0E5DE)),
          enabledBorder: border(const Color(0xFFE0E5DE)),
          focusedBorder: border(adminGreen, width: 2),
        ),
      ),
    );
  }
}

class _CountHeader extends StatelessWidget {
  const _CountHeader({
    required this.shown,
    required this.total,
    required this.filtered,
  });

  final int shown;
  final int total;
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final label = filtered
        ? '$shown of $total categories'
        : '$total ${total == 1 ? 'category' : 'categories'}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: adminInk,
            ),
          ),
          const Spacer(),
          const Icon(Icons.groups_outlined, size: 16, color: Colors.grey),
          const SizedBox(width: 5),
          const Text(
            'Shared with every student',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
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
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
          decoration: adminCardDecoration(),
          child: Row(
            children: [
              CategoryBadge(iconName: category.icon, size: 54),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            category.categoryName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: adminInk,
                            ),
                          ),
                        ),
                        if (category.isDefault) ...[
                          const SizedBox(width: 8),
                          const _DefaultChip(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      category.description.isEmpty
                          ? 'No description'
                          : category.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: category.description.isEmpty
                            ? Colors.grey.shade400
                            : Colors.grey.shade700,
                        fontSize: 12.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<CategoryDetailAction>(
                enabled: enabled,
                tooltip: 'Category actions',
                icon: const Icon(Icons.more_vert, color: Colors.grey),
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onSelected: (action) {
                  switch (action) {
                    case CategoryDetailAction.edit:
                      onEdit();
                    case CategoryDetailAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: CategoryDetailAction.edit,
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 20),
                        SizedBox(width: 12),
                        Text('Edit'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: CategoryDetailAction.delete,
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: Colors.red.shade700,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Delete',
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefaultChip extends StatelessWidget {
  const _DefaultChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: adminGreen.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'Default',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: adminGreenDeep,
        ),
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: adminGreen.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 42, color: adminGreen),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: adminInk,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add),
                label: Text(actionLabel!),
                style: FilledButton.styleFrom(
                  backgroundColor: adminGreen,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
