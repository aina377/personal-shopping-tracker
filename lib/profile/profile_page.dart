import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../widgets/profile_avatar.dart';
import 'account_deletion_service.dart';
import 'delete_account_flow.dart';
import 'profile_photo_flow.dart';
import 'profile_update_sheets.dart';

const Color _primaryGreen = Color(0xFF547A65);
const Color _lightGreen = Color(0xFFEAF0EB);

/// UCD003 View Account, UCD004 Update Account and UCD005 Delete Account.
///
/// The class name and constructor are fixed because the shared route table in
/// `lib/app_routes.dart` points at them.
class ProfilePage extends StatefulWidget {
  const ProfilePage({required this.profile, super.key});

  final UserProfile profile;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final ProfileService _profileService = ProfileService();
  late final Stream<UserProfile?> _profileStream;

  @override
  void initState() {
    super.initState();
    // UCD003: watching the document makes an edit visible immediately.
    _profileStream = _profileService.watchProfile(widget.profile.uid);
  }

  Future<void> _editName(UserProfile profile) async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showEditNameSheet(context, profile: profile);

    if (!updated) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(kProfileUpdatedMessage)),
    );
  }

  Future<void> _changePhoto(UserProfile profile) {
    return changeProfilePhoto(context, profile: profile);
  }

  Future<void> _editUsername(UserProfile profile) async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showEditUsernameSheet(context, profile: profile);

    if (!updated) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(kProfileUpdatedMessage)),
    );
  }

  Future<void> _setPassword() async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showSetPasswordSheet(context);

    if (!updated) return;
    // Rebuild so the account now shows "Change password" and the sign-in
    // methods include email and password.
    setState(() {});
    messenger.showSnackBar(
      const SnackBar(content: Text('Password set. You can now log in with it.')),
    );
  }

  Future<void> _changePassword() async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showChangePasswordSheet(context);

    if (!updated) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(kProfileUpdatedMessage)),
    );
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

  @override
  Widget build(BuildContext context) {
    final User? user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('My Account')),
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

          final hasPassword =
              user != null && AccountDeletionService.hasPasswordProvider(user);

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _ProfileHeaderCard(
                profile: profile,
                onChangePhoto: () => _changePhoto(profile),
              ),
              const SizedBox(height: 18),
              _AccountDetailsCard(profile: profile),
              const SizedBox(height: 18),
              const Text(
                'Update account',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _editName(profile),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit name'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _editUsername(profile),
                icon: const Icon(Icons.alternate_email),
                label: Text(
                  profile.username.isEmpty ? 'Set username' : 'Change username',
                ),
              ),
              const SizedBox(height: 10),
              if (hasPassword)
                OutlinedButton.icon(
                  onPressed: _changePassword,
                  icon: const Icon(Icons.lock_reset_outlined),
                  label: const Text('Change password'),
                )
              else ...[
                OutlinedButton.icon(
                  onPressed: _setPassword,
                  icon: const Icon(Icons.password_outlined),
                  label: const Text('Set a password'),
                ),
                const SizedBox(height: 10),
                const _InfoPanel(
                  icon: Icons.g_mobiledata,
                  message:
                      'You sign in with Google, so this account has no '
                      'password yet. Set one to also log in with your '
                      'username or email address.',
                ),
              ],
              const SizedBox(height: 24),
              if (profile.isAdmin)
                const _InfoPanel(
                  icon: Icons.admin_panel_settings_outlined,
                  message:
                      'Administrator accounts are managed in the Firebase '
                      'Console and cannot be deleted from the application.',
                )
              else
                _DeleteAccountCard(onDelete: _deleteAccount),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 40, color: Colors.red.shade700),
            const SizedBox(height: 12),
            const Text(
              'Unable to load profile. Please try again.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // The photo is stored inside the profile document (Cloud Storage is
            // not enabled). Tapping the picture or the camera badge changes it.
            Semantics(
              button: true,
              label: 'Change profile photo',
              child: GestureDetector(
                onTap: onChangePhoto,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ProfileAvatar(
                      profile: profile,
                      radius: 48,
                      backgroundColor: _lightGreen,
                      foregroundColor: _primaryGreen,
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _primaryGreen,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(
                          Icons.photo_camera,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton(
              onPressed: onChangePhoto,
              child: Text(
                profile.profileImageBytes == null
                    ? 'Add profile photo'
                    : 'Change photo',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              name.isEmpty ? 'No name set' : name,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (profile.username.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                '@${profile.username}',
                style: const TextStyle(
                  color: _primaryGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              profile.email,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 10),
            Chip(
              label: Text(profile.isAdmin ? 'Administrator' : 'Student'),
              backgroundColor: _lightGreen,
              side: BorderSide.none,
            ),
          ],
        ),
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Account details',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            _DetailRow(
              icon: Icons.person_outline,
              label: 'Name',
              value: name.isEmpty ? 'No name set' : name,
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.alternate_email,
              label: 'Username',
              value: profile.username.isEmpty
                  ? 'Not set'
                  : '@${profile.username}',
              note: profile.username.isEmpty
                  ? 'Set one to log in with it instead of your email.'
                  : null,
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.lock_outline,
              label: 'Email address (cannot be changed)',
              value: profile.email,
              note: 'Your email address is your login identity.',
            ),
            const Divider(height: 24),
            _DetailRow(
              icon: Icons.event_outlined,
              label: 'Date joined',
              value: _formatJoinDate(profile.createdAt),
            ),
          ],
        ),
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
  });

  final IconData icon;
  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: _primaryGreen),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (note != null) ...[
                const SizedBox(height: 4),
                Text(
                  note!,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _lightGreen,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: _primaryGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: const TextStyle(fontSize: 13)),
          ),
        ],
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
    return Card(
      color: const Color(0xFFFDECEC),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Delete account',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.red.shade700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Deleting your account permanently removes your expenses, '
              'budgets, shopping list and notifications. This cannot be '
              'undone.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onDelete,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Delete my account'),
            ),
          ],
        ),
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
