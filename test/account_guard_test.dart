import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/auth/account_guard.dart';
import 'package:personal_shopping_tracker/theme/app_theme.dart';

void main() {
  var removed = false;
  var signedOut = 0;

  Widget app({required bool profileMissing}) => MaterialApp(
    theme: AppTheme.light(),
    home: AccountGuard(
      profileMissing: profileMissing,
      isAccountRemoved: () async => removed,
      signOut: () async => signedOut++,
      placeholder: const Scaffold(body: Text('Loading')),
      child: const Scaffold(body: Text('Dashboard')),
    ),
  );

  setUp(() {
    removed = false;
    signedOut = 0;
  });

  testWidgets('a missing profile alone does not sign out', (tester) async {
    await tester.pumpWidget(app(profileMissing: true));
    await tester.pump(kAccountCheckInterval * 3);

    expect(signedOut, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an account deleted after its profile signs out', (tester) async {
    await tester.pumpWidget(app(profileMissing: false));
    await tester.pumpWidget(app(profileMissing: true));
    await tester.pump();

    removed = true;
    await tester.pump(kAccountCheckInterval);
    await tester.pump();

    expect(signedOut, 1);
    expect(find.text(kAccountRemovedMessage), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));
    expect(signedOut, 1);
  });

  testWidgets('a deleted account never shows the dashboard again', (
    tester,
  ) async {
    await tester.pumpWidget(app(profileMissing: false));
    removed = true;
    await tester.pumpWidget(app(profileMissing: true));

    expect(find.text('Loading'), findsOneWidget);
    expect(find.text('Dashboard'), findsNothing);
    await tester.pump(kAccountFirstCheckDelay);
    await tester.pump();

    expect(signedOut, 1);
    expect(find.text('Dashboard'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  testWidgets('an account that still exists is let through', (tester) async {
    await tester.pumpWidget(app(profileMissing: false));
    await tester.pumpWidget(app(profileMissing: true));
    await tester.pump(kAccountFirstCheckDelay);
    await tester.pump();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(signedOut, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('coming back to the app closes open screens', (tester) async {
    await tester.pumpWidget(app(profileMissing: false));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Profile')),
          ),
        );
    await tester.pumpAndSettle();

    removed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(signedOut, 1);
    expect(find.text('Profile'), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
  });
}
