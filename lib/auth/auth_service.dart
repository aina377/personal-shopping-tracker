import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../notifications/fcm_service.dart';
import '../services/profile_service.dart';
import '../utils/username.dart';

class AuthService {
  AuthService({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    ProfileService? profileService,
  }) : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _profileService = profileService ?? ProfileService();

  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final ProfileService _profileService;
  Future<void>? _googleSignInInitialization;

  Future<UserCredential> registerWithEmailAndPassword({
    required String email,
    required String password,
    String? username,
  }) async {
    // Checked before the account exists, so a taken username never leaves a
    // half-created account behind.
    if (username != null &&
        !await _profileService.isUsernameAvailable(username)) {
      throw const UsernameTakenException();
    }

    final credential = await _firebaseAuth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    try {
      await _ensureProfile(
        credential.user,
        username: username,
        requireEmailVerification: true,
      );
    } catch (_) {
      // The profile (or the username) could not be saved. Undo the account, so
      // the student can try again instead of meeting "email already in use"
      // with an account that has no profile.
      try {
        await credential.user?.delete();
      } catch (_) {}
      rethrow;
    }

    // The account is already usable once verified; a failed send must not undo
    // the sign-up, because the verification screen has a "Send again" button.
    try {
      await credential.user?.sendEmailVerification();
    } catch (_) {}
    return credential;
  }

