import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_routes.dart';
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
/// profile (where they also sign out). Nothing on this screen reads a student
/// expense, budget, shopping list or notification: the SRS forbids it
/// (SRS 2.3) and the Firestore rules deny it.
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
  late final Stream<List<Category>> _categoriesStream;

  @override
  void initState() {
    super.initState();
    _categoriesStream =
        widget.categoriesStream ?? CategoryService().watchCategories();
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
            final recent = _recentlyChanged(categories);

            Widget reveal(int step, Widget child) => FadeSlideIn(
              delay: Duration(milliseconds: 220 + step * 70),
              child: child,
            );

            return SingleChildScrollView(
              padding: EdgeInsets.only(bottom: 32 + bottomInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ConsoleHero(
                    profile: profile,
                    name: name,
                    categories: categories,
                    now: widget.now ?? DateTime.now(),
                    onOpenProfile: _openProfile,
                    onOpenCategories: _openCategories,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        reveal(0, const GroupLabel('Manage')),
                        const SizedBox(height: 10),
                        reveal(
                          0,
                          _CatalogueCard(
                            categories: categories,
                            onTap: _openCategories,
                          ),
                        ),
                        const SizedBox(height: 14),
                        reveal(
                          1,
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _SmallTile(
                                    icon: Icons.manage_accounts_rounded,
                                    colors: AppColors.violet,
                                    title: 'My profile',
                                    subtitle: 'Account and sign out',
                                    onTap: _openProfile,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: _SmallTile(
                                    icon: Icons.auto_awesome_rounded,
                                    colors: AppColors.cyanPair,
                                    title: _keywordTitle(categories),
                                    subtitle: 'Power category suggestions',
                                    onTap: _openCategories,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (recent.isNotEmpty) ...[
                          const SizedBox(height: 26),
                          reveal(2, const GroupLabel('Recently changed')),
                          const SizedBox(height: 10),
                          reveal(
                            2,
                            _RecentList(
                              categories: recent,
                              onTap: _openCategories,
                            ),
                          ),
                        ],
                        const SizedBox(height: 26),
                        reveal(3, const _PrivacyNote()),
                        const SizedBox(height: 24),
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

DateTime? _changedAt(Category category) =>
    category.updatedAt ?? category.createdAt;

/// The three categories changed most recently; empty while no category has a
/// date.
List<Category> _recentlyChanged(List<Category>? categories) {
  final dated = [
    for (final category in categories ?? const <Category>[])
      if (_changedAt(category) != null) category,
  ]..sort((a, b) => _changedAt(b)!.compareTo(_changedAt(a)!));
  return dated.take(3).toList();
}

String _keywordTitle(List<Category>? categories) {
  if (categories == null) return 'Keywords';
  final count = categories.fold<int>(
    0,
    (sum, category) => sum + category.keywords.length,
  );
  return '$count ${count == 1 ? 'keyword' : 'keywords'}';
}

// --------------------------------------------------------------------- hero

/// Midnight header: the administrator, and the make-up of the catalogue as a
/// ring that tilts towards the finger.
class _ConsoleHero extends StatelessWidget {
  const _ConsoleHero({
    required this.profile,
    required this.name,
    required this.categories,
    required this.now,
    required this.onOpenProfile,
    required this.onOpenCategories,
  });

  final UserProfile profile;
  final String name;

  /// Null until the catalogue has loaded.
  final List<Category>? categories;
  final DateTime now;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenCategories;

  @override
  Widget build(BuildContext context) {
    final categories = this.categories;
    final total = categories?.length;
    final defaults = categories?.where((category) => category.isDefault).length;
    final custom = total == null || defaults == null ? null : total - defaults;
    final recent = _recentlyChanged(categories);
    final latest = recent.isEmpty ? null : _changedAt(recent.first);

    return AdminHeader(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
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
                    icon: Icons.person_rounded,
                    tooltip: 'Profile and sign out',
                    size: 44,
                    onPressed: onOpenProfile,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FadeSlideIn(
              delay: const Duration(milliseconds: 70),
              child: Row(
                children: [
                  Tooltip(
                    message: 'My account',
                    child: Pressable(
                      onTap: onOpenProfile,
                      child: SpinningRing(
                        thickness: 2.5,
                        gap: 3,
                        colors: const [
                          adminAccent,
                          Color(0xFF818CF8),
                          AppColors.lilac,
                          adminAccent,
                        ],
                        child: ProfileAvatar(
                          profile: profile,
                          radius: 30,
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          foregroundColor: Colors.white,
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
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                        if (profile.email.isNotEmpty && profile.email != name)
                          Text(
                            profile.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FadeSlideIn(
              delay: const Duration(milliseconds: 140),
              child: TiltOnTouch(
                child: Pressable(
                  scale: 0.98,
                  onTap: onOpenCategories,
                  child: GlassCard(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            BudgetRing(
                              progress: total == null || total == 0
                                  ? 0
                                  : defaults! / total,
                              size: 116,
                              strokeWidth: 11,
                              colors: const [Color(0xFF818CF8), adminAccent],
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _Count(total, size: 30),
                                  Text(
                                    'categories',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.65,
                                      ),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                children: [
                                  _Legend(
                                    color: adminAccent,
                                    label: 'Default',
                                    value: defaults,
                                  ),
                                  const SizedBox(height: 10),
                                  _Legend(
                                    color: Colors.white.withValues(alpha: 0.35),
                                    label: 'Custom',
                                    value: custom,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Icon(
                              Icons.history_rounded,
                              size: 17,
                              color: adminAccent,
                            ),
                            const SizedBox(width: 8),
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
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A white figure that counts up; a dash while loading.
class _Count extends StatelessWidget {
  const _Count(this.value, {this.size = 20});

  final int? value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.white,
      fontSize: size,
      height: 1.15,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    );
    final value = this.value;
    return value == null
        ? Text('-', style: style)
        : AnimatedCount(value: value, style: style);
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final int? value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadii.sm + 2),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _Count(value),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- body

/// The main entry point of the console: a wide aurora tile with a preview of
/// the catalogue.
class _CatalogueCard extends StatelessWidget {
  const _CatalogueCard({required this.categories, required this.onTap});

  final List<Category>? categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final categories = this.categories ?? const <Category>[];
    final preview = categories.take(5).toList();
    final extra = categories.length - preview.length;
    final radius = BorderRadius.circular(AppRadii.lg);

    return Pressable(
      scale: 0.98,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: AppShadows.glow(AppColors.cyan, strength: 0.25),
        ),
        child: SheenBorder(
          radius: AppRadii.lg,
          strength: 0.1,
          child: AuroraBackground(
            gradient: AppGradients.admin,
            blobs: AuroraBlob.midnight,
            borderRadius: radius,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: radius,
                splashColor: Colors.white.withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const GradientIconTile(
                            icon: Icons.category_rounded,
                            colors: AppColors.cyanPair,
                            size: 52,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Categories',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Create, view, update and delete expense '
                                  'categories',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.7),
                                    fontSize: 12.5,
                                    height: 1.35,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: AppColors.midnight,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      if (preview.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            SizedBox(
                              height: 40,
                              width: 30.0 * preview.length + 10,
                              child: Stack(
                                children: [
                                  for (var i = 0; i < preview.length; i++)
                                    Positioned(
                                      left: 30.0 * i,
                                      child: Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        child: CategoryBadge(
                                          iconName: preview[i].icon,
                                          size: 36,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                extra > 0
                                    ? '+$extra more'
                                    : 'Shared with every student',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: adminAccent,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallTile extends StatelessWidget {
  const _SmallTile({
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
    final dark = AppColors.isDark;
    return SoftCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Stack(
          children: [
            Positioned(
              right: -46,
              top: -46,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colors.last.withValues(alpha: dark ? 0.3 : 0.12),
                      colors.last.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GradientIconTile(icon: icon, colors: colors, size: 44),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: adminInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentList extends StatelessWidget {
  const _RecentList({required this.categories, required this.onTap});

  final List<Category> categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (var index = 0; index < categories.length; index++) ...[
                if (index > 0) const Divider(indent: 70, endIndent: 16),
                InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
                    child: Row(
                      children: [
                        CategoryBadge(
                          iconName: categories[index].icon,
                          size: 42,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            categories[index].categoryName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: adminInk,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          formatAdminDate(_changedAt(categories[index])),
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const GradientIconTile(
            icon: Icons.lock_rounded,
            colors: AppColors.indigo,
            size: 44,
          ),
          const SizedBox(width: 14),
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
                const SizedBox(height: 4),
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
        const SizedBox(width: 6),
        // Shrinks on a narrow phone or with large text.
        Flexible(
          child: Text(
            'Personal Shopping Tracker  •  Admin',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
