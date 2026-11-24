import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/user_profile.dart';
import 'package:personal_shopping_tracker/widgets/profile_avatar.dart';

/// A valid 1x1 PNG.
const String _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAwS2OUAAAAABJRU5ErkJggg==';

UserProfile _profile({String name = 'Aina', String? photo}) => UserProfile(
  uid: 'u1',
  email: 'aina@example.com',
  displayName: name,
  role: UserRole.student,
  profileImageUrl: null,
  profileImageBase64: photo,
  createdAt: null,
  updatedAt: null,
);

Future<void> _show(WidgetTester tester, UserProfile profile) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: ProfileAvatar(profile: profile))),
    ),
  );
}

void main() {
  group('UserProfile photo', () {
    test('decodes the stored photo', () {
      final bytes = _profile(photo: _png).profileImageBytes;

      expect(bytes, isNotNull);
      expect(bytes, base64Decode(_png));
    });

    test('has no photo by default', () {
      expect(_profile().profileImageBytes, isNull);
      expect(_profile(photo: '').profileImageBytes, isNull);
    });

    test('a damaged photo is treated as no photo', () {
      expect(_profile(photo: '%%% not base64 %%%').profileImageBytes, isNull);
    });

    test('the stored photo limit keeps the document far below 1 MiB', () {
      // Base64 grows the photo by a third.
      expect(UserProfile.maxProfileImageBytes * 4 / 3, lessThan(1024 * 1024));
    });
  });

  group('ProfileAvatar', () {
    testWidgets('shows the photo when there is one', (tester) async {
      await _show(tester, _profile(photo: _png));

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    testWidgets('shows the first letter of the name without a photo', (
      tester,
    ) async {
      await _show(tester, _profile(name: 'aina'));

      expect(find.byType(Image), findsNothing);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('falls back to the email, then to an icon', (tester) async {
      await _show(tester, _profile(name: ''));
      expect(find.text('A'), findsOneWidget);

      await _show(
        tester,
        const UserProfile(
          uid: 'u2',
          email: '',
          displayName: '',
          role: UserRole.admin,
          profileImageUrl: null,
          createdAt: null,
          updatedAt: null,
        ),
      );
      expect(find.byIcon(Icons.person_outline), findsOneWidget);
    });

    testWidgets('changes when the photo is removed', (tester) async {
      await _show(tester, _profile(photo: _png));
      expect(find.byType(Image), findsOneWidget);

      await _show(tester, _profile());
      expect(find.byType(Image), findsNothing);
    });
  });
}
