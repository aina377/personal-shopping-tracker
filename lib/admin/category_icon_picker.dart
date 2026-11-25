import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../widgets/category_badge.dart';
import '../widgets/ui/ui.dart';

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
          child: AnimatedScale(
            // The chosen icon grows a little and wears a gradient ring.
            scale: isSelected ? 1.08 : 1,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              height: 54,
              width: 54,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                gradient: isSelected ? AppGradients.primary : null,
                borderRadius: BorderRadius.circular(17),
                boxShadow: isSelected
                    ? AppShadows.glow(AppColors.violetBright, strength: 0.4)
                    : const [],
              ),
              child: Material(
                color: isSelected
                    ? tone.background
                    : tone.background.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14.5),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? () => onIconSelected(entry.key) : null,
                  child: Icon(
                    entry.value,
                    color: isSelected
                        ? tone.foreground
                        : tone.foreground.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
