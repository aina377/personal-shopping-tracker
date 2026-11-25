import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../widgets/ui/ui.dart';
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
    builder: (dialogContext) => AppDialog(
      icon: Icons.warning_amber_rounded,
      danger: true,
      title: 'Delete account?',
      message:
          'This permanently deletes your account and all of your data: your '
          'expenses, budgets, shopping list and notifications. This cannot be '
          'undone.',
      confirmLabel: 'Continue',
      onConfirm: () => Navigator.pop(dialogContext, true),
      onCancel: () => Navigator.pop(dialogContext, false),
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
    return AppDialog(
      icon: Icons.verified_user_rounded,
      danger: true,
      title: 'Confirm it is you',
      message: widget.usesPassword
          ? 'Enter your password to delete your account permanently.'
          : 'You signed in with Google, so there is no password to confirm. '
                'Sign in with Google once more to delete your account '
                'permanently.',
      content: !widget.usesPassword && _errorMessage == null && !_deleting
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.usesPassword)
                  TextField(
                    controller: _passwordController,
                    enabled: !_deleting,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      fillColor: AppColors.surfaceAlt,
                    ),
                  ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.dangerText,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (_deleting) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                    'Deleting your data...',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ],
            ),
      confirmLabel: widget.usesPassword
          ? 'Delete account'
          : 'Continue with Google',
      confirmIcon: widget.usesPassword
          ? Icons.delete_forever_rounded
          : Icons.login_rounded,
      onConfirm: _deleting ? null : _delete,
      // Cancel deletes nothing (UCD005 alternative course).
      onCancel: () {
        if (!_deleting) Navigator.pop(context, false);
      },
    );
  }
}
