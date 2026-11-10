import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../services/category_service.dart';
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
    _selectedIcon = CategoryIcons.available.containsKey(category?.icon)
        ? category!.icon
        : CategoryIcons.fallbackName;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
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
        );
      } else {
        await widget.categoryService.createCategory(
          adminId: widget.adminId,
          categoryName: _nameController.text,
          description: _descriptionController.text,
          icon: _selectedIcon,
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
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Update category' : 'Create category',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Categories are shared by every student when an expense is '
                'recorded.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Category name',
                  prefixIcon: Icon(Icons.label_outline),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return AdminMessages.nameRequired;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                enabled: !_saving,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.notes_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Icon', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              CategoryIconPicker(
                selectedIcon: _selectedIcon,
                enabled: !_saving,
                onIconSelected: (icon) => setState(() => _selectedIcon = icon),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 20),
                _FormError(_errorMessage!),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(backgroundColor: adminGreen),
                icon: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _saving
                      ? 'Saving...'
                      : (_isEditing ? 'Save changes' : 'Create category'),
                ),
              ),
              const SizedBox(height: 8),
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

class _FormError extends StatelessWidget {
  const _FormError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red.shade200),
        borderRadius: BorderRadius.circular(10),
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
