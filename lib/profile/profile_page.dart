import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/ui/ui.dart';
import 'account_deletion_service.dart';
import 'delete_account_flow.dart';
import 'profile_photo_flow.dart';
import 'profile_update_sheets.dart';

/// UCD003 View Account, UCD004 Update Account and UCD005 Delete Account.
///
/// The class name and constructor are fixed because the shared route table in
/// `lib/app_routes.dart` points at them.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    required this.profile,
    this.profileStream,
    this.hasPassword,
    super.key,
  });

  final UserProfile profile;

  /// Injected only by tests and previews; the app watches the profile
  /// document in Firestore.
  final Stream<UserProfile?>? profileStream;

  /// Injected only by tests and previews; the app asks Firebase
  /// Authentication whether the account has a password.
  final bool? hasPassword;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final ProfileService _profileService = ProfileService();
  late final Stream<UserProfile?> _profileStream;

  @override
  void initState() {
    super.initState();
    // UCD003: watching the document makes an edit visible immediately.
    _profileStream =
        widget.profileStream ??
        _profileService.watchProfile(widget.profile.uid);
  }

  Future<void> _editName(UserProfile profile) async {
    final updated = await showEditNameSheet(context, profile: profile);

    if (!updated || !mounted) return;
    showAppMessage(context, kProfileUpdatedMessage);
  }

  Future<void> _changePhoto(UserProfile profile) {
    return changeProfilePhoto(context, profile: profile);
  }

  Future<void> _editUsername(UserProfile profile) async {
    final updated = await showEditUsernameSheet(context, profile: profile);

    if (!updated || !mounted) return;
    showAppMessage(context, kProfileUpdatedMessage);
  }

  Future<void> _setPassword() async {
    final updated = await showSetPasswordSheet(context);

    if (!updated || !mounted) return;
    // Rebuild so the account now shows "Change password" and the sign-in
    // methods include email and password.
    setState(() {});
    showAppMessage(context, 'Password set. You can now log in with it.');
  }

  Future<void> _changePassword() async {
    final updated = await showChangePasswordSheet(context);

    if (!updated || !mounted) return;
    showAppMessage(context, kProfileUpdatedMessage);
  }

  Future<void> _deleteAccount() async {
    // The messenger is captured first: once the account is gone the
    // authentication state listener replaces this screen.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final deleted = await runDeleteAccountFlow(context);

    if (!deleted) return;

    messenger.showSnackBar(
      const SnackBar(content: Text(kAccountDeletedMessage)),
    );

    // Only this screen is popped; returning to the login page is the job of
    // the authentication state listener.
    if (navigator.canPop()) navigator.pop();
  }

  bool _hasPassword() {
    final injected = widget.hasPassword;
    if (injected != null) return injected;
    final User? user = FirebaseAuth.instance.currentUser;
    return user != null && AccountDeletionService.hasPasswordProvider(user);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const AppPageTitle('My Account', overline: 'Profile'),
      ),
      body: StreamBuilder<UserProfile?>(
        stream: _profileStream,
        initialData: widget.profile,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const _ProfileLoadError();

          if (!snapshot.hasData &&
              snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final profile = snapshot.data;
          if (profile == null) return const _ProfileLoadError();

          final hasPassword = _hasPassword();

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              FadeSlideIn(
                child: _ProfileHeaderCard(
                  profile: profile,
                  onChangePhoto: () => _changePhoto(profile),
                ),
              ),
              const SizedBox(height: 18),
              FadeSlideIn(
                delay: const Duration(milliseconds: 80),
                child: _AccountDetailsCard(profile: profile),
              ),
              const SizedBox(height: 26),
              const SectionHeader(
                'Appearance',
                subtitle: 'Light, dark, or the same as your phone',
              ),
              const SizedBox(height: 12),
              const FadeSlideIn(
                delay: Duration(milliseconds: 110),
                child: _AppearanceCard(),
              ),
              const SizedBox(height: 26),
              const SectionHeader(
                'Update account',
                subtitle: 'Keep your details and sign-in up to date',
              ),
              const SizedBox(height: 12),
              FadeSlideIn(
                delay: const Duration(milliseconds: 140),
                child: SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      _ActionRow(
                        icon: Icons.badge_rounded,
                        colors: AppColors.iris,
                        label: 'Edit name',
                        onTap: () => _editName(profile),
                      ),
                      const Divider(indent: 70, endIndent: 16),
                      _ActionRow(
                        icon: Icons.alternate_email_rounded,
                        colors: AppColors.sky,
                        label: profile.username.isEmpty
                            ? 'Set username'
                            : 'Change username',
                        onTap: () => _editUsername(profile),
                      ),
                      const Divider(indent: 70, endIndent: 16),
                      if (hasPassword)
                        _ActionRow(
                          icon: Icons.lock_reset_rounded,
                          colors: AppColors.violet,
                          label: 'Change password',
                          onTap: _changePassword,
                        )
                      else
                        _ActionRow(
                          icon: Icons.password_rounded,
                          colors: AppColors.violet,
                          label: 'Set a password',
                          onTap: _setPassword,
                        ),
                    ],
                  ),
                ),
              ),
              if (!hasPassword) ...[
                const SizedBox(height: 12),
                const InfoBanner(
                  leading: GoogleLogo(size: 18),
                  message:
                      'You sign in with Google, so this account has no '
                      'password yet. Set one to also log in with your '
                      'username or email address.',
                ),
              ],
              const SizedBox(height: 24),
              if (profile.isAdmin)
                const InfoBanner(
                  icon: Icons.admin_panel_settings_rounded,
                  message:
                      'Administrator accounts are managed in the Firebase '
                      'Console and cannot be deleted from the application.',
                )
              else
                FadeSlideIn(
                  delay: const Duration(milliseconds: 200),
                  child: _DeleteAccountCard(onDelete: _deleteAccount),
                ),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }
}

