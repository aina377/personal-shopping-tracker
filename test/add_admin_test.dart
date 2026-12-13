import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/admin/admin_dashboard_page.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/user_profile.dart';
import 'package:personal_shopping_tracker/theme/app_theme.dart';

const _admin = UserProfile(
  uid: 'admin-1',
  email: 'admin@test.com',
  displayName: 'Admin',
  role: UserRole.admin,
  createdAt: null,
  updatedAt: null,
);

void main() {
  final created = <String>[];
  Object? failure;

  Future<void> openForm(WidgetTester tester) async {
    created.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AdminDashboardPage(
          profile: _admin,
          categoriesStream: Stream.value(const <Category>[]),
          createAdmin:
              ({required username, required email, required password}) async {
                if (failure != null) throw failure!;
                created.add('$username|$email|$password');
              },
        ),
      ),
    );
    // The dashboard never settles (its ring keeps spinning).
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Add admin'));
    await tester.pump();
    await tester.tap(find.text('Add admin'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> submit(WidgetTester tester, String confirm) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'admin.two');
    await tester.enterText(fields.at(1), ' admin2@test.com ');
    await tester.enterText(fields.at(2), 'secret123');
    await tester.enterText(fields.at(3), confirm);
    await tester.ensureVisible(find.text('Create account'));
    await tester.pump();
    await tester.tap(find.text('Create account'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  setUp(() => failure = null);

  testWidgets('an admin creates another admin account', (tester) async {
    await openForm(tester);
    await submit(tester, 'secret123');

    expect(created, ['admin.two|admin2@test.com|secret123']);
    expect(find.text('Create account'), findsNothing);
    expect(
      find.text(
        'Admin account created. A verification link was sent to '
        'admin2@test.com.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('it is the same form as a student sign-up', (tester) async {
    await openForm(tester);

    for (final label in [
      'Username',
      'Email address',
      'Password',
      'Confirm password',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Already have an account?'), findsNothing);
  });

  testWidgets('different passwords create nothing', (tester) async {
    await openForm(tester);
    await submit(tester, 'secret124');

    expect(created, isEmpty);
    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('a used email address is reported in the form', (tester) async {
    failure = FirebaseAuthException(code: 'email-already-in-use');
    await openForm(tester);
    await submit(tester, 'secret123');

    expect(
      find.text('An account already exists for this email address.'),
      findsOneWidget,
    );
    expect(find.text('Create account'), findsOneWidget);
  });
}
