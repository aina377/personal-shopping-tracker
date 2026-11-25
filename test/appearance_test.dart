import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

/// A const widget that reads the palette, like most of the app's screens.
class _Swatch extends StatelessWidget {
  const _Swatch();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('swatch'),
      color: AppColors.surface,
      child: Text('Hello', style: TextStyle(color: AppColors.ink)),
    );
  }
}

Widget _app(ThemeMode mode) {
  return MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: mode,
    themeAnimationDuration: Duration.zero,
    builder: (context, child) => AppPaletteScope(child: child!),
    home: const Scaffold(body: _Swatch()),
  );
}

Color _swatchColor(WidgetTester tester) =>
    tester.widget<Container>(find.byKey(const ValueKey('swatch'))).color!;

void main() {
  tearDown(() => AppColors.usePalette(AppPalette.light));

  testWidgets('a const screen repaints when the appearance changes', (
    tester,
  ) async {
    await tester.pumpWidget(_app(ThemeMode.light));
    expect(_swatchColor(tester), AppPalette.light.surface);

    await tester.pumpWidget(_app(ThemeMode.dark));
    expect(_swatchColor(tester), AppPalette.dark.surface);
    expect(AppColors.isDark, isTrue);

    await tester.pumpWidget(_app(ThemeMode.light));
    expect(_swatchColor(tester), AppPalette.light.surface);
    expect(tester.takeException(), isNull);
  });

  testWidgets('System follows the phone', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(_app(ThemeMode.system));

    expect(_swatchColor(tester), AppPalette.dark.surface);
  });

  test('both palettes keep body text readable on their cards', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final light = la > lb ? la : lb;
      final dark = la > lb ? lb : la;
      return (light + 0.05) / (dark + 0.05);
    }

    for (final palette in [AppPalette.light, AppPalette.dark]) {
      expect(contrast(palette.ink, palette.surface), greaterThan(7));
      expect(contrast(palette.inkSoft, palette.surface), greaterThan(4.5));
      expect(contrast(palette.primaryDeep, palette.surface), greaterThan(4.5));
    }
  });
}
