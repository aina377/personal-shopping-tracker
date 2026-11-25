import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../auth/auth_service.dart';
import '../services/profile_service.dart';
import '../utils/username.dart';
import '../widgets/ui/ui.dart';

/// UCD004 messages taken from the SRS.
const String kNameEmptyMessage = 'Name cannot be empty.';
const String kPasswordTooShortMessage =
    'Password must be at least 6 characters.';
const String kProfileUpdatedMessage = 'Profile updated successfully!';
const String kUpdateConnectionErrorMessage =
    'Connection error. Please try again.';

/// Shortest password Firebase Authentication accepts.
const int kMinimumPasswordLength = 6;

/// UCD004. Lets the student change the display name.
///
/// Returns true when the name was saved, so the caller can show the success
/// message. Cancelling returns false and nothing is written.
Future<bool> showEditNameSheet(
  BuildContext context, {
  required UserProfile profile,
}) async {
  final controller = TextEditingController(text: profile.displayName);
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _EditNameSheet(profile: profile, controller: controller);
    },
  );
  controller.dispose();
  return result ?? false;
}

/// UCD004. Sets or changes the username used to log in.
///
/// Returns true when it was saved. Accounts made before usernames existed, and
/// Google accounts, have none until they set one here.
Future<bool> showEditUsernameSheet(
  BuildContext context, {
  required UserProfile profile,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _EditUsernameSheet(profile: profile),
  );
  return result ?? false;
}

/// Lets a Google account choose a password, so it can also log in with its
/// username or email and that password.
///
/// Returns true when the password was set. Cancelling returns false.
Future<bool> showSetPasswordSheet(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => const _SetPasswordSheet(),
  );
  return result ?? false;
}

/// UCD004. Changes the password after re-authenticating with the current one.
///
/// Returns true when the password was changed. Cancelling returns false and
/// the stored password is untouched.
Future<bool> showChangePasswordSheet(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => const _ChangePasswordSheet(),
  );
  return result ?? false;
}

/// Maps a failure to the wording used by the rest of the application.
String updateErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-email':
      case 'user-mismatch':
        return 'Current password is incorrect.';
      case 'weak-password':
        return kPasswordTooShortMessage;
      case 'requires-recent-login':
        return 'Please sign in again before changing your password.';
      case 'provider-already-linked':
        return 'This account already has a password.';
      case 'credential-already-in-use':
      case 'email-already-in-use':
        return 'A password login for this email address already exists on '
            'another account.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
    }
  }

  // Everything else (including `network-request-failed` and any Firestore
  // failure) is reported with the SRS network failure message.
  return kUpdateConnectionErrorMessage;
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.profile, required this.controller});

  final UserProfile profile;
  final TextEditingController controller;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ProfileService _profileService = ProfileService();
  bool _saving = false;
  String? _errorMessage;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await _profileService.updateDisplayName(
        uid: widget.profile.uid,
        displayName: widget.controller.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = updateErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetLayout(
      title: 'Edit name',
      subtitle: 'Your name is shown on your dashboard and your account page.',
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: widget.controller,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name',
              prefixIcon: Icon(Icons.person_outline),
              fillColor: AppColors.surfaceAlt,
            ),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) return kNameEmptyMessage;
              return null;
            },
          ),
        ),
        const SizedBox(height: 16),
        _ReadOnlyEmailNotice(email: widget.profile.email),
        if (_errorMessage != null) _SheetError(message: _errorMessage!),
        const SizedBox(height: 24),
        _SheetActions(
          saving: _saving,
          saveLabel: 'Save changes',
          savingLabel: 'Saving...',
          onSave: _save,
        ),
      ],
    );
  }
}

class _EditUsernameSheet extends StatefulWidget {
  const _EditUsernameSheet({required this.profile});

  final UserProfile profile;

  @override
  State<_EditUsernameSheet> createState() => _EditUsernameSheetState();
}

class _EditUsernameSheetState extends State<_EditUsernameSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ProfileService _profileService = ProfileService();
  late final TextEditingController _controller = TextEditingController(
    text: widget.profile.username,
  );
  bool _saving = false;
  String? _errorMessage;

  /// A name the server said is taken, shown under the field.
  String? _takenUsername;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      await _profileService.setUsername(
        uid: widget.profile.uid,
        email: widget.profile.email,
        username: _controller.text,
        previousUsername: widget.profile.username,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on UsernameTakenException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _takenUsername = normalizeUsername(_controller.text);
      });
      _formKey.currentState?.validate();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = updateErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUsername = widget.profile.username.isNotEmpty;

    return _SheetLayout(
      title: hasUsername ? 'Change username' : 'Set a username',
      subtitle:
          'You can log in with your username or your email address. Letters, '
          'numbers, dots and underscores, 3 to 20 characters.',
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _controller,
            enabled: !_saving,
            autocorrect: false,
            textCapitalization: TextCapitalization.none,
            decoration: InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.alternate_email),
              fillColor: AppColors.surfaceAlt,
            ),
            validator: (value) {
              final error = validateUsername(value);
              if (error != null) return error;
              if (normalizeUsername(value ?? '') == _takenUsername) {
                return kUsernameTakenMessage;
              }
              return null;
            },
          ),
        ),
        if (_errorMessage != null) _SheetError(message: _errorMessage!),
        const SizedBox(height: 24),
        _SheetActions(
          saving: _saving,
          saveLabel: 'Save username',
          savingLabel: 'Saving...',
          onSave: _save,
        ),
      ],
    );
  }
}

