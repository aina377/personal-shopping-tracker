import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/admin/admin_category_page.dart';
import 'package:personal_shopping_tracker/admin/admin_dashboard_page.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/user_profile.dart';
import 'package:personal_shopping_tracker/widgets/password_strength.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

final _admin = UserProfile(
  uid: 'a1',
  email: 'admin@example.com',
  displayName: 'Aina Admin',
  role: UserRole.admin,
  createdAt: DateTime(2026, 11, 1),
  updatedAt: DateTime(2026, 11, 1),
);

Category _category(String id, String name, {String adminId = 'a1'}) {
  return Category(
    categoryId: id,
    adminId: adminId,
    categoryName: name,
    description: 'About $name',
    icon: 'category',
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 20),
  );
}

/// The first seeded category and one the administrator added.
List<Category> _catalogue() => [
  Category.defaultCategories.first,
  _category('hobby-123', 'Aquarium'),
];

/// The aurora never stops moving, so the tests pump for a fixed time.
Future<void> _show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: page,
    ),
  );
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  group('password strength', () {
    test('grows with length and variety, and never passes 4', () {
      expect(passwordStrength(''), 0);
      expect(passwordStrength('abc'), 1);
      expect(passwordStrength('abcdefg'), 1);
      expect(passwordStrength('abc12345'), 2);
      expect(passwordStrength('Abc12345'), 3);
      expect(passwordStrength('Abc12345!xyz'), 4);
    });

    test('is labelled in words', () {
      expect(passwordStrengthLabel('abc'), 'Too short');
      expect(passwordStrengthLabel('abcdefg'), 'Weak');
      expect(passwordStrengthLabel('abc12345'), 'Fair');
      expect(passwordStrengthLabel('Abc12345'), 'Good');
      expect(passwordStrengthLabel('Abc12345!xyz'), 'Strong');
    });

    testWidgets('the meter appears once something is typed', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PasswordStrengthMeter(controller: controller)),
        ),
      );
      expect(find.text('Too short'), findsNothing);

      controller.text = 'abc';
      await tester.pumpAndSettle();
      expect(find.text('Too short'), findsOneWidget);
    });
  });

  testWidgets('AppDialog answers false on Cancel and runs the confirm', (
    tester,
  ) async {
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                answer = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AppDialog(
                    icon: Icons.delete_outline_rounded,
                    danger: true,
                    title: 'Delete it?',
                    confirmLabel: 'Delete',
                    onConfirm: () => Navigator.pop(dialogContext, true),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer, isFalse);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('the admin dashboard leaves signing out to the profile', (
    tester,
  ) async {
    await _show(
      tester,
      AdminDashboardPage(
        profile: _admin,
        categoriesStream: Stream.value(_catalogue()),
        now: DateTime(2026, 11, 25, 9),
      ),
    );

    expect(find.text('ADMIN CONSOLE'), findsOneWidget);
    expect(find.text('Aina Admin'), findsOneWidget);
    expect(find.byTooltip('Profile and sign out'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);
  });

  testWidgets('the administrator can filter and search the categories', (
    tester,
  ) async {
    final seeded = Category.defaultCategories.first.categoryName;
    await _show(
      tester,
      AdminCategoryPage(
        adminId: 'a1',
        categoriesStream: Stream.value(_catalogue()),
      ),
    );

    expect(find.text(seeded), findsOneWidget);
    expect(find.text('Aquarium'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate((widget) => widget is SlidingSegmented),
        matching: find.text('Custom'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Aquarium'), findsOneWidget);
    expect(find.text(seeded), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('No categories match your search.'), findsOneWidget);
  });
}
