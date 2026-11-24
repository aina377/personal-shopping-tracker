import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../auth/auth_service.dart';
import '../models/app_category.dart';
import '../models/user_profile.dart';
import '../services/category_service.dart';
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
  const AdminDashboardPage({required this.profile, super.key});

  final UserProfile profile;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  Stream<List<Category>>? _categoriesStream;

  @override
  void initState() {
    super.initState();
    _categoriesStream = CategoryService().watchCategories();
  }

  Future<void> _signOut() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AuthService().signOut();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Unable to sign out. Please try again.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final name = profile.displayName.isEmpty
        ? profile.email
        : profile.displayName;

    return Scaffold(
      backgroundColor: adminBackground,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: adminBackground,
        title: const AdminAppBarTitle('Admin Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _HeroCard(name: name, email: profile.email),
            const SizedBox(height: 16),
            _CatalogueStats(stream: _categoriesStream),
            const SizedBox(height: 28),
            const Text(
              'Manage',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _ActionCard(
              icon: Icons.category_outlined,
              color: const Color(0xFFE2EEE5),
              iconColor: const Color(0xFF3F6B52),
              title: 'Categories',
              subtitle: 'Create, view, update and delete expense categories',
              onTap: () => Navigator.of(
                context,
              ).pushNamed(AppRoutes.adminCategories, arguments: profile.uid),
            ),
            const SizedBox(height: 12),
            _ActionCard(
              icon: Icons.person_outline,
              color: const Color(0xFFE9E5F8),
              iconColor: const Color(0xFF6455AE),
              title: 'My profile',
              subtitle: 'View and update your account',
              onTap: () => Navigator.of(
                context,
              ).pushNamed(AppRoutes.profile, arguments: profile),
            ),
            const SizedBox(height: 28),
            const _PrivacyNote(),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: adminGreenDeep,
                side: const BorderSide(color: Color(0xFFCBD6CE)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gradient welcome card with the administrator's initial, name and role.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.name, required this.email});

  final String name;
  final String email;

  String get _initial {
    final trimmed = name.trim();
    return trimmed.isEmpty ? 'A' : trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [adminGreen, adminGreenDeep],
          ),
        ),
        child: Stack(
          children: [
            // Soft decorative rings in the corner.
            Positioned(
              right: -36,
              top: -36,
              child: _Ring(size: 150, opacity: 0.08),
            ),
            Positioned(
              right: 28,
              bottom: -48,
              child: _Ring(size: 110, opacity: 0.07),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.5),
                        width: 2,
                      ),
                    ),
                    child: Text(
                      _initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome back',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (email.isNotEmpty && email != name)
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12.5,
                            ),
                          ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                size: 14,
                                color: adminGreenDeep,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Administrator',
                                style: TextStyle(
                                  color: adminGreenDeep,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: opacity),
      ),
    );
  }
}

/// Two figures about the catalogue. They are counts of categories only; no
/// student data is read.
class _CatalogueStats extends StatelessWidget {
  const _CatalogueStats({required this.stream});

  final Stream<List<Category>>? stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Category>>(
      stream: stream,
      builder: (context, snapshot) {
        final categories = snapshot.data;
        final count = categories?.length;

        DateTime? latest;
        for (final category in categories ?? const <Category>[]) {
          final changed = category.updatedAt ?? category.createdAt;
          if (changed != null && (latest == null || changed.isAfter(latest))) {
            latest = changed;
          }
        }

        return Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.category_outlined,
                label: 'Categories',
                value: count?.toString() ?? '-',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                icon: Icons.update_outlined,
                label: 'Last change',
                value: formatAdminDate(latest),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: adminCardDecoration(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE2EEE5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: adminGreenDeep),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: adminInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: adminCardDecoration(),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, color: iconColor, size: 27),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: adminInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 12.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: adminGreen.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: adminGreenDeep, size: 22),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Student spending, budgets, shopping lists and alerts stay '
              'private. The administrator account cannot open them.',
              style: TextStyle(fontSize: 13, height: 1.4, color: adminInk),
            ),
          ),
        ],
      ),
    );
  }
}