class _SetPasswordSheet extends StatefulWidget {
  const _SetPasswordSheet();

  @override
  State<_SetPasswordSheet> createState() => _SetPasswordSheetState();
}

class _SetPasswordSheetState extends State<_SetPasswordSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _saving = false;
  bool _obscure = true;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final done = await AuthService().setPasswordForGoogleAccount(
        _passwordController.text,
      );
      if (!mounted) return;
      if (!done) {
        // The Google confirmation was dismissed: nothing was changed.
        setState(() => _saving = false);
        return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = updateErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetLayout(
      title: 'Set a password',
      subtitle:
          'You signed in with Google. Choose a password to also log in with '
          'your username or email address. Continue with Google keeps '
          'working.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _passwordController,
                enabled: !_saving,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'New password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  fillColor: AppColors.surfaceAlt,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    tooltip: _obscure ? 'Show passwords' : 'Hide passwords',
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').length < kMinimumPasswordLength) {
                    return kPasswordTooShortMessage;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmController,
                enabled: !_saving,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Confirm password',
                  prefixIcon: Icon(Icons.lock_reset_outlined),
                  fillColor: AppColors.surfaceAlt,
                ),
                validator: (value) {
                  if (value != _passwordController.text) {
                    return 'The passwords do not match.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        if (_errorMessage != null) _SheetError(message: _errorMessage!),
        const SizedBox(height: 24),
        _SheetActions(
          saving: _saving,
          saveLabel: 'Set password',
          savingLabel: 'Saving...',
          onSave: _save,
        ),
      ],
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _currentPasswordController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  bool _saving = false;
  bool _obscure = true;
  String? _errorMessage;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email;

    if (user == null || email == null || email.isEmpty) {
      setState(() => _errorMessage = kUpdateConnectionErrorMessage);
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      // Changing a password always requires a fresh credential first.
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: email,
          password: _currentPasswordController.text,
        ),
      );
      await user.updatePassword(_newPasswordController.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = updateErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetLayout(
      title: 'Change password',
      subtitle:
          'Confirm your current password first, then choose a new one of at '
          'least $kMinimumPasswordLength characters.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _currentPasswordController,
                enabled: !_saving,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Current password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  fillColor: AppColors.surfaceAlt,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    tooltip: _obscure ? 'Show passwords' : 'Hide passwords',
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').isEmpty) {
                    return 'Enter your current password.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _newPasswordController,
                enabled: !_saving,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'New password',
                  prefixIcon: Icon(Icons.lock_reset_outlined),
                  fillColor: AppColors.surfaceAlt,
                ),
                validator: (value) {
                  if ((value ?? '').length < kMinimumPasswordLength) {
                    return kPasswordTooShortMessage;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmPasswordController,
                enabled: !_saving,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Confirm new password',
                  prefixIcon: Icon(Icons.lock_reset_outlined),
                  fillColor: AppColors.surfaceAlt,
                ),
                validator: (value) {
                  if ((value ?? '').length < kMinimumPasswordLength) {
                    return kPasswordTooShortMessage;
                  }
                  if (value != _newPasswordController.text) {
                    return 'The new passwords do not match.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        if (_errorMessage != null) _SheetError(message: _errorMessage!),
        const SizedBox(height: 24),
        _SheetActions(
          saving: _saving,
          saveLabel: 'Update password',
          savingLabel: 'Updating...',
          onSave: _save,
        ),
      ],
    );
  }
}

class _SheetLayout extends StatelessWidget {
  const _SheetLayout({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }
}

/// UCD004: the email address is the login identity and stays read-only.
class _ReadOnlyEmailNotice extends StatelessWidget {
  const _ReadOnlyEmailNotice({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_rounded,
            size: 20,
            color: AppColors.primaryDeep,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$email cannot be changed because it is your login identity.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetError extends StatelessWidget {
  const _SheetError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: AppColors.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: AppColors.dangerText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetActions extends StatelessWidget {
  const _SheetActions({
    required this.saving,
    required this.saveLabel,
    required this.savingLabel,
    required this.onSave,
  });

  final bool saving;
  final String saveLabel;
  final String savingLabel;
  final Future<void> Function() onSave;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: saving ? null : onSave,
          icon: saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(saving ? savingLabel : saveLabel),
        ),
        const SizedBox(height: 8),
        // Cancel leaves everything unchanged (UCD004 alternative course).
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
