import 'package:flutter/material.dart';

import '../app_routes.dart';
import '../auth/auth_service.dart';
import '../models/user_profile.dart';

/// Landing screen for the administrator (UCD001 step 2.4).
///
/// Phase 2 (admin) extends this screen. Keep the class name and the
/// constructor parameters so the route table does not have to change.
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
                leading: const CircleAvatar(child: Icon(Icons.shield_outlined)),
                title: Text(name),
                subtitle: const Text('Signed in as administrator'),
              ),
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
                onTap: () => Navigator.of(
                  context,
                ).pushNamed(AppRoutes.profile, arguments: profile),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