/// UCD003 alternative course: the profile could not be read.
class _ProfileLoadError extends StatelessWidget {
  const _ProfileLoadError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load profile. Please try again.',
        colors: AppColors.rose,
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.profile,
    required this.onChangePhoto,
  });

  final UserProfile profile;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName.trim();
    final isAdmin = profile.isAdmin;

    return GradientHeroCard(
      gradient: isAdmin ? AppGradients.admin : AppGradients.card,
      glowColor: isAdmin ? AppColors.midnight : AppColors.primaryDeep,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          // The photo is stored inside the profile document (Cloud Storage is
          // not enabled). Tapping the picture or the camera badge changes it.
          Semantics(
            button: true,
            label: 'Change profile photo',
            child: Pressable(
              onTap: onChangePhoto,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(
                        colors: [
                          AppColors.spark,
                          AppColors.lilac,
                          AppColors.pink,
                          AppColors.spark,
                        ],
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isAdmin
                            ? AppColors.midnight
                            : AppColors.primaryDark,
                      ),
                      child: ProfileAvatar(
                        profile: profile,
                        radius: 46,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.spark,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isAdmin
                              ? AppColors.midnight
                              : AppColors.primaryDark,
                          width: 3,
                        ),
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        size: 16,
                        color: AppColors.night,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: onChangePhoto,
            style: TextButton.styleFrom(foregroundColor: AppColors.spark),
            child: Text(
              profile.profileImageBytes == null
                  ? 'Add profile photo'
                  : 'Change photo',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            name.isEmpty ? 'No name set' : name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          if (profile.username.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              '@${profile.username}',
              style: const TextStyle(
                color: AppColors.spark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            profile.email,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          StatusPill(
            label: isAdmin ? 'Administrator' : 'Student',
            color: isAdmin ? AppColors.tealText : AppColors.primaryDeep,
            icon: isAdmin ? Icons.shield_rounded : Icons.school_rounded,
            solid: true,
          ),
        ],
      ),
    );
  }
}

class _AccountDetailsCard extends StatelessWidget {
  const _AccountDetailsCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName.trim();

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Account details',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          _DetailRow(
            icon: Icons.person_rounded,
            label: 'Name',
            value: name.isEmpty ? 'No name set' : name,
          ),
          _DetailRow(
            icon: Icons.alternate_email_rounded,
            label: 'Username',
            value: profile.username.isEmpty
                ? 'Not set'
                : '@${profile.username}',
            note: profile.username.isEmpty
                ? 'Set one to log in with it instead of your email.'
                : null,
          ),
          _DetailRow(
            icon: Icons.lock_rounded,
            label: 'Email address (cannot be changed)',
            value: profile.email,
            note: 'Your email address is your login identity.',
          ),
          _DetailRow(
            icon: Icons.event_rounded,
            label: 'Date joined',
            value: _formatJoinDate(profile.createdAt),
            last: true,
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.note,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? note;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: AppColors.primaryDeep),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    note!,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chooses the light or dark appearance, or follows the phone. Kept on this
/// device only.
class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: AppAppearance.instance,
        builder: (context, mode, _) => SizedBox(
          width: double.infinity,
          child: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.brightness_auto_rounded),
                label: Text('System'),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_rounded),
                label: Text('Light'),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_rounded),
                label: Text('Dark'),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (selection) =>
                AppAppearance.instance.choose(selection.single),
          ),
        ),
      ),
    );
  }
}

/// One tappable row of the "Update account" list.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.colors,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> colors;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
        child: Row(
          children: [
            GradientIconTile(icon: icon, colors: colors, size: 40, glow: false),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

/// UCD005 entry point.
class _DeleteAccountCard extends StatelessWidget {
  const _DeleteAccountCard({required this.onDelete});

  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.dangerSoft, AppColors.dangerSoft],
        ),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GradientIconTile(
                icon: Icons.warning_amber_rounded,
                colors: AppColors.rose,
                size: 40,
                glow: false,
              ),
              SizedBox(width: 12),
              Text(
                'Delete account',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.dangerText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Deleting your account permanently removes your expenses, '
            'budgets, shopping list and notifications. This cannot be '
            'undone.',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.inkSoft,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onDelete,
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            icon: const Icon(Icons.delete_forever_rounded),
            label: const Text('Delete my account'),
          ),
        ],
      ),
    );
  }
}

/// Written by hand because the project does not depend on `intl`.
String _formatJoinDate(DateTime? date) {
  if (date == null) return 'Not available';

  const months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
