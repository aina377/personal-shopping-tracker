import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/budget_page.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/user_profile.dart';
import 'package:personal_shopping_tracker/profile/profile_update_sheets.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

Future<GlobalKey<NavigatorState>> _app(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: home,
    ),
  );
  await _frames(tester);
  return navigator;
}

Future<void> _frames(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Closes the sheet the way the phone does: the keyboard slides away while the
/// sheet is still animating out, which rebuilds its text field.
Future<void> _closeWithKeyboard(
  WidgetTester tester,
  GlobalKey<NavigatorState> navigator,
) async {
  tester.view.viewInsets = const FakeViewPadding(bottom: 800);
  await _frames(tester);
  navigator.currentState!.pop();
  await tester.pump();
  tester.view.viewInsets = FakeViewPadding.zero;
  await tester.pump(const Duration(milliseconds: 50));
  await _frames(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  testWidgets('closing the budget editor does not crash', (tester) async {
    final navigator = await _app(
      tester,
      BudgetPage(
        studentId: 'u1',
        budgetsStream: Stream.value(const <Budget>[]),
        budgetSettingsStream: Stream.value(null),
        expensesStream: Stream.value(const <Expense>[]),
      ),
    );

    await tester.tap(find.text('Add a weekly target'));
    await _frames(tester);
    expect(find.text('Save budget'), findsOneWidget);

    await _closeWithKeyboard(tester, navigator);

    expect(tester.takeException(), isNull);
    expect(find.text('Save budget'), findsNothing);
  });

  testWidgets('closing the edit name sheet does not crash', (tester) async {
    final navigator = await _app(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEditNameSheet(
              context,
              profile: UserProfile(
                uid: 'u1',
                displayName: 'Aina',
                email: 'a@example.com',
                role: UserRole.student,
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await _frames(tester);
    expect(find.text('Edit name'), findsOneWidget);

    await _closeWithKeyboard(tester, navigator);

    expect(tester.takeException(), isNull);
    expect(find.text('Edit name'), findsNothing);
  });
}
