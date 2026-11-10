import 'package:flutter/material.dart';

import '../models/app_category.dart';
import 'admin_theme.dart';

/// What the administrator chose to do from the detail sheet.
enum CategoryDetailAction { edit, delete }

/// UCD012: shows the full detail of one category, including when it was
/// created and when it was last updated.
///
/// Resolves to the action the administrator picked, or null when the sheet was
/// simply closed.
Future<CategoryDetailAction?> showCategoryDetailSheet(
  BuildContext context, {
  required Category category,
}) {
  return showModalBottomSheet<CategoryDetailAction>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _CategoryDetailSheet(category: category),
  );
}

class _CategoryDetailSheet extends StatelessWidget {
  const _CategoryDetailSheet({required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: adminGreen.withValues(alpha: 0.15),
                  child: Icon(category.iconData, color: adminGreen, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    category.categoryName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _DetailRow(
              icon: Icons.notes_outlined,
              label: 'Description',
              value: category.description.isEmpty
                  ? 'No description'
                  : category.description,
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.event_available_outlined,
              label: 'Created',
              value: formatAdminDateTime(category.createdAt),
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.update_outlined,
              label: 'Last updated',
              value: formatAdminDateTime(category.updatedAt),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(CategoryDetailAction.edit),
              style: FilledButton.styleFrom(backgroundColor: adminGreen),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit category'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(CategoryDetailAction.delete),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
              ),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete category'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade600),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 2),
              Text(value),
            ],
          ),
        ),
      ],
    );
  }
}
