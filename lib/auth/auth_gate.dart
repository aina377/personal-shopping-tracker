import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../widgets/ui/ui.dart';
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

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        final User? user = snapshot.data;
        if (user == null) {
          return const LoginPage();
        }

        return StreamBuilder<UserProfile?>(
          key: ValueKey(user.uid),
          stream: _profileService.watchProfile(user.uid),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.hasError) {
              return _ProfileErrorScreen(error: profileSnapshot.error!);
            }

            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return const _LoadingScreen();
            }

            // A missing document means the profile write has not landed yet.
            // Defaulting to the student role keeps the least privilege.
            final profile =
                profileSnapshot.data ??
                UserProfile.fallback(uid: user.uid, email: user.email ?? '');

            if (profile.isAdmin) return widget.adminBuilder(user, profile);

            // A new email-and-password student must verify the address first.
            // Older accounts, Google accounts and the administrator are exempt.
            if (needsEmailVerification(
                  profile: profile,
                  emailVerified: user.emailVerified,
                ) &&
                !_verifiedUids.contains(user.uid)) {
              return VerifyEmailPage(
                email: user.email ?? profile.email,
                onVerified: () => setState(() => _verifiedUids.add(user.uid)),
              );
            }

            return widget.studentBuilder(user, profile);
          },
        );
      },
    );
  }
}

/// True when [profile] belongs to a student who still has to open the link in
/// the verification email.
bool needsEmailVerification({
  required UserProfile profile,
  required bool emailVerified,
}) {
  return !profile.isAdmin && profile.emailVerificationRequired && !emailVerified;
}

/// Branded splash shown while the session and the profile load.
class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FadeSlideIn(child: AuthBrandMark(size: 104)),
          const SizedBox(height: 30),
          const FadeSlideIn(
            delay: Duration(milliseconds: 120),
            child: Text(
              'Personal Shopping Tracker',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            delay: const Duration(milliseconds: 200),
            child: Text(
              'Spend smart. Stay on budget.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 36),
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.8,
              color: AppColors.spark,
            ),
          ),
        ],
      ),
    );
  }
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
