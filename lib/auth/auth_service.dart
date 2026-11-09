import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/profile_service.dart';

class AuthService {
  AuthService({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    ProfileService? profileService,
  })  : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
        _profileService = profileService ?? ProfileService();

  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final ProfileService _profileService;
  Future<void>? _googleSignInInitialization;

  Future<UserCredential> registerWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final credential = await _firebaseAuth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await _ensureProfile(credential.user);
    return credential;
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

  Future<UserCredential?> signInWithGoogle() async {
    await _ensureGoogleSignInInitialized();

    if (!_googleSignIn.supportsAuthenticate()) {
      throw UnsupportedError(
        'Google Sign-In is only available on supported mobile platforms.',
      );
    }

    try {
      final GoogleSignInAccount googleUser =
          await _googleSignIn.authenticate();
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

  Future<void> _ensureProfile(User? user) async {
    if (user == null) {
      throw StateError('Authentication did not return a user.');
    }
    await _profileService.ensureStudentProfile(user);
  }

  String errorMessage(Object error) {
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
          return 'The email address or password is incorrect.';
        case 'network-request-failed':
          return 'Network error. Please check your internet connection.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a moment and try again.';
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
}
