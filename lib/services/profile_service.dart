import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';
import '../utils/username.dart';

/// Creates and reads the application profile stored in `users/{uid}`.
///
/// Role elevation is deliberately excluded: no existing profile ever changes
/// role here. See `docs/admin_setup.md` and `AdminAccountService` for how
/// administrator accounts are made.
class ProfileService {
  ProfileService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _profileReference(String uid) =>
      _firestore.collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> _usernameReference(String username) =>
      _firestore.collection('usernames').doc(username);

  /// Creates the student profile on first sign-in.
  ///
  /// When [username] is given (the register screen) it is claimed in the same
  /// transaction as the profile, so a profile never exists without the username
  /// that belongs to it. Throws [UsernameTakenException] when someone else
  /// holds it.
  Future<void> ensureStudentProfile(
    User user, {
    String? username,
    bool requireEmailVerification = false,
  }) async {
    final reference = _profileReference(user.uid);
    final name = username == null ? null : normalizeUsername(username);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(reference);

      // An existing document is never overwritten, so an administrator can
      // never be demoted to a student by signing in again.
      if (existing.exists) return;

      if (name != null) {
        final claimed = await transaction.get(_usernameReference(name));
        if (claimed.exists) throw const UsernameTakenException();
        transaction.set(_usernameReference(name), <String, dynamic>{
          'uid': user.uid,
          'email': user.email ?? '',
        });
      }

      transaction.set(reference, <String, dynamic>{
        'email': user.email ?? '',
        'displayName': user.displayName ?? '',
        'role': UserRole.student.storageValue,
        // Always present, so every profile document has the same fields. Empty
        // until the user sets a username.
        'username': name ?? '',
        'emailVerificationRequired': requireEmailVerification,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// True when nobody holds [username]. Readable before signing in, so the
  /// register screen can check it first.
  Future<bool> isUsernameAvailable(String username) async {
    final snapshot = await _usernameReference(normalizeUsername(username))
        .get();
    return !snapshot.exists;
  }

  /// The email address a username signs in with, or null when there is no such
  /// username. This is what lets a student log in or reset a password by
  /// username, since Firebase Authentication only knows email addresses.
  Future<String?> emailForUsername(String username) async {
    final snapshot = await _usernameReference(normalizeUsername(username))
        .get();
    final email = snapshot.data()?['email']?.toString();
    return snapshot.exists && email != null && email.isNotEmpty ? email : null;
  }

  /// Sets or changes the signed-in user's username, releasing the old one.
  /// Throws [UsernameTakenException] when someone else holds the new name.
  Future<void> setUsername({
    required String uid,
    required String email,
    required String username,
    String previousUsername = '',
  }) async {
    final name = normalizeUsername(username);
    final previous = normalizeUsername(previousUsername);

    await _firestore.runTransaction((transaction) async {
      if (name != previous) {
        final claimed = await transaction.get(_usernameReference(name));
        if (claimed.exists && claimed.data()?['uid'] != uid) {
          throw const UsernameTakenException();
        }
        if (previous.isNotEmpty) {
          transaction.delete(_usernameReference(previous));
        }
        transaction.set(_usernameReference(name), <String, dynamic>{
          'uid': uid,
          'email': email,
        });
      }
      transaction.update(_profileReference(uid), <String, dynamic>{
        'username': name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// UCD003. Emits null while the document has not been created yet.
  Stream<UserProfile?> watchProfile(String uid) {
    return _profileReference(uid).snapshots().map((snapshot) {
      return snapshot.exists ? UserProfile.fromFirestore(snapshot) : null;
    });
  }

  Future<UserProfile?> fetchProfile(String uid) async {
    final snapshot = await _profileReference(uid).get();
    return snapshot.exists ? UserProfile.fromFirestore(snapshot) : null;
  }

  /// UCD004. The email address is the login identity and cannot be changed
  /// here, and the role is never writable from the application.
  Future<void> updateDisplayName({
    required String uid,
    required String displayName,
  }) {
    return _profileReference(uid).update(<String, dynamic>{
      'displayName': displayName.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Saves a profile photo for a student or an administrator.
  ///
  /// Cloud Storage needs the paid Blaze plan, so the photo is stored as a small
  /// base64 JPEG inside the profile document. Throws [ProfileImageTooLargeException]
  /// when [bytes] is over [UserProfile.maxProfileImageBytes]. The role is not
  /// touched, which is what the Firestore rules require.
  Future<void> updateProfileImage({
    required String uid,
    required Uint8List bytes,
  }) {
    if (bytes.isEmpty) throw const FormatException('Empty image.');
    if (bytes.length > UserProfile.maxProfileImageBytes) {
      throw const ProfileImageTooLargeException();
    }
    return _profileReference(uid).update(<String, dynamic>{
      'profileImageBase64': base64Encode(bytes),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Removes the profile photo; the default avatar is shown again.
  Future<void> removeProfileImage(String uid) {
    return _profileReference(uid).update(<String, dynamic>{
      'profileImageBase64': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// UCD005. Removes the profile document only; the caller is responsible for
  /// deleting the student's expenses, budgets, shopping list and
  /// notifications first.
  Future<void> deleteProfile(String uid) async {
    final profile = await _profileReference(uid).get();
    final username = profile.data()?['username']?.toString() ?? '';
    final settings = await _profileReference(uid).collection('settings').get();
    // The push tokens of this student's phones.
    final devices = await _profileReference(uid).collection('devices').get();
    final batch = _firestore.batch();
    // The username is freed so someone else can take it.
    if (username.isNotEmpty) batch.delete(_usernameReference(username));
    for (final document in [...settings.docs, ...devices.docs]) {
      batch.delete(document.reference);
    }
    batch.delete(_profileReference(uid));
    await batch.commit();
  }
}

class ProfileImageTooLargeException implements Exception {
  const ProfileImageTooLargeException();

  @override
  String toString() => 'That photo is too large. Please choose a smaller one.';
}

class UsernameTakenException implements Exception {
  const UsernameTakenException();

  @override
  String toString() => kUsernameTakenMessage;
}
