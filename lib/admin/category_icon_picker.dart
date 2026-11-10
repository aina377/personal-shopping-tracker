import 'package:flutter/material.dart';

import '../models/app_category.dart';
import 'admin_theme.dart';

/// Grid of the icons an administrator may pick from.
///
/// Only the fixed [CategoryIcons.available] table is offered. An icon is never
/// built from free text, because Flutter tree-shakes the icon font and cannot
/// resolve an [IconData] created from a runtime string.
class CategoryIconPicker extends StatelessWidget {
  const CategoryIconPicker({
    required this.selectedIcon,
    required this.onIconSelected,
    this.enabled = true,
    super.key,
  });

  final String selectedIcon;
  final ValueChanged<String> onIconSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final entries = CategoryIcons.available.entries.toList();

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: entries.map((entry) {
        final isSelected = entry.key == selectedIcon;

        return Tooltip(
          message: entry.key,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: enabled ? () => onIconSelected(entry.key) : null,
            child: Container(
              height: 52,
              width: 52,
              decoration: BoxDecoration(
                color: isSelected
                    ? adminGreen.withValues(alpha: 0.15)
                    : Colors.transparent,
                border: Border.all(
                  color: isSelected ? adminGreen : Colors.grey.shade400,
                  width: isSelected ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                entry.value,
                color: isSelected ? adminGreen : Colors.grey.shade700,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
