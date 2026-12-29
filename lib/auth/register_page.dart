import 'package:flutter/material.dart';

import '../legal/terms_of_use.dart';
import '../services/admin_account_service.dart';
import '../services/profile_service.dart';
import '../utils/username.dart';
import '../widgets/password_strength.dart';
import '../widgets/ui/ui.dart';
import 'auth_service.dart';
import 'auth_widgets.dart';

/// The Create account screen.
///
/// A student signs up with it. An administrator opens the same form with
/// [createAdmin] to make the account of another administrator; the page then
/// closes with the new email address.
class RegisterPage extends StatefulWidget {
  const RegisterPage({this.createAdmin, super.key});

  final CreateAdmin? createAdmin;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Created on first use, so the page can be drawn without Firebase.
  late final _authService = AuthService();
  bool _isSubmitting = false;
  bool _obscurePasswords = true;

  /// The student must agree to the Terms of Use to create an account. An
  /// administrator creating another admin is not asked.
  bool _agreedToTerms = false;
  bool _termsMissing = false;

  /// A username the server said is already taken, so the field can show the
  /// message under it until the student types something else.
  String? _takenUsername;

  bool get _forAdmin => widget.createAdmin != null;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final formValid = _formKey.currentState!.validate();
    final termsOk = _forAdmin || _agreedToTerms;
    if (!termsOk) setState(() => _termsMissing = true);
    if (!formValid || !termsOk) return;

    setState(() => _isSubmitting = true);

    try {
      final createAdmin = widget.createAdmin;
      final email = _emailController.text.trim();
      if (createAdmin != null) {
        await createAdmin(
          username: _usernameController.text,
          email: email,
          password: _passwordController.text,
        );
      } else {
        await _authService.registerWithEmailAndPassword(
          email: email,
          password: _passwordController.text,
          username: _usernameController.text,
        );
      }

      if (mounted) Navigator.of(context).pop(_forAdmin ? email : null);
    } on UsernameTakenException {
      _takenUsername = normalizeUsername(_usernameController.text);
      _formKey.currentState?.validate();
    } catch (error) {
      _showError(authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    showAppMessage(context, message, isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final toggle = IconButton(
      tooltip: _obscurePasswords ? 'Show passwords' : 'Hide passwords',
      onPressed: () => setState(() => _obscurePasswords = !_obscurePasswords),
      icon: Icon(
        _obscurePasswords
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined,
      ),
    );

    return AuthScaffold(
      appBar: AuthAppBar(backEnabled: !_isSubmitting),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: AuthHeading(
              overline: _forAdmin ? 'Admin console' : 'Join in a minute',
              title: _forAdmin ? 'Create admin account' : 'Create your account',
              subtitle: _forAdmin
                  ? 'Choose a username, then add the email address and a '
                        'password for the new admin.'
                  : 'Choose a username, then add your email address and a '
                        'password to get started.',
            ),
          ),
          const SizedBox(height: 22),
          FadeSlideIn(
            delay: const Duration(milliseconds: 80),
            child: AuthSteps(
              labels: [
                'Your details',
                'Verify email',
                _forAdmin ? 'Start managing' : 'Start tracking',
              ],
              current: 0,
            ),
          ),
          const SizedBox(height: 22),
          FadeSlideIn(
            delay: const Duration(milliseconds: 120),
            offset: const Offset(0, 36),
            child: AuthCard(
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _usernameController,
                        autofillHints: const [AutofillHints.newUsername],
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.none,
                        decoration: authFieldDecoration(
                          label: 'Username',
                          icon: Icons.alternate_email_rounded,
                          helperText:
                              'Letters, numbers, dots and underscores. You '
                              'can log in with it.',
                        ),
                        validator: (value) {
                          final error = validateUsername(value);
                          if (error != null) return error;
                          if (normalizeUsername(value ?? '') ==
                              _takenUsername) {
                            return kUsernameTakenMessage;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: authFieldDecoration(
                          label: 'Email address',
                          icon: Icons.mail_outline_rounded,
                        ),
                        validator: _registerValidateEmail,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePasswords,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: authFieldDecoration(
                          label: 'Password',
                          icon: Icons.lock_outline_rounded,
                          suffixIcon: toggle,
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
                      PasswordStrengthMeter(controller: _passwordController),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscurePasswords,
                        decoration: authFieldDecoration(
                          label: 'Confirm password',
                          icon: Icons.verified_user_outlined,
                          // A tick as soon as the two passwords agree.
                          suffixIcon: _MatchTick(
                            password: _passwordController,
                            confirm: _confirmPasswordController,
                          ),
                        ),
                        validator: (value) {
                          if (value != _passwordController.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                        onFieldSubmitted: (_) => _register(),
                      ),
                      if (!_forAdmin) ...[
                        const SizedBox(height: 10),
                        TermsCheckbox(
                          value: _agreedToTerms,
                          showError: _termsMissing,
                          onChanged: (agreed) =>
                              setState(() => _agreedToTerms = agreed),
                        ),
                      ],
                      const SizedBox(height: 18),
                      GradientButton(
                        label: 'Create account',
                        icon: Icons.rocket_launch_rounded,
                        busy: _isSubmitting,
                        onPressed: _isSubmitting ? null : _register,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.mark_email_unread_outlined,
                            size: 16,
                            color: AppColors.muted,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _forAdmin
                                  ? 'We will email the new admin a link to '
                                        'confirm the address before they start.'
                                  : 'We will email you a link to confirm the '
                                        'address before you start.',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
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
          if (!_forAdmin) ...[
            const SizedBox(height: 20),
            FadeSlideIn(
              delay: const Duration(milliseconds: 220),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Already have an account?',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.spark,
                    ),
                    child: const Text('Log in'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows a tick when the confirmation matches the password.
class _MatchTick extends StatelessWidget {
  const _MatchTick({required this.password, required this.confirm});

  final TextEditingController password;
  final TextEditingController confirm;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([password, confirm]),
      builder: (context, _) {
        final matches =
            confirm.text.isNotEmpty && confirm.text == password.text;
        return AnimatedScale(
          scale: matches ? 1 : 0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          child: Icon(Icons.check_circle_rounded, color: AppColors.primaryDeep),
        );
      },
    );
  }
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
