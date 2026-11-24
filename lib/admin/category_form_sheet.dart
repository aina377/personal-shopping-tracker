import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';
import '../widgets/category_badge.dart';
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
    backgroundColor: adminBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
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
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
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
                  icon: Icons.label_outline,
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
                  icon: Icons.notes_outlined,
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
                decoration: adminFieldDecoration(
                  label: 'Keywords (optional)',
                  icon: Icons.auto_awesome_outlined,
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
              const Text(
                'Choose an icon',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 4),
              const Text(
                'Students see this icon next to their expenses.',
                style: TextStyle(color: Colors.grey, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: adminCardDecoration(radius: 18),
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
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: adminGreen,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check),
                label: Text(
                  _saving
                      ? 'Saving...'
                      : (_isEditing ? 'Save changes' : 'Create category'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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

/// Title row with a live preview of the badge students will see.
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
    return Row(
      children: [
        CategoryBadge(iconName: iconName, size: 64),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEditing ? 'Update category' : 'New category',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: adminInk,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                name.isEmpty
                    ? 'Shared by every student when they record an expense.'
                    : name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: name.isEmpty ? Colors.grey : adminGreenDeep,
                  fontWeight: name.isEmpty ? FontWeight.normal : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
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
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red.shade200),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: Colors.red.shade700)),
          ),
        ],
      ),
    );
  }
}
