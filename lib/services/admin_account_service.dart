import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/user_profile.dart';
import '../utils/username.dart';
import 'profile_service.dart';

/// Creates the account of another administrator.
typedef CreateAdmin = Future<void> Function({
  required String username,
  required String email,
  required String password,
});

/// Lets a signed-in administrator create the account of another administrator.
///
/// Creating a Firebase Authentication user also signs that user in, which would
/// log the current administrator out. The account is therefore created on a
/// second Firebase app instance. The new account claims its own username there,
/// while the profile is written by the current administrator: the Firestore
/// rules allow only an administrator to create a profile with the admin role.
class AdminAccountService {
  static const String _appName = 'admin-account-creator';

  Future<FirebaseApp> _secondaryApp() async {
    for (final app in Firebase.apps) {
      if (app.name == _appName) return app;
    }
    return Firebase.initializeApp(
      name: _appName,
      options: Firebase.app().options,
    );
  }

  Future<void> createAdmin({
    required String username,
    required String email,
    required String password,
  }) async {
    final name = normalizeUsername(username);
    // Checked before the account exists, as on the student sign-up.
    if (!await ProfileService().isUsernameAvailable(name)) {
      throw const UsernameTakenException();
    }

    final app = await _secondaryApp();
    final auth = FirebaseAuth.instanceFor(app: app);
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw StateError('The account could not be created.');
      }

      final claim = FirebaseFirestore.instanceFor(app: app)
          .collection('usernames')
          .doc(name);
      var claimed = false;
      try {
        // Transactions fail when offline instead of queueing the write, so
        // the account below can be removed again.
        await claim.firestore.runTransaction((transaction) async {
          if ((await transaction.get(claim)).exists) {
            throw const UsernameTakenException();
          }
          transaction.set(claim, <String, dynamic>{
            'uid': user.uid,
            'email': user.email ?? email.trim(),
          });
        });
        claimed = true;

        final firestore = FirebaseFirestore.instance;
        final profile = firestore.collection('users').doc(user.uid);
        await firestore.runTransaction((transaction) async {
          transaction.set(profile, <String, dynamic>{
            'email': user.email ?? email.trim(),
            'displayName': '',
            'role': UserRole.admin.storageValue,
            'username': name,
            'emailVerificationRequired': true,
            'createdByAdmin': FirebaseAuth.instance.currentUser?.uid ?? '',
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
      } catch (_) {
        // An account without its admin profile would sign in as a student.
        try {
          if (claimed) await claim.delete();
          await user.delete();
        } catch (_) {}
        rethrow;
      }

      // A failed send must not undo the account: the verification screen has a
      // "Send the email again" button.
      try {
        await user.sendEmailVerification();
      } catch (_) {}
    } finally {
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }
}
