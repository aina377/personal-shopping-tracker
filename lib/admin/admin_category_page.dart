import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';
import '../widgets/category_badge.dart';
import '../widgets/ui/ui.dart';
import 'admin_messages.dart';
import 'admin_theme.dart';
import 'category_detail_sheet.dart';
import 'category_form_sheet.dart';

/// UCD011 Create, UCD012 View, UCD013 Update and UCD014 Delete Category.
///
/// Keep the class name and the constructor parameters so the route table does
/// not have to change.
class AdminCategoryPage extends StatefulWidget {
  const AdminCategoryPage({
    required this.adminId,
    this.categoriesStream,
    super.key,
  });

  final String adminId;

  /// Injected only by tests and previews. The default categories are not
  /// seeded then, because seeding writes to Firestore.
  final Stream<List<Category>>? categoriesStream;

  @override
  State<AdminCategoryPage> createState() => _AdminCategoryPageState();
}

class _AdminCategoryPageState extends State<AdminCategoryPage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final CategoryService _categoryService = CategoryService();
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
    final injected = widget.categoriesStream;
    _categoriesStream = injected ?? _categoryService.watchCategories();
    if (injected == null) _seedOnFirstOpen();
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
        icon: const GradientIconTile(
          icon: Icons.delete_outline_rounded,
          colors: AppColors.rose,
          size: 58,
          circle: true,
        ),
        title: const Text('Delete category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CategoryBadge(iconName: category.icon, size: 40),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      category.categoryName,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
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
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      minimumSize: const Size.fromHeight(48),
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: adminBackground,
        floatingActionButton: GradientFab(
          label: 'New category',
          onPressed: _busy ? null : _createCategory,
        ),
        body: FutureBuilder<int>(
          future: _seeding,
          builder: (context, seedSnapshot) {
            if (seedSnapshot.connectionState == ConnectionState.waiting) {
              return const Column(
                children: [
                  _Header(total: null),
                  Expanded(
                    child: Center(
                      child: CircularProgressIndicator(color: adminPrimary),
                    ),
                  ),
                ],
              );
            }

            return StreamBuilder<List<Category>>(
              stream: _categoriesStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Column(
                    children: [
                      _Header(total: null),
                      Expanded(
                        child: _StateMessage(
                          icon: Icons.cloud_off_rounded,
                          title: AdminMessages.loadFailure,
                          colors: AppColors.rose,
                        ),
                      ),
                    ],
                  );
                }

                if (!snapshot.hasData) {
                  return const Column(
                    children: [
                      _Header(total: null),
                      Expanded(
                        child: Center(
                          child: CircularProgressIndicator(color: adminPrimary),
                        ),
                      ),
                    ],
                  );
                }

                final categories = snapshot.data!;
                if (categories.isEmpty) {
                  return Column(
                    children: [
                      const _Header(total: 0),
                      Expanded(
                        child: _StateMessage(
                          icon: Icons.category_rounded,
                          title: AdminMessages.emptyCatalogue,
                          message:
                              'Create the first category students can use.',
                          actionLabel: 'Create category',
                          onAction: _createCategory,
                        ),
                      ),
                    ],
                  );
                }

                final visible = _applySearch(categories);

                return Column(
                  children: [
                    _Header(
                      total: categories.length,
                      search: _SearchBar(
                        controller: _searchController,
                        hasText: _query.isNotEmpty,
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                        onClear: _clearSearch,
                      ),
                    ),
                    _CountHeader(
                      shown: visible.length,
                      total: categories.length,
                      filtered: _query.isNotEmpty,
                    ),
                    Expanded(
                      child: visible.isEmpty
                          ? const _StateMessage(
                              icon: Icons.search_off_rounded,
                              title: 'No categories match your search.',
                              colors: AppColors.amber,
                            )
                          : ListView.separated(
                              padding: EdgeInsets.fromLTRB(
                                20,
                                4,
                                20,
                                112 + MediaQuery.paddingOf(context).bottom,
                              ),
                              itemCount: visible.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final category = visible[index];
                                return FadeSlideIn(
                                  key: ValueKey(category.categoryId),
                                  delay: FadeSlideIn.stagger(index),
                                  child: _CategoryCard(
                                    category: category,
                                    enabled: !_busy,
                                    onTap: () => _openCategoryDetail(category),
                                    onEdit: () => _updateCategory(category),
                                    onDelete: () => _deleteCategory(category),
                                  ),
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
      ),
    );
  }
}

/// Midnight header with the back button, the title and the search field.
class _Header extends StatelessWidget {
  const _Header({required this.total, this.search});

  /// Null while the catalogue is loading.
  final int? total;
  final Widget? search;

  @override
  Widget build(BuildContext context) {
    return AdminHeader(
      radius: 30,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Back',
                  size: 44,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: AdminAppBarTitle('Categories', light: true),
                ),
                if (total != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.layers_rounded,
                          size: 15,
                          color: adminAccent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$total',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (search != null) ...[const SizedBox(height: 18), search!],
          ],
        ),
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
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      borderSide: BorderSide.none,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.md),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search categories',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded),
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: AppColors.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            borderSide: const BorderSide(color: adminAccent, width: 2),
          ),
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
      padding: const EdgeInsets.fromLTRB(22, 18, 20, 12),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: adminInk,
              letterSpacing: -0.2,
            ),
          ),
          const Spacer(),
          StatusPill(
            label: 'Shared with every student',
            color: adminPrimaryDeep,
            icon: Icons.groups_rounded,
            dense: true,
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
    final keywords = category.keywords.length;

    return SoftCard(
      onTap: enabled ? onTap : null,
      padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
      child: Row(
        children: [
          CategoryBadge(iconName: category.icon, size: 56),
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
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: adminInk,
                          letterSpacing: -0.2,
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
                        ? AppColors.hint
                        : AppColors.inkSoft,
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (keywords > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: AppColors.cyan,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$keywords keyword${keywords == 1 ? '' : 's'}',
                        style: const TextStyle(
                          color: AppColors.cyan,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          PopupMenuButton<CategoryDetailAction>(
            enabled: enabled,
            tooltip: 'Category actions',
            icon: Icon(Icons.more_vert_rounded, color: AppColors.muted),
            onSelected: (action) {
              switch (action) {
                case CategoryDetailAction.edit:
                  onEdit();
                case CategoryDetailAction.delete:
                  onDelete();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: CategoryDetailAction.edit,
                child: Row(
                  children: [
                    Icon(Icons.edit_rounded, size: 20, color: adminPrimaryDeep),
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
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: AppColors.danger,
                    ),
                    SizedBox(width: 12),
                    Text('Delete', style: TextStyle(color: AppColors.danger)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DefaultChip extends StatelessWidget {
  const _DefaultChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primarySoft, AppColors.primaryTint],
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Default',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: adminPrimaryDeep,
          letterSpacing: 0.2,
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
    this.colors = AppColors.cyanPair,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: icon,
          title: title,
          message: message,
          colors: colors,
          action: actionLabel != null && onAction != null
              ? FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(actionLabel!),
                )
              : null,
        ),
      ),
    );
  }
}
