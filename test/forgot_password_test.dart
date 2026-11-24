import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/auth/forgot_password_page.dart';

Future<void> _open(
  WidgetTester tester, {
  String initialEmail = '',
  required Future<void> Function(String email) sendReset,
  int cooldownSeconds = 30,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => ForgotPasswordPage(
                    initialEmail: initialEmail,
                    sendReset: sendReset,
                    errorMessageFor: (error) => 'Failed: $error',
                    cooldownSeconds: cooldownSeconds,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Removes the page so its countdown timer is cancelled before the test ends.
Future<void> _finish(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox());

void main() {
  testWidgets('step 1 asks for a username or an email, not a mobile number', (
    tester,
  ) async {
    await _open(tester, sendReset: (email) async {});

    expect(find.text('Find your account'), findsOneWidget);
    expect(find.text('Username or email address'), findsOneWidget);
    expect(find.textContaining('mobile'), findsNothing);
  });

  testWidgets('a username is sent as typed and step 2 names the username', (
    tester,
  ) async {
    final sent = <String>[];
    await _open(tester, sendReset: (identifier) async => sent.add(identifier));

    await tester.enterText(find.byType(TextFormField), ' @Aina_99 ');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(sent, ['@Aina_99']);
    expect(find.text(resetSentMessage('@Aina_99')), findsOneWidget);
    expect(find.textContaining('the username aina_99'), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('Continue sends the link and moves to Check your email', (
    tester,
  ) async {
    final sent = <String>[];
    await _open(tester, sendReset: (email) async => sent.add(email));

    await tester.enterText(find.byType(TextFormField), '  aina@example.com ');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(sent, ['aina@example.com']);
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.text(resetSentMessage('aina@example.com')), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('starts with the email already typed on the login page', (
    tester,
  ) async {
    await _open(
      tester,
      initialEmail: 'aina@example.com',
      sendReset: (email) async {},
    );

    expect(find.text('aina@example.com'), findsOneWidget);
  });

  testWidgets('an empty entry is not sent', (tester) async {
    final sent = <String>[];
    await _open(tester, sendReset: (email) async => sent.add(email));

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(
      find.text('Please enter your username or email address'),
      findsOneWidget,
    );
    expect(sent, isEmpty);
  });

  testWidgets('a failure is shown and step 1 stays open to retry', (
    tester,
  ) async {
    await _open(tester, sendReset: (email) async => throw Exception('offline'));

    await tester.enterText(find.byType(TextFormField), 'aina@example.com');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Failed:'), findsOneWidget);
    expect(find.text('Find your account'), findsOneWidget);
    expect(find.text('Check your email'), findsNothing);
  });

  testWidgets('a new link can be requested only after the countdown', (
    tester,
  ) async {
    final sent = <String>[];
    await _open(
      tester,
      initialEmail: 'aina@example.com',
      sendReset: (email) async => sent.add(email),
      cooldownSeconds: 3,
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Get a new link in 3s'), findsOneWidget);
    await tester.tap(find.text('Get a new link in 3s'));
    await tester.pump();
    expect(sent, hasLength(1)); // Too early: nothing was sent.

    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Get a new link'), findsOneWidget);

    await tester.tap(find.text('Get a new link'));
    await tester.pump();
    await tester.pump();
    expect(sent, hasLength(2));
    expect(find.text('Get a new link in 3s'), findsOneWidget);

    // Leave no timer running.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('back from step 2 returns to step 1 to change the email', (
    tester,
  ) async {
    await _open(
      tester,
      initialEmail: 'aina@example.com',
      sendReset: (email) async {},
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Check your email'), findsOneWidget);

    await tester.tap(find.text('Use a different email'));
    await tester.pumpAndSettle();

    expect(find.text('Find your account'), findsOneWidget);
  });
}
