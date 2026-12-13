import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/auth/auth_gate.dart';
import 'package:personal_shopping_tracker/auth/verify_email_page.dart';
import 'package:personal_shopping_tracker/models/user_profile.dart';

const String _verifiedButton = "I've verified my email";

UserProfile _profile({
  UserRole role = UserRole.student,
  bool required = true,
  bool createdByAdmin = false,
}) => UserProfile(
  uid: 'u1',
  email: 'aina@example.com',
  displayName: '',
  role: role,
    createdAt: null,
  updatedAt: null,
  emailVerificationRequired: required,
  createdByAdmin: createdByAdmin,
);

Future<void> _show(
  WidgetTester tester, {
  Future<bool> Function()? check,
  Future<void> Function()? send,
  Future<void> Function()? cancel,
  Future<void> Function()? signOut,
  VoidCallback? onVerified,
  int cooldown = 5,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: VerifyEmailPage(
        email: 'aina@example.com',
        onVerified: onVerified ?? () {},
        checkVerified: check ?? () async => false,
        sendEmail: send ?? () async {},
        cancelSignUp: cancel ?? () async {},
        signOut: signOut ?? () async {},
        cooldownSeconds: cooldown,
        pollInterval: const Duration(seconds: 3),
      ),
    ),
  );
}

/// Removes the page so its timers stop before the test ends.
Future<void> _finish(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  group('who must verify', () {
    test('a new student with an unverified address must', () {
      expect(
        needsEmailVerification(profile: _profile(), emailVerified: false),
        isTrue,
      );
    });

    test('a verified address does not', () {
      expect(
        needsEmailVerification(profile: _profile(), emailVerified: true),
        isFalse,
      );
    });

    test('an older account without the flag is never locked out', () {
      expect(
        needsEmailVerification(
          profile: _profile(required: false),
          emailVerified: false,
        ),
        isFalse,
      );
    });

    test('an admin created by another admin must', () {
      expect(
        needsEmailVerification(
          profile: _profile(role: UserRole.admin, createdByAdmin: true),
          emailVerified: false,
        ),
        isTrue,
      );
    });

    test('the first administrator is never locked out', () {
      expect(
        needsEmailVerification(
          profile: _profile(role: UserRole.admin),
          emailVerified: false,
        ),
        isFalse,
      );
    });
  });

  testWidgets('names the address the link was sent to', (tester) async {
    await _show(tester);

    expect(find.text('Verify your email'), findsOneWidget);
    expect(find.textContaining('aina@example.com'), findsWidgets);
    await _finish(tester);
  });

  testWidgets('with the link not opened it says so and stays', (tester) async {
    var verified = false;
    await _show(tester, onVerified: () => verified = true);

    await tester.tap(find.text(_verifiedButton));
    await tester.pump();
    await tester.pump();

    expect(find.text(kStillNotVerifiedMessage), findsOneWidget);
    expect(verified, isFalse);
    await _finish(tester);
  });

  testWidgets('moves on once the address is verified', (tester) async {
    var verified = 0;
    await _show(tester, check: () async => true, onVerified: () => verified++);

    await tester.tap(find.text(_verifiedButton));
    await tester.pump();
    await tester.pump();

    expect(verified, 1);
    await _finish(tester);
  });

  testWidgets('checks by itself and continues when the link is opened', (
    tester,
  ) async {
    var checks = 0;
    var verified = 0;
    await _show(
      tester,
      check: () async => ++checks >= 2,
      onVerified: () => verified++,
    );

    await tester.pump(const Duration(seconds: 3));
    expect(verified, 0);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(verified, 1);
    // Once verified it stops asking.
    await tester.pump(const Duration(seconds: 9));
    expect(verified, 1);
    await _finish(tester);
  });

  testWidgets('resend is locked during the countdown, then sends', (
    tester,
  ) async {
    var sent = 0;
    await _show(tester, send: () async => sent++, cooldown: 3);

    expect(find.text('Send again in 3s'), findsOneWidget);
    await tester.tap(find.text('Send again in 3s'));
    await tester.pump();
    expect(sent, 0);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Send the email again'), findsOneWidget);
    await tester.tap(find.text('Send the email again'));
    await tester.pump();
    await tester.pump();

    expect(sent, 1);
    expect(find.textContaining('We sent the email again'), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a wrong address is removed only after confirming', (
    tester,
  ) async {
    var cancelled = 0;
    await _show(tester, cancel: () async => cancelled++);

    await tester.tap(find.text('Wrong email address? Start again'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(cancelled, 0);

    await tester.tap(find.text('Remove sign-up'));
    await tester.pump();
    await tester.pump();

    expect(cancelled, 1);
    await _finish(tester);
  });

  testWidgets('keeping the sign-up removes nothing', (tester) async {
    var cancelled = 0;
    await _show(tester, cancel: () async => cancelled++);

    await tester.tap(find.text('Wrong email address? Start again'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(cancelled, 0);
    await _finish(tester);
  });

  testWidgets('sign out is offered', (tester) async {
    var out = 0;
    await _show(tester, signOut: () async => out++);

    await tester.ensureVisible(find.text('Sign out'));
    await tester.pump();
    await tester.tap(find.text('Sign out'));
    await tester.pump();

    expect(out, 1);
    await _finish(tester);
  });
}
