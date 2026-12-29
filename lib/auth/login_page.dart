import 'package:flutter/material.dart';

import '../legal/terms_of_use.dart';
import '../widgets/ui/ui.dart';
import 'auth_service.dart';
import 'auth_widgets.dart';
import 'forgot_password_page.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  // Created on first use, so the page can be drawn without Firebase.
  late final _authService = AuthService();
  bool _isSubmitting = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInWithEmail() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      // The field takes a username or an email address.
      await _authService.signInWithIdentifier(
        identifier: _emailController.text,
        password: _passwordController.text,
      );
    } catch (error) {
      _showError(_authService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isSubmitting = true);

    try {
      final credential = await _authService.signInWithGoogle();
      if (credential == null) return;
    } catch (error) {
      _showError(_authService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Opens "Find your account", carrying over the email already typed here.
  void _openForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            ForgotPasswordPage(initialEmail: _emailController.text),
      ),
    );
  }

  void _openRegister() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (context) => const RegisterPage()));
  }

  void _showError(String message) {
    if (!mounted) return;
    showAppMessage(context, message, isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompactAuthLayout(context);

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            offset: const Offset(0, -16),
            child: Center(
              child: compact
                  ? const AuthBrandMark(size: 64)
                  : const AuthOrbit(size: 82),
            ),
          ),
          SizedBox(height: compact ? 22 : 24),
          const FadeSlideIn(
            delay: Duration(milliseconds: 90),
            child: AuthHeading(
              overline: 'Personal Shopping Tracker',
              title: 'Welcome back',
              subtitle: 'Sign in to manage your personal shopping expenses.',
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 16),
            const FadeSlideIn(
              delay: Duration(milliseconds: 140),
              child: AuthFeatureChips(),
            ),
          ],
          const SizedBox(height: 24),
          FadeSlideIn(
            delay: const Duration(milliseconds: 180),
            offset: const Offset(0, 36),
            child: AuthCard(
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                        decoration: authFieldDecoration(
                          label: 'Username or email address',
                          icon: Icons.person_outline_rounded,
                        ),
                        validator: _validateIdentifier,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        autofillHints: const [AutofillHints.password],
                        decoration: authFieldDecoration(
                          label: 'Password',
                          icon: Icons.lock_outline_rounded,
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: _validatePassword,
                        onFieldSubmitted: (_) => _signInWithEmail(),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _isSubmitting ? null : _openForgotPassword,
                          child: const Text('Forgotten password?'),
                        ),
                      ),
                      const SizedBox(height: 4),
                      GradientButton(
                        label: 'Log in',
                        icon: Icons.login_rounded,
                        busy: _isSubmitting,
                        onPressed: _isSubmitting ? null : _signInWithEmail,
                      ),
                      const SizedBox(height: 20),
                      const AuthDivider('or continue with'),
                      const SizedBox(height: 18),
                      OutlinedButton(
                        onPressed: _isSubmitting ? null : _signInWithGoogle,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          foregroundColor: AppColors.ink,
                          side: BorderSide(color: AppColors.border, width: 1.4),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GoogleLogo(size: 20),
                            SizedBox(width: 12),
                            Text('Continue with Google'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          FadeSlideIn(
            delay: const Duration(milliseconds: 280),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'New here?',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextButton(
                  onPressed: _isSubmitting ? null : _openRegister,
                  style: TextButton.styleFrom(foregroundColor: AppColors.spark),
                  child: const Text('Create an account'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const FadeSlideIn(
            delay: Duration(milliseconds: 310),
            child: TermsNotice(),
          ),
          const SizedBox(height: 14),
          const FadeSlideIn(
            delay: Duration(milliseconds: 340),
            child: AuthFooter(),
          ),
        ],
      ),
    );
  }
}

String? _validateIdentifier(String? value) {
  if ((value ?? '').trim().isEmpty) {
    return 'Please enter your username or email address';
  }
  return null;
}

String? _validatePassword(String? value) {
  if (value == null || value.isEmpty) return 'Please enter your password';
  return null;
}
