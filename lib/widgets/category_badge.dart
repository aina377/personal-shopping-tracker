import 'package:flutter/material.dart';

import '../models/app_category.dart';

/// Soft background and strong foreground for one category icon.
class CategoryTone {
  const CategoryTone(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// Eight tones that sit well on the app's green and cream palette.
const List<CategoryTone> _tones = <CategoryTone>[
  CategoryTone(Color(0xFFE2EEE5), Color(0xFF3F6B52)),
  CategoryTone(Color(0xFFFFEBD5), Color(0xFFB8631A)),
  CategoryTone(Color(0xFFDDECF5), Color(0xFF2B6C93)),
  CategoryTone(Color(0xFFE9E5F8), Color(0xFF6455AE)),
  CategoryTone(Color(0xFFFBE3E3), Color(0xFFB04848)),
  CategoryTone(Color(0xFFFFF3C9), Color(0xFF8F7000)),
  CategoryTone(Color(0xFFD9F0EC), Color(0xFF237A71)),
  CategoryTone(Color(0xFFE6E9F5), Color(0xFF4D5C99)),
];

/// The tone for an icon name. It depends only on the icon, so the same icon has
/// the same colour on the admin screens and on every student screen.
CategoryTone categoryToneFor(String iconName) {
  final index = CategoryIcons.available.keys.toList().indexOf(iconName);
  return _tones[(index < 0 ? 0 : index) % _tones.length];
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
        color: tone.background,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        CategoryIcons.resolve(iconName),
        color: tone.foreground,
        size: size * 0.5,
      ),
    );
  }
}
