import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';

/// Creates and reads the application profile stored in `users/{uid}`.
///
/// Role elevation is deliberately excluded. An administrator profile is
/// created by setting `role: "admin"` by hand in the Firebase Console, as
/// described in `docs/admin_setup.md`.
class ProfileService {
  ProfileService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _profileReference(String uid) =>
      _firestore.collection('users').doc(uid);

  Future<void> ensureStudentProfile(User user) async {
    final reference = _profileReference(user.uid);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(reference);

      // An existing document is never overwritten, so an administrator can
      // never be demoted to a student by signing in again.
      if (existing.exists) return;

      transaction.set(reference, <String, dynamic>{
        'email': user.email ?? '',
        'displayName': user.displayName ?? '',
        'role': UserRole.student.storageValue,
        'createdAt': FieldValue.serverTimestamp(),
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

  /// UCD005. Removes the profile document only; the caller is responsible for
  /// deleting the student's expenses, budgets, shopping list and
  /// notifications first.
  Future<void> deleteProfile(String uid) async {
    final settings = await _profileReference(uid).collection('settings').get();
    final batch = _firestore.batch();
    for (final document in settings.docs) {
      batch.delete(document.reference);
    }
    batch.delete(_profileReference(uid));
    await batch.commit();
  }
}
