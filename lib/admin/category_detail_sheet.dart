import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../widgets/category_badge.dart';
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
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: adminBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => _CategoryDetailSheet(category: category),
  );
}

class _CategoryDetailSheet extends StatelessWidget {
  const _CategoryDetailSheet({required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: CategoryBadge(iconName: category.icon, size: 84)),
            const SizedBox(height: 16),
            Text(
              category.categoryName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: adminInk,
              ),
            ),
            if (category.isDefault) ...[
              const SizedBox(height: 8),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: adminGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Default category',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: adminGreenDeep,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: adminCardDecoration(radius: 18),
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.notes_outlined,
                    label: 'Description',
                    value: category.description.isEmpty
                        ? 'No description'
                        : category.description,
                    muted: category.description.isEmpty,
                  ),
                  const Divider(height: 1, color: adminBorder),
                  _KeywordsRow(keywords: category.keywords),
                  const Divider(height: 1, color: adminBorder),
                  _DetailRow(
                    icon: Icons.event_available_outlined,
                    label: 'Created',
                    value: formatAdminDateTime(category.createdAt),
                  ),
                  const Divider(height: 1, color: adminBorder),
                  _DetailRow(
                    icon: Icons.update_outlined,
                    label: 'Last updated',
                    value: formatAdminDateTime(category.updatedAt),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(CategoryDetailAction.edit),
                    style: FilledButton.styleFrom(
                      backgroundColor: adminGreen,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(CategoryDetailAction.delete),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade200),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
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
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: adminGreen),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: muted ? Colors.grey : adminInk,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The words that make students' expenses suggest this category.
class _KeywordsRow extends StatelessWidget {
  const _KeywordsRow({required this.keywords});

  final List<String> keywords;

  @override
  Widget build(BuildContext context) {
    if (keywords.isEmpty) {
      return const _DetailRow(
        icon: Icons.auto_awesome_outlined,
        label: 'Automatic keywords',
        value: 'None. Only the category name is matched.',
        muted: true,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.auto_awesome_outlined, size: 20, color: adminGreen),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Automatic keywords',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final word in keywords)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: adminGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          word,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: adminGreenDeep,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
