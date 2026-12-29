import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/auth_service.dart';
import '../legal/terms_of_use.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/ui/ui.dart';
import 'account_deletion_service.dart';
import 'delete_account_flow.dart';
import 'profile_photo_flow.dart';
import 'profile_update_sheets.dart';

/// UCD003 View Account, UCD004 Update Account and UCD005 Delete Account, plus
/// the appearance setting and signing out.
///
/// The class name and constructor are fixed because the shared route table in
/// `lib/app_routes.dart` points at them.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    required this.profile,
    this.profileStream,
    this.hasPassword,
    this.signOut,
    super.key,
  });

  final UserProfile profile;

  /// Injected only by tests and previews; the app watches the profile
  /// document in Firestore.
  final Stream<UserProfile?>? profileStream;

  /// Injected only by tests and previews; the app asks Firebase
  /// Authentication whether the account has a password.
  final bool? hasPassword;

  /// Injected only by tests and previews; the app signs out of Firebase
  /// Authentication and Google.
  final Future<void> Function()? signOut;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // Created on first use, so the screen can be drawn without Firebase.
  late final ProfileService _profileService = ProfileService();
  late final Stream<UserProfile?> _profileStream;
  bool _signingOut = false;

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

  Future<void> _signOut() async {
    if (_signingOut) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        icon: Icons.logout_rounded,
        title: 'Sign out?',
        message:
            'You will need to log in again to see your expenses and budgets.',
        confirmLabel: 'Sign out',
        onConfirm: () => Navigator.pop(dialogContext, true),
        onCancel: () => Navigator.pop(dialogContext, false),
      ),
    );
    if (confirmed != true || !mounted) return;

    final navigator = Navigator.of(context);
    setState(() => _signingOut = true);
    try {
      await (widget.signOut ?? AuthService().signOut)();
    } catch (error) {
      if (!mounted) return;
      setState(() => _signingOut = false);
      showAppMessage(
        context,
        'Unable to sign out. Please try again.\n$error',
        isError: true,
      );
      return;
    }

    // The authentication listener has already put the login page at the
    // bottom of the stack; closing the screens above it reveals it.
    navigator.popUntil((route) => route.isFirst);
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

  bool _hasGoogle() {
    final injected = widget.hasPassword;
    // A preview without a password can only be a Google account.
    if (injected != null) return !injected;
    final User? user = FirebaseAuth.instance.currentUser;
    return user?.providerData.any(
          (provider) => provider.providerId == 'google.com',
        ) ??
        false;
  }

  String _signInLabel(bool hasPassword) {
    final google = _hasGoogle();
    if (hasPassword && google) return 'Google & Password';
    if (google) return 'Google';
    return 'Password';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserProfile?>(
      stream: _profileStream,
      initialData: widget.profile,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const _ProfileLoadError();

        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final profile = snapshot.data;
        if (profile == null) return const _ProfileLoadError();

        return _buildProfile(profile);
      },
    );
  }

  Widget _buildProfile(UserProfile profile) {
    final hasPassword = _hasPassword();

    Widget reveal(int step, Widget child) => FadeSlideIn(
      delay: Duration(milliseconds: 160 + step * 70),
      child: child,
    );

    return AuroraScrollPage(
      title: 'My Account',
      overline: 'Profile',
      gradient: profile.isAdmin ? AppGradients.admin : AppGradients.hero,
      blobs: profile.isAdmin ? AuroraBlob.midnight : AuroraBlob.iris,
      bodyPadding: const EdgeInsets.fromLTRB(20, 26, 20, 36),
      hero: _ProfileHero(
        profile: profile,
        signInLabel: _signInLabel(hasPassword),
        onChangePhoto: () => _changePhoto(profile),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              reveal(0, const GroupLabel('Account')),
              const SizedBox(height: 10),
              reveal(
                0,
                _SettingsGroup(
                  children: [
                    _SettingsTile(
                      icon: Icons.badge_rounded,
                      colors: AppColors.iris,
                      title: 'Name',
                      value: profile.displayName.trim().isEmpty
                          ? 'No name set'
                          : profile.displayName.trim(),
                      onTap: () => _editName(profile),
                    ),
                    _SettingsTile(
                      icon: Icons.alternate_email_rounded,
                      colors: AppColors.sky,
                      title: 'Username',
                      value: profile.username.isEmpty
                          ? 'Not set'
                          : '@${profile.username}',
                      note: profile.username.isEmpty
                          ? 'Set one to log in with it instead of your '
                                'email.'
                          : null,
                      onTap: () => _editUsername(profile),
                    ),
                    _SettingsTile(
                      icon: Icons.mail_rounded,
                      colors: AppColors.cyanPair,
                      title: 'Email address',
                      value: profile.email,
                      note: 'Your login identity. It cannot be changed.',
                      titleBadge: const _LockedChip(),
                    ),
                    _SettingsTile(
                      icon: Icons.event_available_rounded,
                      colors: AppColors.amber,
                      title: 'Date joined',
                      value: _formatJoinDate(profile.createdAt),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              reveal(1, const GroupLabel('Security')),
              const SizedBox(height: 10),
              reveal(
                1,
                _SettingsGroup(
                  children: [
                    if (hasPassword)
                      _SettingsTile(
                        icon: Icons.lock_reset_rounded,
                        colors: AppColors.violet,
                        title: 'Change password',
                        note: 'Update the password you log in with',
                        onTap: _changePassword,
                      )
                    else
                      _SettingsTile(
                        icon: Icons.password_rounded,
                        colors: AppColors.violet,
                        title: 'Set a password',
                        note: 'Also log in with your username or email',
                        onTap: _setPassword,
                      ),
                  ],
                ),
              ),
              if (!hasPassword) ...[
                const SizedBox(height: 12),
                reveal(
                  1,
                  const InfoBanner(
                    leading: GoogleLogo(size: 18),
                    message:
                        'You sign in with Google, so this account has no '
                        'password yet. Set one to also log in with your '
                        'username or email address.',
                  ),
                ),
              ],
              const SizedBox(height: 26),
              reveal(2, const GroupLabel('Appearance')),
              const SizedBox(height: 10),
              reveal(2, const _AppearancePicker()),
              const SizedBox(height: 26),
              // Students read the Terms of Use; the administrator reads the
              // shorter Administrator Terms.
              reveal(2, const GroupLabel('About')),
              const SizedBox(height: 10),
              reveal(2, _TermsCard(isAdmin: profile.isAdmin)),
              const SizedBox(height: 26),
              reveal(
                3,
                _SignOutCard(
                  email: profile.email,
                  busy: _signingOut,
                  onTap: _signOut,
                ),
              ),
              // Administrator accounts cannot be deleted from the app.
              if (!profile.isAdmin) ...[
                const SizedBox(height: 26),
                reveal(4, const GroupLabel('Danger zone', danger: true)),
                const SizedBox(height: 10),
                reveal(4, _DeleteAccountCard(onDelete: _deleteAccount)),
              ],
              const SizedBox(height: 30),
              const _Footer(),
            ],
          ),
        ),
      ],
    );
  }
}

