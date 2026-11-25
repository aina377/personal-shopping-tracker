import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';
import '../widgets/category_badge.dart';
import '../widgets/ui/ui.dart';
import 'admin_messages.dart';
import 'admin_theme.dart';
import 'category_icon_picker.dart';

/// Opens the create (UCD011) or update (UCD013) form.
///
/// Pass [category] to edit an existing category, or leave it null to create a
/// new one. Resolves to true once the category was saved, and to null when the
/// administrator cancelled, which saves nothing.
Future<bool?> showCategoryFormSheet(
  BuildContext context, {
  required String adminId,
  required CategoryService categoryService,
  Category? category,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => _CategoryFormSheet(
      adminId: adminId,
      categoryService: categoryService,
      category: category,
    ),
  );
}

class _CategoryFormSheet extends StatefulWidget {
  const _CategoryFormSheet({
    required this.adminId,
    required this.categoryService,
    this.category,
  });

  final String adminId;
  final CategoryService categoryService;
  final Category? category;

  @override
  State<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<_CategoryFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _keywordsController;
  late String _selectedIcon;

  bool _saving = false;

  /// Duplicate name and connection errors are reported inside the sheet
  /// because a snack bar would be hidden behind it.
  String? _errorMessage;

  bool get _isEditing => widget.category != null;

  @override
  void initState() {
    super.initState();
    final category = widget.category;
    _nameController = TextEditingController(text: category?.categoryName ?? '');
    _descriptionController = TextEditingController(
      text: category?.description ?? '',
    );
    _keywordsController = TextEditingController(
      text: category?.keywords.join(', ') ?? '',
    );
    _selectedIcon = CategoryIcons.available.containsKey(category?.icon)
        ? category!.icon
        : CategoryIcons.fallbackName;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _keywordsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      if (_isEditing) {
        await widget.categoryService.updateCategory(
          categoryId: widget.category!.categoryId,
          adminId: widget.adminId,
          categoryName: _nameController.text,
          description: _descriptionController.text,
          icon: _selectedIcon,
          keywords: Category.parseKeywords(_keywordsController.text),
        );
      } else {
        await widget.categoryService.createCategory(
          adminId: widget.adminId,
          categoryName: _nameController.text,
          description: _descriptionController.text,
          icon: _selectedIcon,
          keywords: Category.parseKeywords(_keywordsController.text),
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DuplicateCategoryException {
      _reportError(AdminMessages.duplicateCategory);
    } catch (_) {
      _reportError(
        _isEditing ? AdminMessages.updateFailure : AdminMessages.createFailure,
      );
    }
  }

  void _reportError(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _errorMessage = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The preview updates as the administrator types and picks an
              // icon, so the result is visible before saving.
              ListenableBuilder(
                listenable: _nameController,
                builder: (context, _) => _PreviewHeader(
                  isEditing: _isEditing,
                  name: _nameController.text.trim(),
                  iconName: _selectedIcon,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: adminFieldDecoration(
                  label: 'Category name',
                  icon: Icons.label_outline_rounded,
                  hint: 'e.g. Pets',
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return AdminMessages.nameRequired;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                enabled: !_saving,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: adminFieldDecoration(
                  label: 'Description (optional)',
                  icon: Icons.notes_rounded,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _keywordsController,
                enabled: !_saving,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.newline,
                decoration:
                    adminFieldDecoration(
                      label: 'Keywords (optional)',
                      icon: Icons.auto_awesome_rounded,
                      hint: 'e.g. cat food, litter, vet',
                      alignLabelWithHint: true,
                    ).copyWith(
                      helperText:
                          'Separate with commas. A student typing one of these '
                          'words gets this category suggested automatically. '
                          'The category name is matched too.',
                      helperMaxLines: 3,
                    ),
              ),
              const SizedBox(height: 22),
              const SectionHeader(
                'Choose an icon',
                subtitle: 'Students see this icon next to their expenses.',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(color: AppColors.border),
                ),
                child: CategoryIconPicker(
                  selectedIcon: _selectedIcon,
                  enabled: !_saving,
                  onIconSelected: (icon) =>
                      setState(() => _selectedIcon = icon),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 18),
                _FormError(_errorMessage!),
              ],
              const SizedBox(height: 24),
              GradientButton(
                label: _saving
                    ? 'Saving...'
                    : (_isEditing ? 'Save changes' : 'Create category'),
                icon: Icons.check_rounded,
                busy: _saving,
                onPressed: _save,
              ),
              const SizedBox(height: 6),
              TextButton(
                // Cancel closes the sheet without writing anything.
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A live preview on the midnight aurora: the badge and an example expense,
/// exactly as a student will see this category.
class _PreviewHeader extends StatelessWidget {
  const _PreviewHeader({
    required this.isEditing,
    required this.name,
    required this.iconName,
  });

  final bool isEditing;
  final String name;
  final String iconName;

  @override
  Widget build(BuildContext context) {
    return AuroraBackground(
      animate: false,
      gradient: AppGradients.admin,
      blobs: AuroraBlob.midnight,
      borderRadius: BorderRadius.circular(AppRadii.xl),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              (isEditing ? 'Update category' : 'New category').toUpperCase(),
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                color: adminAccent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Shared by every student when they record an expense.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),
            GlassCard(
              radius: AppRadii.lg,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: CategoryBadge(
                        key: ValueKey(iconName),
                        iconName: iconName,
                        size: 50,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Live preview' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Example  ·  Today',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '-RM 12.50',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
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

class _FormError extends StatelessWidget {
  const _FormError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.danger,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: AppColors.dangerText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
