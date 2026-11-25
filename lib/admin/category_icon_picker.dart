import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../widgets/category_badge.dart';
import 'admin_theme.dart';

/// Grid of the icons an administrator may pick from.
///
/// Only the fixed [CategoryIcons.available] table is offered. An icon is never
/// built from free text, because Flutter tree-shakes the icon font and cannot
/// resolve an [IconData] created from a runtime string.
///
/// Each icon is drawn in the colour students will see it in.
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
        final tone = categoryToneFor(entry.key);

        return Semantics(
          button: true,
          selected: isSelected,
          label: entry.key.replaceAll('_', ' '),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? () => onIconSelected(entry.key) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 54,
              width: 54,
              decoration: BoxDecoration(
                color: isSelected
                    ? tone.background
                    : tone.background.withValues(alpha: 0.45),
                border: Border.all(
                  color: isSelected ? adminPrimary : Colors.transparent,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    entry.value,
                    color: isSelected
                        ? tone.foreground
                        : tone.foreground.withValues(alpha: 0.7),
                  ),
                  if (isSelected)
                    const Positioned(
                      right: 3,
                      top: 3,
                      child: Icon(
                        Icons.check_circle,
                        size: 16,
                        color: adminPrimary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
