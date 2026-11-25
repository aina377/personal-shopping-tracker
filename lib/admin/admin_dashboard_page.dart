import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_routes.dart';
import '../auth/auth_service.dart';
import '../models/app_category.dart';
import '../models/user_profile.dart';
import '../services/category_service.dart';
import '../widgets/category_badge.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/ui/ui.dart';
import 'admin_theme.dart';

/// Landing screen for the administrator (UCD001 step 2.4).
///
/// The administrator only manages the shared category catalogue and their own
/// profile. Nothing on this screen reads a student expense, budget, shopping
/// list or notification: the SRS forbids it (SRS 2.3) and the Firestore rules
/// deny it.
///
/// Keep the class name and the constructor parameters so the route table does
/// not have to change.
class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({
    required this.profile,
    this.categoriesStream,
    this.now,
    super.key,
  });

  final UserProfile profile;

  /// Injected only by tests and previews; the app reads the `categories`
  /// collection.
  final Stream<List<Category>>? categoriesStream;

  /// The time used for the greeting; the current time when null.
  final DateTime? now;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  Stream<List<Category>>? _categoriesStream;

  @override
  void initState() {
    super.initState();
    _categoriesStream =
        widget.categoriesStream ?? CategoryService().watchCategories();
  }

  Future<void> _signOut() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AuthService().signOut();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Unable to sign out. Please try again.\n$error'),
          backgroundColor: const Color(0xFFB42318),
        ),
      );
    }
  }

  void _openCategories() {
    Navigator.of(context)
        .pushNamed(AppRoutes.adminCategories, arguments: widget.profile.uid);
  }

  void _openProfile() {
    Navigator.of(context)
        .pushNamed(AppRoutes.profile, arguments: widget.profile);
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final name = profile.displayName.isEmpty
        ? profile.email
        : profile.displayName;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: adminBackground,
        body: StreamBuilder<List<Category>>(
          stream: _categoriesStream,
          builder: (context, snapshot) {
            final categories = snapshot.data;

            return SingleChildScrollView(
              padding: EdgeInsets.only(bottom: 28 + bottomInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ConsoleHero(
                    profile: profile,
                    name: name,
                    categories: categories,
                    now: widget.now ?? DateTime.now(),
                    onSignOut: _signOut,
                    onOpenProfile: _openProfile,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const FadeSlideIn(
                          delay: Duration(milliseconds: 260),
                          child: SectionHeader(
                            'Manage',
                            subtitle: 'Tools that shape every student\'s app',
                          ),
                        ),
                        const SizedBox(height: 14),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 320),
                          child: _CatalogueCard(
                            categories: categories,
                            onTap: _openCategories,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 390),
                          child: _ActionCard(
                            icon: Icons.manage_accounts_rounded,
                            colors: AppColors.violet,
                            title: 'My profile',
                            subtitle: 'View and update your account',
                            onTap: _openProfile,
                          ),
                        ),
                        const SizedBox(height: 26),
                        const FadeSlideIn(
                          delay: Duration(milliseconds: 450),
                          child: _PrivacyNote(),
                        ),
                        const SizedBox(height: 22),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 500),
                          child: OutlinedButton.icon(
                            onPressed: _signOut,
                            icon: const Icon(Icons.logout_rounded),
                            label: const Text('Sign out'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              foregroundColor: AppColors.danger,
                              side: BorderSide(
                                color: AppColors.danger.withValues(alpha: 0.25),
                                width: 1.3,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const _Footer(),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Midnight header: the administrator, their role and the catalogue figures.
class _ConsoleHero extends StatelessWidget {
  const _ConsoleHero({
    required this.profile,
    required this.name,
    required this.categories,
    required this.now,
    required this.onSignOut,
    required this.onOpenProfile,
  });

  final UserProfile profile;
  final String name;

  /// Null until the catalogue has loaded.
  final List<Category>? categories;
  final DateTime now;
  final VoidCallback onSignOut;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final categories = this.categories;
    final total = categories?.length;
    final defaults = categories?.where((category) => category.isDefault).length;

    // Counts of categories only; no student data is read.
    DateTime? latest;
    for (final category in categories ?? const <Category>[]) {
      final changed = category.updatedAt ?? category.createdAt;
      if (changed != null && (latest == null || changed.isAfter(latest))) {
        latest = changed;
      }
    }

    return AdminHeader(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              offset: const Offset(0, -12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.admin_panel_settings_rounded,
                          size: 16,
                          color: adminAccent,
                        ),
                        SizedBox(width: 7),
                        Text(
                          'ADMIN CONSOLE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  GlassIconButton(
                    icon: Icons.logout_rounded,
                    tooltip: 'Sign out',
                    size: 44,
                    onPressed: onSignOut,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            FadeSlideIn(
              delay: const Duration(milliseconds: 80),
              child: Row(
                children: [
                  Tooltip(
                    message: 'My account',
                    child: Pressable(
                      onTap: onOpenProfile,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: [
                              adminAccent,
                              Color(0xFF818CF8),
                              AppColors.lilac,
                              adminAccent,
                            ],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.midnight,
                          ),
                          child: ProfileAvatar(
                            profile: profile,
                            radius: 30,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.14,
                            ),
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${greetingFor(now)},',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            StatusPill(
                              label: 'Administrator',
                              color: AppColors.tealText,
                              icon: Icons.shield_rounded,
                              solid: true,
                              dense: true,
                            ),
                            if (profile.email.isNotEmpty &&
                                profile.email != name) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  profile.email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.6),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FadeSlideIn(
              delay: const Duration(milliseconds: 160),
              child: Row(
                children: [
                  Expanded(
                    child: _GlassStat(
                      icon: Icons.category_rounded,
                      label: 'Categories',
                      value: total,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GlassStat(
                      icon: Icons.verified_rounded,
                      label: 'Default',
                      value: defaults,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GlassStat(
                      icon: Icons.auto_awesome_rounded,
                      label: 'Custom',
                      value: total == null || defaults == null
                          ? null
                          : total - defaults,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            FadeSlideIn(
              delay: const Duration(milliseconds: 220),
              child: GlassCard(
                radius: AppRadii.md,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 18,
                      color: adminAccent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Last change to the catalogue',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      formatAdminDate(latest),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassStat extends StatelessWidget {
  const _GlassStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;

  /// Null while loading.
  final int? value;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    const valueStyle = TextStyle(
      color: Colors.white,
      fontSize: 26,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    );

    return GlassCard(
      radius: AppRadii.lg,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: adminAccent, size: 20),
          const SizedBox(height: 10),
          if (value == null)
            const Text('-', style: valueStyle)
          else
            AnimatedCount(value: value, style: valueStyle),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// The main entry point of the console, with a preview of the catalogue.
class _CatalogueCard extends StatelessWidget {
  const _CatalogueCard({required this.categories, required this.onTap});

  final List<Category>? categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final categories = this.categories ?? const <Category>[];
    final preview = categories.take(5).toList();
    final extra = categories.length - preview.length;

    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const GradientIconTile(
                icon: Icons.category_rounded,
                colors: AppColors.cyanPair,
                size: 54,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Categories',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: adminInk,
                        letterSpacing: -0.3,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Create, view, update and delete expense categories',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: adminPrimaryDeep,
                  size: 20,
                ),
              ),
            ],
          ),
          if (preview.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  height: 38,
                  width: 30.0 * preview.length + 8,
                  child: Stack(
                    children: [
                      for (var index = 0; index < preview.length; index++)
                        Positioned(
                          left: 30.0 * index,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: CategoryBadge(
                              iconName: preview[index].icon,
                              size: 34,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    extra > 0 ? '+$extra more' : 'Shared with every student',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          GradientIconTile(icon: icon, colors: colors, size: 54),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: adminInk,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.last.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.arrow_forward_rounded,
              color: colors.last,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.surfaceAlt, AppColors.primarySoft],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GradientIconTile(
            icon: Icons.lock_rounded,
            colors: AppColors.indigo,
            size: 44,
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Privacy by design',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: adminInk,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Student spending, budgets, shopping lists and alerts stay '
                  'private. The administrator account cannot open them.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.inkSoft,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.shield_moon_rounded, size: 14, color: AppColors.muted),
        SizedBox(width: 6),
        Text(
          'Personal Shopping Tracker  •  Admin',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
