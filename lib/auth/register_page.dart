import 'package:flutter/material.dart';

import '../services/profile_service.dart';
import '../utils/username.dart';
import 'auth_service.dart';

const Color _registerPrimaryGreen = Color(0xFF0F7A43);
const Color _registerBackgroundColor = Color(0xFFF7F9F7);

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _authService = AuthService();
  bool _isSubmitting = false;

  /// A username the server said is already taken, so the field can show the
  /// message under it until the student types something else.
  String? _takenUsername;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      await _authService.registerWithEmailAndPassword(
        email: _emailController.text,
        password: _passwordController.text,
        username: _usernameController.text,
      );

      if (mounted) Navigator.of(context).pop();
    } on UsernameTakenException {
      _takenUsername = normalizeUsername(_usernameController.text);
      _formKey.currentState?.validate();
    } catch (error) {
      _showError(_authService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _registerBackgroundColor,
      appBar: AppBar(backgroundColor: _registerBackgroundColor),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Create your account',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Choose a username, then add your email address and a '
                      'password to get started.',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _usernameController,
                      autofillHints: const [AutofillHints.newUsername],
                      autocorrect: false,
                      textCapitalization: TextCapitalization.none,
                      decoration: _registerInputDecoration(
                        label: 'Username',
                        icon: Icons.alternate_email,
                      ).copyWith(
                        helperText:
                            'Letters, numbers, dots and underscores. You can '
                            'log in with it.',
                        helperMaxLines: 2,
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
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: _registerInputDecoration(
                        label: 'Email address',
                        icon: Icons.email_outlined,
                      ),
                      validator: _registerValidateEmail,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: _registerInputDecoration(
                        label: 'Password',
                        icon: Icons.lock_outline,
                      ),
                      validator: (value) {
                        final String? passwordError =
                            _registerValidatePassword(value);
                        if (passwordError != null) return passwordError;
                        if ((value?.length ?? 0) < 6) {
                          return 'Password must contain at least 6 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: true,
                      decoration: _registerInputDecoration(
                        label: 'Confirm password',
                        icon: Icons.lock_outline,
                      ),
                      validator: (value) {
                        if (value != _passwordController.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                      onFieldSubmitted: (_) => _register(),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _register,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _registerPrimaryGreen,
                          foregroundColor: Colors.white,
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Create account'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _registerInputDecoration({
  required String label,
  required IconData icon,
}) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFCFD8CF)),
    ),
  );
}

String? _registerValidateEmail(String? value) {
  final String email = value?.trim() ?? '';
  if (email.isEmpty) {
    return 'Enter your email address.';
  }
  if (!email.contains('@')) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? _registerValidatePassword(String? value) {
  if ((value ?? '').isEmpty) {
    return 'Enter a password.';
  }
  return null;
}
