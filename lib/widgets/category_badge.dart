import 'package:flutter/material.dart';

import '../models/app_category.dart';
import '../theme/app_theme.dart';

/// Soft background and strong foreground for one category icon.
class CategoryTone {
  const CategoryTone(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// Eight tones that sit well on the app's indigo palette.
const List<CategoryTone> _tones = <CategoryTone>[
  CategoryTone(Color(0xFFE0E7FF), Color(0xFF4338CA)),
  CategoryTone(Color(0xFFFFEBD6), Color(0xFFC2410C)),
  CategoryTone(Color(0xFFDBEAFE), Color(0xFF1D4ED8)),
  CategoryTone(Color(0xFFEDE7FE), Color(0xFF6D28D9)),
  CategoryTone(Color(0xFFFDE2E6), Color(0xFFBE123C)),
  CategoryTone(Color(0xFFFEF3C7), Color(0xFFA16207)),
  CategoryTone(Color(0xFFCFFAFE), Color(0xFF0E7490)),
  CategoryTone(Color(0xFFFAE8FF), Color(0xFFA21CAF)),
];

/// The tone for an icon name. It depends only on the icon, so the same icon has
/// the same colour on the admin screens and on every student screen.
///
/// In the dark appearance the pastel tile becomes a deep tint of the same hue
/// and the icon is lightened, so the badge does not glare on the navy cards.
CategoryTone categoryToneFor(String iconName) {
  final index = CategoryIcons.available.keys.toList().indexOf(iconName);
  final tone = _tones[(index < 0 ? 0 : index) % _tones.length];
  if (!AppColors.isDark) return tone;
  return CategoryTone(
    Color.lerp(AppColors.surface, tone.foreground, 0.30)!,
    Color.lerp(tone.foreground, Colors.white, 0.55)!,
  );
}

/// A rounded tile holding a category icon, shared by the admin catalogue and
/// the student expense screens so a category looks the same everywhere.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({required this.iconName, this.size = 46, super.key});

  final String iconName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tone = categoryToneFor(iconName);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              tone.background,
              AppColors.isDark ? AppColors.surface : Colors.white,
              0.35,
            )!,
            Color.lerp(tone.background, tone.foreground, 0.14)!,
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: tone.foreground.withValues(alpha: 0.10)),
      ),
      child: Icon(
        CategoryIcons.resolve(iconName),
        color: tone.foreground,
        size: size * 0.5,
      ),
    );
  }
}