  /// Sends the verification email again.
  Future<void> sendVerificationEmail() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) throw StateError('You are not signed in.');
    await user.sendEmailVerification();
  }

  /// Re-reads the account from Firebase and says whether the email address has
  /// been verified (the student opened the link in the email).
  Future<bool> refreshEmailVerified() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return false;
    await user.reload();
    return _firebaseAuth.currentUser?.emailVerified ?? false;
  }

  /// For someone who signed up with a wrong or unreachable email address and
  /// cannot verify it: removes the unverified account, its profile and its
  /// username so they can register again. Refuses a verified account.
  Future<void> cancelUnverifiedSignUp() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return;
    await user.reload();
    final current = _firebaseAuth.currentUser;
    if (current == null || current.emailVerified) {
      throw StateError('This account is already verified.');
    }
    await _profileService.deleteProfile(current.uid);
    await current.delete();
  }

  /// Logs in with a username or an email address plus the password.
  ///
  /// A username is turned into its email address first. An unknown username
  /// fails with the same "incorrect" message as a wrong password, so the login
  /// screen does not reveal which usernames exist.
  Future<UserCredential> signInWithIdentifier({
    required String identifier,
    required String password,
  }) async {
    final typed = identifier.trim();
    if (looksLikeEmail(typed)) {
      return signInWithEmailAndPassword(email: typed, password: password);
    }

    final email = validateUsername(typed) == null
        ? await _profileService.emailForUsername(typed)
        : null;
    if (email == null) {
      throw FirebaseAuthException(code: 'invalid-credential');
    }
    return signInWithEmailAndPassword(email: email, password: password);
  }

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final credential = await _firebaseAuth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await _ensureProfile(credential.user);
    return credential;
  }

  /// Sends Firebase's password reset email to an email address, or to the
  /// address behind a username.
  ///
  /// An address or username with no account is treated as success, so this
  /// screen can never be used to find out who is registered. The caller shows
  /// the same "if an account exists" message either way.
  Future<void> sendPasswordResetEmail(String identifier) async {
    var email = identifier.trim();
    if (!looksLikeEmail(email)) {
      final found = validateUsername(email) == null
          ? await _profileService.emailForUsername(email)
          : null;
      if (found == null) return;
      email = found;
    }

    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') return;
      rethrow;
    }
  }

  /// Gives a Google account a password, so it can also log in with its
  /// username (or email) and that password.
  ///
  /// The email-and-password login is linked to the same account, so nothing is
  /// duplicated: the expenses, budgets and profile stay as they are. Firebase
  /// asks for a recent sign-in first; in that case the student is asked to
  /// confirm with Google, then the password is set.
  ///
  /// Returns false when the student dismissed the Google confirmation.
  Future<bool> setPasswordForGoogleAccount(String password) async {
    final user = _firebaseAuth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw StateError('You are not signed in.');
    }

    final credential = EmailAuthProvider.credential(
      email: email,
      password: password,
    );

    try {
      await user.linkWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      if (error.code != 'requires-recent-login') rethrow;
      final google = await _freshGoogleCredential();
      if (google == null) return false;
      await user.reauthenticateWithCredential(google);
      await user.linkWithCredential(credential);
    }

    // Refreshes the list of sign-in methods the account screen reads.
    await user.reload();
    return true;
  }

  /// A fresh Google credential, or null when the student dismissed the account
  /// chooser.
  Future<AuthCredential?> _freshGoogleCredential() async {
    await _ensureGoogleSignInInitialized();

    if (!_googleSignIn.supportsAuthenticate()) {
      throw UnsupportedError(
        'Google Sign-In is only available on supported mobile platforms.',
      );
    }

    try {
      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();
      final String? idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google Sign-In did not return an ID token.');
      }
      return GoogleAuthProvider.credential(idToken: idToken);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<UserCredential?> signInWithGoogle() async {
    await _ensureGoogleSignInInitialized();

    if (!_googleSignIn.supportsAuthenticate()) {
      throw UnsupportedError(
        'Google Sign-In is only available on supported mobile platforms.',
      );
    }

    try {
      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();
      final String? idToken = googleUser.authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google Sign-In did not return an ID token.');
      }

      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: idToken,
      );

      final userCredential = await _firebaseAuth.signInWithCredential(
        credential,
      );
      await _ensureProfile(userCredential.user);
      return userCredential;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      rethrow;
    }
  }

  Future<void> signOut() async {
    // While still signed in, so this phone stops receiving the student's push
    // alerts. Best effort: it never blocks signing out.
    await FcmService.instance.unregisterDevice(
      uid: _firebaseAuth.currentUser?.uid,
    );

    await _firebaseAuth.signOut();

    try {
      await _ensureGoogleSignInInitialized();
      await _googleSignIn.signOut();
    } catch (_) {
      // Firebase sign-out has already completed. Google sign-out is best effort.
    }
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    _googleSignInInitialization ??= _googleSignIn.initialize();

    try {
      await _googleSignInInitialization;
    } catch (_) {
      _googleSignInInitialization = null;
      rethrow;
    }
  }

  Future<void> _ensureProfile(
    User? user, {
    String? username,
    bool requireEmailVerification = false,
  }) async {
    if (user == null) {
      throw StateError('Authentication did not return a user.');
    }
    await _profileService.ensureStudentProfile(
      user,
      username: username,
      requireEmailVerification: requireEmailVerification,
    );
  }

  String errorMessage(Object error) => authErrorMessage(error);
}

/// The message shown for a failed sign-in or account creation.
String authErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'email-already-in-use':
        return 'An account already exists for this email address.';
      case 'weak-password':
        return 'Please use a stronger password.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'The username, email address or password is incorrect.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
    }
  }

  if (error is UsernameTakenException) return kUsernameTakenMessage;

  // Firestore errors (reading or writing usernames and profiles).
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'The database refused the request. The Firestore security '
            'rules may not be published yet (see docs/admin_setup.md), or '
            'your account is not allowed to do this.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'Network error. Please check your internet connection.';
    }
  }

  if (error is GoogleSignInException) {
    return 'Google Sign-In failed. Please check your Google Play services and try again.';
  }

  if (error is UnsupportedError) {
    return error.message ?? 'Authentication could not be completed.';
  }

  if (error is StateError) {
    return error.message.toString();
  }

  return 'Authentication could not be completed. Please try again.';
}
