import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'shopping_list.dart' show asFirestoreDate;

/// Application role stored in `users/{uid}.role`.
///
/// The admin role is never granted from inside the application. A trusted
/// person sets `role: "admin"` manually in the Firebase Console, as documented
/// in `docs/admin_setup.md`.
enum UserRole {
  student,
  admin;

  String get storageValue => name;

  static UserRole fromStorageValue(Object? value) {
    return value?.toString() == UserRole.admin.storageValue
        ? UserRole.admin
        : UserRole.student;
  }
}

/// Application profile data only. Authentication credentials remain in Firebase
/// Authentication and must never be written to Firestore.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    required this.profileImageUrl,
    required this.createdAt,
    required this.updatedAt,
    this.profileImageBase64,
    this.username = '',
    this.emailVerificationRequired = false,
  });

  final String uid;
  final String email;
  final String displayName;

  /// Lower-case login name, or empty when the account has none yet (accounts
  /// made before usernames existed, and Google accounts, until they set one).
  /// Held in `users/{uid}.username` and in `usernames/{username}`.
  final String username;

  /// True for an email-and-password student account created after email
  /// verification was added: it must open the link in the verification email
  /// before it can use the app. Accounts made earlier, Google accounts and the
  /// administrator do not have it, so they are never locked out.
  final bool emailVerificationRequired;
  final UserRole role;

  /// Always null in this build: Cloud Storage is not enabled (approved
  /// deviation from SDD table 3.1), so [profileImageBase64] is used instead.
  final String? profileImageUrl;

  /// The profile photo, stored inside the profile document itself as a small
  /// base64 JPEG (at most [maxProfileImageBytes] before encoding). This is how
  /// photos work without Cloud Storage; see `ProfileService.updateProfileImage`.
  final String? profileImageBase64;

  /// Largest photo, in bytes, that is stored. The picker already scales the
  /// photo down, so a real photo is far smaller; the limit keeps the profile
  /// document well under Firestore's 1 MiB document size.
  static const int maxProfileImageBytes = 500 * 1024;

  /// The decoded photo, or null when there is none or it cannot be read.
  Uint8List? get profileImageBytes {
    final encoded = profileImageBase64;
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } on FormatException {
      return null;
    }
  }

  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAdmin => role == UserRole.admin;

  factory UserProfile.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return UserProfile(
      uid: document.id,
      email: data['email']?.toString() ?? '',
      displayName: data['displayName']?.toString() ?? '',
      username: data['username']?.toString() ?? '',
      emailVerificationRequired: data['emailVerificationRequired'] == true,
      role: UserRole.fromStorageValue(data['role']),
      profileImageUrl: data['profileImageUrl']?.toString(),
      profileImageBase64: data['profileImageBase64']?.toString(),
      createdAt: asFirestoreDate(data['createdAt']),
      updatedAt: asFirestoreDate(data['updatedAt']),
    );
  }

  /// Used while the profile document is still loading or unavailable, so the
  /// application defaults to the least privileged role.
  static UserProfile fallback({required String uid, required String email}) {
    return UserProfile(
      uid: uid,
      email: email,
      displayName: '',
      role: UserRole.student,
      profileImageUrl: null,
      createdAt: null,
      updatedAt: null,
    );
  }
}
