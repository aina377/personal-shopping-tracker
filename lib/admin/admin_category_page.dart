import 'package:flutter/material.dart';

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

  _CatalogueFilter _filter = _CatalogueFilter.all;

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
      builder: (dialogContext) => AppDialog(
        icon: Icons.delete_outline_rounded,
        danger: true,
        title: 'Delete category',
        message: AdminMessages.deleteConfirmation,
        content: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              CategoryBadge(iconName: category.icon, size: 40),
              const SizedBox(width: 12),
              Expanded(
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
        confirmLabel: 'Delete',
        onConfirm: () => Navigator.of(dialogContext).pop(true),
        onCancel: () => Navigator.of(dialogContext).pop(false),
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
    return categories.where((category) {
      final wanted = switch (_filter) {
        _CatalogueFilter.all => true,
        _CatalogueFilter.defaults => category.isDefault,
        _CatalogueFilter.custom => !category.isDefault,
      };
      if (!wanted) return false;
      if (_query.isEmpty) return true;
      return category.categoryName.toLowerCase().contains(_query) ||
          category.description.toLowerCase().contains(_query);
    }).toList();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Widget _page({Widget? hero, required List<Widget> slivers}) {
    return AuroraScrollPage(
      title: 'Categories',
      overline: 'Administration',
      gradient: AppGradients.admin,
      blobs: AuroraBlob.midnight,
      // Room for the add button over the last row.
      bodyPadding: const EdgeInsets.fromLTRB(20, 22, 20, 110),
      floatingActionButton: GradientFab(
        label: 'New category',
        onPressed: _busy ? null : _createCategory,
      ),
      hero: hero,
      slivers: slivers,
    );
  }

  Widget _message(Widget child) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Center(child: child),
    ),
  );

  Widget _loading() =>
      _page(slivers: [_message(const CircularProgressIndicator())]);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: _seeding,
      builder: (context, seedSnapshot) {
        if (seedSnapshot.connectionState == ConnectionState.waiting) {
          return _loading();
        }

        return StreamBuilder<List<Category>>(
          stream: _categoriesStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _page(
                slivers: [
                  _message(
                    const EmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: AdminMessages.loadFailure,
                      colors: AppColors.rose,
                    ),
                  ),
                ],
              );
            }

            if (!snapshot.hasData) return _loading();

            final categories = snapshot.data!;
            if (categories.isEmpty) {
              return _page(
                slivers: [
                  _message(
                    EmptyState(
                      icon: Icons.category_rounded,
                      title: AdminMessages.emptyCatalogue,
                      message: 'Create the first category students can use.',
                      colors: AppColors.cyanPair,
                      action: FilledButton.icon(
                        onPressed: _createCategory,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create category'),
                      ),
                    ),
                  ),
                ],
              );
            }

            return _catalogueView(categories);
          },
        );
      },
    );
  }

  Widget _catalogueView(List<Category> categories) {
    final visible = _applySearch(categories);
    final defaults = categories.where((c) => c.isDefault).length;
    final filtered = _query.isNotEmpty || _filter != _CatalogueFilter.all;
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);

    return _page(
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            delay: const Duration(milliseconds: 40),
            child: GlassFactStrip(
              facts: [
                GlassFact(
                  icon: Icons.layers_rounded,
                  label: 'Categories',
                  value: '${categories.length}',
                ),
                GlassFact(
                  icon: Icons.verified_rounded,
                  label: 'Default',
                  value: '$defaults',
                ),
                GlassFact(
                  icon: Icons.auto_awesome_rounded,
                  label: 'Custom',
                  value: '${categories.length - defaults}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FadeSlideIn(
            delay: const Duration(milliseconds: 90),
            child: GlassSearchField(
              controller: _searchController,
              hintText: 'Search categories',
              hasText: _query.isNotEmpty,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              onClear: _clearSearch,
            ),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            delay: const Duration(milliseconds: 130),
            child: SlidingSegmented<_CatalogueFilter>(
              onDark: true,
              values: _CatalogueFilter.values,
              selected: _filter,
              labelOf: (filter) => switch (filter) {
                _CatalogueFilter.all => 'All',
                _CatalogueFilter.defaults => 'Default',
                _CatalogueFilter.custom => 'Custom',
              },
              onChanged: (filter) => setState(() => _filter = filter),
            ),
          ),
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GroupLabel(
              filtered
                  ? '${visible.length} of ${categories.length} categories'
                  : '${categories.length} '
                        '${categories.length == 1 ? 'category' : 'categories'}',
              trailing: StatusPill(
                label: 'Shared with every student',
                color: adminPrimaryDeep,
                icon: Icons.groups_rounded,
                dense: true,
              ),
            ),
          ),
        ),
        if (visible.isEmpty)
          _message(
            EmptyState(
              icon: Icons.search_off_rounded,
              title: _query.isNotEmpty
                  ? 'No categories match your search.'
                  : 'No custom categories yet.',
              colors: AppColors.amber,
              compact: true,
            ),
          )
        else
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 230,
              mainAxisExtent: 190 * textScale,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final category = visible[index];
              return FadeSlideIn(
                key: ValueKey(category.categoryId),
                delay: FadeSlideIn.stagger(index, stepMs: 45),
                child: _CategoryTile(
                  category: category,
                  enabled: !_busy,
                  onTap: () => _openCategoryDetail(category),
                  onEdit: () => _updateCategory(category),
                  onDelete: () => _deleteCategory(category),
                ),
              );
            },
          ),
      ],
    );
  }
}

enum _CatalogueFilter { all, defaults, custom }

/// One category of the UCD012 list: icon, name and description, tinted with
/// the colour students will see it in.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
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
    final tone = categoryToneFor(category.icon);

    return SoftCard(
      onTap: enabled ? onTap : null,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Stack(
          children: [
            Positioned(
              left: -40,
              top: -50,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      tone.foreground.withValues(
                        alpha: AppColors.isDark ? 0.22 : 0.12,
                      ),
                      tone.foreground.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CategoryBadge(iconName: category.icon, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      category.categoryName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: adminInk,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Expanded(
                      child: Text(
                        category.description.isEmpty
                            ? 'No description'
                            : category.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: category.description.isEmpty
                              ? AppColors.hint
                              : AppColors.muted,
                          fontSize: 12,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        if (category.isDefault) const _DefaultChip(),
                        const Spacer(),
                        if (keywords > 0) ...[
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 13,
                            color: AppColors.cyan,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$keywords',
                            style: const TextStyle(
                              color: AppColors.cyan,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 0,
              top: 4,
              child: PopupMenuButton<CategoryDetailAction>(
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
                        Icon(
                          Icons.edit_rounded,
                          size: 20,
                          color: adminPrimaryDeep,
                        ),
                        const SizedBox(width: 12),
                        const Text('Edit'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: CategoryDetailAction.delete,
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: AppColors.danger,
                        ),
                        SizedBox(width: 12),
                        Text(
                          'Delete',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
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