/// UCD003 alternative course: the profile could not be read.
class _ProfileLoadError extends StatelessWidget {
  const _ProfileLoadError();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const AppPageTitle('My Account', overline: 'Profile'),
      ),
      body: const Center(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Unable to load profile. Please try again.',
          colors: AppColors.rose,
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- hero

/// The hero content: the photo in a turning ring, the name, and a glass strip
/// with the account's key facts.
class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.profile,
    required this.signInLabel,
    required this.onChangePhoto,
  });

  final UserProfile profile;
  final String signInLabel;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName.trim();
    final isAdmin = profile.isAdmin;

    return Column(
      children: [
        FadeSlideIn(
          delay: const Duration(milliseconds: 60),
          offset: const Offset(0, 14),
          child: _HeroAvatar(profile: profile, onChangePhoto: onChangePhoto),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 110),
          child: Column(
            children: [
              Text(
                name.isEmpty ? 'No name set' : name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                  height: 1.15,
                ),
              ),
              if (profile.username.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '@${profile.username}',
                  style: const TextStyle(
                    color: AppColors.spark,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                profile.email,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.62),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        FadeSlideIn(
          delay: const Duration(milliseconds: 170),
          child: GlassFactStrip(
            facts: [
              GlassFact(
                icon: Icons.event_available_rounded,
                label: 'Joined',
                value: _formatShortJoinDate(profile.createdAt),
              ),
              GlassFact(
                icon: Icons.key_rounded,
                label: 'Sign-in',
                value: signInLabel,
              ),
              GlassFact(
                icon: isAdmin ? Icons.shield_rounded : Icons.school_rounded,
                label: 'Role',
                value: isAdmin ? 'Admin' : 'Student',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The photo inside a slowly turning gradient ring, with a camera badge.
/// Tapping either changes the photo. The photo is stored inside the profile
/// document (Cloud Storage is not enabled).
class _HeroAvatar extends StatelessWidget {
  const _HeroAvatar({required this.profile, required this.onChangePhoto});

  final UserProfile profile;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = profile.profileImageBytes != null;

    return Semantics(
      button: true,
      label: hasPhoto ? 'Change profile photo' : 'Add profile photo',
      child: Pressable(
        onTap: onChangePhoto,
        scale: 0.94,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            SpinningRing(
              thickness: 3,
              gap: 5,
              colors: profile.isAdmin
                  ? const [
                      AppColors.spark,
                      Color(0xFF818CF8),
                      AppColors.lilac,
                      AppColors.spark,
                    ]
                  : const [
                      AppColors.spark,
                      AppColors.lilac,
                      AppColors.pink,
                      AppColors.spark,
                    ],
              child: ProfileAvatar(
                profile: profile,
                radius: 50,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                foregroundColor: Colors.white,
              ),
            ),
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.spark, AppColors.lilac],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: profile.isAdmin
                        ? AppColors.midnight
                        : AppColors.night,
                    width: 3,
                  ),
                  boxShadow: AppShadows.glow(AppColors.spark, strength: 0.4),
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
    );
  }
}

// ----------------------------------------------------------------- settings

/// One card holding a list of [_SettingsTile]s separated by hairlines. The
/// ripple of each row stays inside the card's rounded corners.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children, this.borderColor});

  final List<Widget> children;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: EdgeInsets.zero,
      borderColor: borderColor,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0) const Divider(indent: 70, endIndent: 16),
                children[index],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.colors,
    required this.title,
    this.value,
    this.note,
    this.titleBadge,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final List<Color> colors;

  /// The setting's name; small above [value] when there is one.
  final String title;
  final String? value;
  final String? note;

  /// Shown beside a small [title], for example "Locked".
  final Widget? titleBadge;

  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    final titleColor = danger ? AppColors.dangerText : AppColors.ink;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            GradientIconTile(icon: icon, colors: colors, size: 40, glow: false),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (value != null) ...[
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (titleBadge != null) ...[
                          const SizedBox(width: 8),
                          titleBadge!,
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ] else
                    Text(
                      title,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  if (note != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      note!,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: danger ? AppColors.dangerText : AppColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Marks the email address as fixed.
class _LockedChip extends StatelessWidget {
  const _LockedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 11, color: AppColors.muted),
          const SizedBox(width: 3),
          Text(
            'Locked',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- appearance

/// Chooses the light or dark appearance, or follows the phone, from three
/// small previews of the app. Kept on this device only.
class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppAppearance.instance,
      builder: (context, mode, _) {
        final phoneIsDark =
            MediaQuery.platformBrightnessOf(context) == Brightness.dark;
        final caption = switch (mode) {
          ThemeMode.system =>
            'Follows your phone, which is in '
                '${phoneIsDark ? 'dark' : 'light'} mode now.',
          ThemeMode.light => 'Always light, whatever your phone uses.',
          ThemeMode.dark => 'Always dark: easier on the eyes at night.',
        };

        return SoftCard(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (final option in ThemeMode.values) ...[
                    if (option != ThemeMode.values.first)
                      const SizedBox(width: 10),
                    Expanded(
                      child: _ThemeOption(
                        mode: option,
                        selected: option == mode,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft.withValues(
                    alpha: AppColors.isDark ? 0.55 : 0.8,
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: AppColors.primaryDeep,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, ?current],
                        ),
                        child: Text(
                          caption,
                          key: ValueKey(mode),
                          style: TextStyle(
                            color: AppColors.inkSoft,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({required this.mode, required this.selected});

  final ThemeMode mode;
  final bool selected;

  IconData get _icon => switch (mode) {
    ThemeMode.system => Icons.brightness_auto_rounded,
    ThemeMode.light => Icons.light_mode_rounded,
    ThemeMode.dark => Icons.dark_mode_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final label = AppAppearance.labelFor(mode);
    const radius = 18.0;

    return Semantics(
      button: true,
      selected: selected,
      label: '$label appearance',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.95,
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          AppAppearance.instance.choose(mode);
        },
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    gradient: selected
                        ? AppGradients.primary
                        : LinearGradient(
                            colors: [
                              AppColors.borderStrong,
                              AppColors.borderStrong,
                            ],
                          ),
                    boxShadow: selected
                        ? AppShadows.glow(
                            AppColors.violetBright,
                            strength: 0.35,
                          )
                        : const [],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius - 2.5),
                    child: SizedBox(
                      height: 104,
                      child: switch (mode) {
                        ThemeMode.light => const _MiniScreen(dark: false),
                        ThemeMode.dark => const _MiniScreen(dark: true),
                        ThemeMode.system => const _SplitMiniScreen(),
                      },
                    ),
                  ),
                ),
                Positioned(
                  top: -6,
                  right: -6,
                  child: AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutBack,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppGradients.primary,
                        border: Border.all(color: AppColors.surface, width: 2),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _icon,
                  size: 15,
                  color: selected ? AppColors.primaryDeep : AppColors.muted,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? AppColors.ink : AppColors.inkSoft,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A tiny drawing of the dashboard in the light or dark appearance. Its
/// colours are fixed: it shows that appearance, not the one on screen.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final background = dark ? const Color(0xFF0A0B1C) : const Color(0xFFF5F6FB);
    final card = dark ? const Color(0xFF1A1D3B) : Colors.white;
    final border = dark ? const Color(0xFF2A2E52) : const Color(0xFFE4E7F2);
    final line = dark ? const Color(0xFF353A66) : const Color(0xFFE2E5F1);

    Widget block({required Color accent, double height = 22}) => Container(
      height: height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 3,
              decoration: BoxDecoration(
                color: line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );

    return ColoredBox(
      color: background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
            decoration: const BoxDecoration(
              gradient: AppGradients.hero,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(10)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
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
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 18,
                      height: 3,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  height: 12,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: block(accent: AppColors.iris.last)),
                    const SizedBox(width: 4),
                    Expanded(child: block(accent: AppColors.fuchsia.last)),
                  ],
                ),
                const SizedBox(height: 4),
                block(accent: AppColors.amber.last, height: 26),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "System": the light drawing with the dark one across its right half.
class _SplitMiniScreen extends StatelessWidget {
  const _SplitMiniScreen();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      fit: StackFit.expand,
      children: [
        _MiniScreen(dark: false),
        ClipPath(clipper: _DiagonalHalf(), child: _MiniScreen(dark: true)),
      ],
    );
  }
}

class _DiagonalHalf extends CustomClipper<Path> {
  const _DiagonalHalf();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width * 0.66, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width * 0.34, size.height)
    ..close();

  @override
  bool shouldReclip(_DiagonalHalf oldClipper) => false;
}

// ---------------------------------------------------------- terms of use

class _TermsCard extends StatelessWidget {
  const _TermsCard({required this.isAdmin});

  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final title = isAdmin ? 'Administrator Terms' : 'Terms of Use';
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: SoftCard(
        onTap: () =>
            isAdmin ? showAdministratorTerms(context) : showTermsOfUse(context),
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            const GradientIconTile(
              icon: Icons.description_outlined,
              colors: AppColors.sky,
              size: 40,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isAdmin
                        ? 'Your role and how student data is protected'
                        : 'What the app keeps and how it may be used',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sign out

class _SignOutCard extends StatelessWidget {
  const _SignOutCard({
    required this.email,
    required this.busy,
    required this.onTap,
  });

  final String email;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Sign out',
      excludeSemantics: true,
      child: SoftCard(
        onTap: busy ? null : onTap,
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            const GradientIconTile(
              icon: Icons.logout_rounded,
              colors: AppColors.indigo,
              size: 40,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sign out',
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Signed in as $email',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (busy)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            else
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: AppColors.primaryDeep,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// UCD005 entry point. The flow itself warns and asks for confirmation.
class _DeleteAccountCard extends StatelessWidget {
  const _DeleteAccountCard({required this.onDelete});

  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    return _SettingsGroup(
      borderColor: AppColors.danger.withValues(alpha: 0.28),
      children: [
        _SettingsTile(
          icon: Icons.delete_forever_rounded,
          colors: AppColors.rose,
          title: 'Delete account',
          note:
              'Permanently removes your expenses, budgets, shopping list and '
              'notifications. This cannot be undone.',
          danger: true,
          onTap: onDelete,
        ),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ShaderMask(
          shaderCallback: (bounds) => AppGradients.primary.createShader(bounds),
          child: const Icon(
            Icons.shopping_bag_rounded,
            size: 22,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Personal Shopping Tracker',
          style: TextStyle(
            color: AppColors.inkSoft,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'UiTM Jasin',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

const List<String> _months = <String>[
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

/// Written by hand because the project does not depend on `intl`.
String _formatJoinDate(DateTime? date) {
  if (date == null) return 'Not available';
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

/// "Nov 2026", for the hero strip.
String _formatShortJoinDate(DateTime? date) {
  if (date == null) return '—';
  return '${_months[date.month - 1].substring(0, 3)} ${date.year}';
}
