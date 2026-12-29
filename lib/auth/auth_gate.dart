import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../intro/intro_page.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../widgets/ui/ui.dart';
import 'account_guard.dart';
import 'auth_widgets.dart';
import 'login_page.dart';
import 'verify_email_page.dart';

/// Decides what a signed-in user sees (UCD001 step 2.3 and 2.4).
///
/// The role is read from `users/{uid}.role`, so an administrator reaches the
/// Admin Dashboard and everyone else reaches the Student Dashboard. While the
/// profile is still loading the gate shows a spinner rather than guessing a
/// role.
class AuthGate extends StatefulWidget {
  const AuthGate({
    required this.studentBuilder,
    required this.adminBuilder,
    super.key,
  });

  final Widget Function(User user, UserProfile profile) studentBuilder;
  final Widget Function(User user, UserProfile profile) adminBuilder;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final ProfileService _profileService = ProfileService();

  /// Accounts whose email address was verified during this session, so the
  /// gate moves on at once without waiting for the next profile update.
  final Set<String> _verifiedUids = <String>{};

  StreamSubscription<User?>? _signedInWatcher;

  @override
  void initState() {
    super.initState();
    // Someone who is signed in has been through the introduction (or signed
    // up before it existed), so signing out goes straight to Log in. Only a
    // fresh install, or a new phone, shows the introduction.
    _signedInWatcher = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        unawaited(const IntroStore().markAccepted().catchError((_) {}));
      }
    });
  }

  @override
  void dispose() {
    _signedInWatcher?.cancel();
    super.dispose();
  }

  Widget _screenFor(User user, UserProfile? data) {
    // A missing document means the profile write has not landed yet.
    // Defaulting to the student role keeps the least privilege.
    final profile =
        data ?? UserProfile.fallback(uid: user.uid, email: user.email ?? '');

    // A new email-and-password account must verify the address first.
    // Older accounts, Google accounts and the first administrator are
    // exempt.
    if (needsEmailVerification(
          profile: profile,
          emailVerified: user.emailVerified,
        ) &&
        !_verifiedUids.contains(user.uid)) {
      return VerifyEmailPage(
        email: user.email ?? profile.email,
        forAdmin: profile.isAdmin,
        onVerified: () => setState(() => _verifiedUids.add(user.uid)),
      );
    }

    if (profile.isAdmin) return widget.adminBuilder(user, profile);
    return widget.studentBuilder(user, profile);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const BrandLoadingScreen();
        }

        final User? user = snapshot.data;
        if (user == null) {
          // First launch on this phone: the introduction and the Terms of Use
          // come before Log in and Create account.
          return const IntroGate(child: LoginPage());
        }

        return StreamBuilder<UserProfile?>(
          key: ValueKey(user.uid),
          stream: _profileService.watchProfile(user.uid),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.hasError) {
              return _ProfileErrorScreen(error: profileSnapshot.error!);
            }

            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return const BrandLoadingScreen();
            }

            return AccountGuard(
              profileMissing: profileSnapshot.data == null,
              placeholder: const BrandLoadingScreen(),
              child: _screenFor(user, profileSnapshot.data),
            );
          },
        );
      },
    );
  }
}

/// True when [profile] belongs to an account that still has to open the link in
/// the verification email.
bool needsEmailVerification({
  required UserProfile profile,
  required bool emailVerified,
}) {
  return profile.emailVerificationRequired &&
      !emailVerified &&
      (!profile.isAdmin || profile.createdByAdmin);
}

class _ProfileErrorScreen extends StatelessWidget {
  const _ProfileErrorScreen({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: AuthCard(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Unable to load profile. Please try again.',
          message: '$error',
          colors: AppColors.rose,
          compact: true,
          action: OutlinedButton.icon(
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
          ),
        ),
      ),
    );
  }
}
