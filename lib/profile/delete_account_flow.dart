import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'account_deletion_service.dart';

/// UCD005 user interface flow: warn, re-authenticate, then delete.
///
/// Returns true when the account was deleted. Any cancellation returns false
/// and nothing is deleted.
Future<bool> runDeleteAccountFlow(BuildContext context) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return false;

  final confirmed = await _confirmDeletion(context);
  if (confirmed != true || !context.mounted) return false;

  final hasPassword = AccountDeletionService.hasPasswordProvider(user);
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) =>
        _ReauthenticationDialog(usesPassword: hasPassword),
  );

  return deleted ?? false;
}

/// Warns that every piece of the student's data is removed for good.
Future<bool?> _confirmDeletion(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete account?'),
      content: const Text(
        'This permanently deletes your account and all of your data: your '
        'expenses, budgets, shopping list and notifications. This cannot be '
        'undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
            minimumSize: const Size(96, 46),
          ),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}

/// Second step of UCD005: the student proves the account is theirs.
///
/// A password account types its password; a Google-only account has no
/// password, so it re-authenticates through Google instead (deviation
/// approved by the project owner).
class _ReauthenticationDialog extends StatefulWidget {
  const _ReauthenticationDialog({required this.usesPassword});

  final bool usesPassword;

  @override
  State<_ReauthenticationDialog> createState() =>
      _ReauthenticationDialogState();
}

class _ReauthenticationDialogState extends State<_ReauthenticationDialog> {
  final AccountDeletionService _deletionService = AccountDeletionService();
  final TextEditingController _passwordController = TextEditingController();
  bool _deleting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (widget.usesPassword && _passwordController.text.isEmpty) {
      setState(() => _errorMessage = 'Enter your password to continue.');
      return;
    }

    setState(() {
      _deleting = true;
      _errorMessage = null;
    });

    try {
      if (widget.usesPassword) {
        await _deletionService.deleteAccountWithPassword(
          _passwordController.text,
        );
      } else {
        final deleted = await _deletionService.deleteAccountWithGoogle();
        if (!mounted) return;
        if (!deleted) {
          // The Google account chooser was dismissed: nothing was deleted.
          Navigator.pop(context, false);
          return;
        }
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on AccountDeletionException catch (error) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _errorMessage = kDeletionConnectionErrorMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirm it is you'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.usesPassword
                ? 'Enter your password to delete your account permanently.'
                : 'You signed in with Google, so there is no password to '
                      'confirm. Sign in with Google once more to delete your '
                      'account permanently.',
            style: const TextStyle(fontSize: 14),
          ),
          if (widget.usesPassword) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _passwordController,
              enabled: !_deleting,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: Icon(Icons.lock_outline),
                fillColor: AppColors.surfaceAlt,
              ),
            ),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: TextStyle(color: Colors.red.shade700, fontSize: 13),
            ),
          ],
          if (_deleting) ...[
            const SizedBox(height: 20),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text(
              'Deleting your data...',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        // Cancel deletes nothing (UCD005 alternative course).
        TextButton(
          onPressed: _deleting ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _deleting ? null : _delete,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
            minimumSize: const Size(96, 46),
          ),
          icon: Icon(
            widget.usesPassword ? Icons.delete_forever : Icons.login,
            size: 18,
          ),
          label: Text(
            widget.usesPassword ? 'Delete account' : 'Continue with Google',
          ),
        ),
      ],
    );
  }
}
