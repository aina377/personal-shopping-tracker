import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../auth/auth_service.dart';
import '../models/user_profile.dart';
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
class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({required this.profile, super.key});

  final UserProfile profile;

  Future<void> _signOut(BuildContext context) async {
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
    final name = profile.displayName.isEmpty
        ? profile.email
        : profile.displayName;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'PERSONAL SHOPPING TRACKER',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            SizedBox(height: 5),
            Text(
              'Admin Dashboard',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => _signOut(context),
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: adminGreen.withValues(alpha: 0.15),
                  child: const Icon(Icons.shield_outlined, color: adminGreen),
                ),
                title: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Signed in as administrator'),
                    if (profile.email.isNotEmpty && profile.email != name)
                      Text(profile.email, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Administration',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.category_outlined),
                title: const Text('Manage Categories'),
                subtitle: const Text(
                  'Create, view, update and delete expense categories',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(
                  context,
                ).pushNamed(AppRoutes.adminCategories, arguments: profile.uid),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Profile'),
                subtitle: const Text('View and update your account'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.profile, arguments: profile),
              ),
            ),
            const SizedBox(height: 20),
            Card(
              color: adminGreen.withValues(alpha: 0.08),
              elevation: 0,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.privacy_tip_outlined, color: adminGreen),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Student spending, budgets, shopping lists and alerts '
                        'stay private. The administrator account cannot open '
                        'them.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
