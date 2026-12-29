import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/user_profile.dart';
import 'package:personal_shopping_tracker/profile/profile_page.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _profile = UserProfile(
  uid: 'u1',
  email: 'aina@example.com',
  displayName: 'Puteri Aina',
  username: 'puteri12',
  role: UserRole.student,
  createdAt: DateTime(2026, 11, 24),
  updatedAt: DateTime(2026, 11, 24),
);

/// Opens the account page on top of a stand-in home screen, as the dashboard
/// does.
Future<void> _openProfile(
  WidgetTester tester, {
  Future<void> Function()? signOut,
  UserProfile? profile,
}) async {
  final shown = profile ?? _profile;
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.light,
      builder: (context, child) => AppPaletteScope(child: child!),
      home: const Scaffold(body: Center(child: Text('Home screen'))),
    ),
  );
  navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => ProfilePage(
        profile: shown,
        profileStream: Stream.value(shown),
        hasPassword: true,
        signOut: signOut ?? () async {},
      ),
    ),
  );
  await tester.pump();
  // The aurora and the photo ring never stop moving, so the test pumps for a
  // fixed time instead of waiting for every animation to settle.
  await tester.pump(const Duration(seconds: 2));
}

Future<void> _tapSignOut(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Sign out'));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text('Sign out'));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    AppAppearance.instance.value = ThemeMode.system;
    AppColors.usePalette(AppPalette.light);
  });

  testWidgets('a student sees the Terms of Use card, an admin sees the Administrator Terms', (
    tester,
  ) async {
    await _openProfile(tester);
    await tester.scrollUntilVisible(
      find.text('Terms of Use'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Terms of Use'), findsOneWidget);

    final admin = UserProfile(
      uid: 'a1',
      email: 'admin@example.com',
      displayName: 'Admin',
      username: 'admin1',
      role: UserRole.admin,
      createdAt: DateTime(2026, 11, 24),
      updatedAt: DateTime(2026, 11, 24),
    );
    await _openProfile(tester, profile: admin);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Terms of Use'), findsNothing);
    expect(find.text('Administrator Terms'), findsOneWidget);
    await tester.tap(find.text('Administrator Terms'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('1. Your role'), findsOneWidget);
    expect(find.text('2. Student data stays private'), findsOneWidget);
  });

  testWidgets('signing out from the account page returns to the first screen', (
    tester,
  ) async {
    var signOuts = 0;
    await _openProfile(tester, signOut: () async => signOuts++);

    await _tapSignOut(tester);
    expect(find.text('Sign out?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(signOuts, 1);
    expect(find.byType(ProfilePage), findsNothing);
    expect(find.text('Home screen'), findsOneWidget);
  });

  testWidgets('cancelling the sign-out keeps the student signed in', (
    tester,
  ) async {
    var signOuts = 0;
    await _openProfile(tester, signOut: () async => signOuts++);

    await _tapSignOut(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(signOuts, 0);
    expect(find.byType(ProfilePage), findsOneWidget);
  });

  testWidgets('a failed sign-out says so and stays on the page', (
    tester,
  ) async {
    await _openProfile(
      tester,
      signOut: () async => throw Exception('offline'),
    );

    await _tapSignOut(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(ProfilePage), findsOneWidget);
    expect(
      find.textContaining('Unable to sign out. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('choosing an appearance preview switches the app', (
    tester,
  ) async {
    await _openProfile(tester);

    final dark = find.bySemanticsLabel('Dark appearance');
    final handle = tester.ensureSemantics();
    await tester.ensureVisible(dark);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(dark);
    await tester.pump();

    expect(AppAppearance.instance.value, ThemeMode.dark);
    handle.dispose();
  });
}
