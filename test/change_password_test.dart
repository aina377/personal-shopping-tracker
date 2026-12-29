import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/profile/profile_update_sheets.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

Future<void> _openSheet(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showChangePasswordSheet(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

Future<void> _fill(
  WidgetTester tester, {
  required String current,
  required String next,
  required String confirm,
}) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Current password'),
    current,
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'New password'),
    next,
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Confirm new password'),
    confirm,
  );
  await tester.tap(find.text('Update password'));
  await tester.pump();
}

void main() {
  testWidgets('a new password equal to the current one is refused', (
    tester,
  ) async {
    await _openSheet(tester);
    await _fill(
      tester,
      current: 'secret12',
      next: 'secret12',
      confirm: 'secret12',
    );
    expect(find.text(kPasswordSameAsCurrentMessage), findsOneWidget);
  });

  testWidgets('the confirmation must match the new password', (tester) async {
    await _openSheet(tester);
    await _fill(
      tester,
      current: 'secret12',
      next: 'another34',
      confirm: 'another35',
    );
    expect(find.text('The new passwords do not match.'), findsOneWidget);
    expect(find.text(kPasswordSameAsCurrentMessage), findsNothing);
  });
}
