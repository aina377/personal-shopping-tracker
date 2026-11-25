import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

/// The light or dark appearance the student chose: follow the phone (the
/// default), always light or always dark. The choice is kept on the device,
/// so it is not stored in Firestore and applies to whoever uses the phone.
class AppAppearance extends ValueNotifier<ThemeMode> {
  AppAppearance._() : super(ThemeMode.system);

  static final AppAppearance instance = AppAppearance._();

  static const String _storageKey = 'appearance';

  /// Reads the saved choice. A missing or unreadable value keeps "system".
  Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      value = _parse(preferences.getString(_storageKey));
    } catch (_) {
      // Keep following the phone.
    }
  }

  Future<void> choose(ThemeMode mode) async {
    value = mode;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_storageKey, mode.name);
    } catch (_) {
      // The choice still applies until the app is closed.
    }
  }

  static ThemeMode _parse(String? stored) {
    for (final mode in ThemeMode.values) {
      if (mode.name == stored) return mode;
    }
    return ThemeMode.system;
  }

  /// "System", "Light" or "Dark", as shown on the account page.
  static String labelFor(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };
}

/// Switches [AppColors] to the palette of the theme on screen.
///
/// The screens read their colours from [AppColors] rather than from
/// `Theme.of(context)`, so a widget does not rebuild by itself when the
/// appearance changes. When the brightness changes, every element below is
/// therefore marked for rebuilding once, so the whole app repaints in the new
/// palette in the same frame, without losing the page the student is on.
class AppPaletteScope extends StatefulWidget {
  const AppPaletteScope({required this.child, super.key});

  final Widget child;

  @override
  State<AppPaletteScope> createState() => _AppPaletteScopeState();
}

class _AppPaletteScopeState extends State<AppPaletteScope> {
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    if (!identical(AppColors.palette, palette)) {
      AppColors.usePalette(palette);
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    }
    return widget.child;
  }
}
