import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../widgets/category_badge.dart';
import '../widgets/ui/ui.dart';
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
    builder: (sheetContext) => _CategoryDetailSheet(category: category),
  );
}

class _CategoryDetailSheet extends StatelessWidget {
  const _CategoryDetailSheet({required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GradientHeroCard(
              gradient: AppGradients.admin,
              glowColor: AppColors.midnight,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: AppShadows.glow(adminAccent, strength: 0.3),
                    ),
                    child: CategoryBadge(iconName: category.icon, size: 80),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    category.categoryName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.6,
                    ),
                  ),
                  if (category.isDefault) ...[
                    const SizedBox(height: 10),
                    StatusPill(
                      label: 'Default category',
                      color: AppColors.tealText,
                      icon: Icons.verified_rounded,
                      solid: true,
                      dense: true,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.notes_rounded,
                    label: 'Description',
                    value: category.description.isEmpty
                        ? 'No description'
                        : category.description,
                    muted: category.description.isEmpty,
                  ),
                  Divider(height: 1, color: adminBorder),
                  _KeywordsRow(keywords: category.keywords),
                  Divider(height: 1, color: adminBorder),
                  _DetailRow(
                    icon: Icons.event_available_rounded,
                    label: 'Created',
                    value: formatAdminDateTime(category.createdAt),
                  ),
                  Divider(height: 1, color: adminBorder),
                  _DetailRow(
                    icon: Icons.update_rounded,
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
                  child: GradientButton(
                    label: 'Edit',
                    icon: Icons.edit_rounded,
                    height: 52,
                    onPressed: () =>
                        Navigator.of(context).pop(CategoryDetailAction.edit),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(CategoryDetailAction.delete),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: BorderSide(
                        color: AppColors.danger.withValues(alpha: 0.3),
                        width: 1.3,
                      ),
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded),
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
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: adminPrimaryDeep),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: muted ? AppColors.muted : adminInk,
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
        icon: Icons.auto_awesome_rounded,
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
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: adminPrimaryDeep,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Automatic keywords',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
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
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: adminPrimary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          word,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: adminPrimaryDeep,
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
