import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/username.dart';
import '../widgets/ui/ui.dart';
import 'auth_service.dart';
import 'auth_widgets.dart';

/// The three steps of a reset, shown on tall screens.
const List<String> _resetSteps = ['Account', 'Email link', 'New password'];

/// Seconds before another reset email can be requested.
const int kResendCooldownSeconds = 60;

/// Message shown on the "Check your email" step. The wording does not depend on
/// whether the email address or username has an account, so this screen cannot
/// be used to find out who is registered.
String resetSentMessage(String identifier) => looksLikeEmail(identifier)
    ? 'If an account exists for $identifier, we have sent a link to reset your '
          'password. Open the link in that email to choose a new password.'
    : 'If an account exists for the username ${normalizeUsername(identifier)}, '
          'we have sent a link to reset its password to the email address '
          'registered with it. Open the link in that email to choose a new '
          'password.';

/// Forgotten password, in two steps:
///
///  1. **Find your account**: the student enters their username or email
///     address.
///  2. **Check your email**: Firebase has sent a reset link; the student opens
///     it, chooses a new password and comes back to log in.
///
/// Firebase Authentication emails a reset *link*, not a code to type, so there
/// is no code-entry step.
///
/// [sendReset] and [errorMessageFor] exist so tests can run without Firebase;
/// the app uses [AuthService].
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({
    this.initialEmail = '',
    this.sendReset,
    this.errorMessageFor,
    this.cooldownSeconds = kResendCooldownSeconds,
    super.key,
  });

  /// Whatever the student already typed on the login page.
  final String initialEmail;

  /// Receives the username or email address exactly as typed.
  final Future<void> Function(String identifier)? sendReset;
  final String Function(Object error)? errorMessageFor;
  final int cooldownSeconds;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;

  bool _sending = false;
  bool _sent = false;
  String? _errorMessage;

  Timer? _timer;
  int _secondsLeft = 0;

  /// The username or address the link was requested for, as shown on step 2.
  String _sentTo = '';

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsLeft = widget.cooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _secondsLeft = _secondsLeft - 1);
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  /// Sends the link. Used by Continue and by "Get a new link".
  Future<void> _send({required String identifier}) async {
    setState(() {
      _sending = true;
      _errorMessage = null;
    });

    try {
      final sendReset =
          widget.sendReset ?? AuthService().sendPasswordResetEmail;
      await sendReset(identifier);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
        _sentTo = identifier;
      });
      _startCooldown();
    } catch (error) {
      if (!mounted) return;
      final describe = widget.errorMessageFor ?? AuthService().errorMessage;
      setState(() {
        _sending = false;
        _errorMessage = describe(error);
      });
    }
  }

  Future<void> _continue() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _send(identifier: _emailController.text.trim());
  }

  void _useAnotherEmail() {
    _timer?.cancel();
    setState(() {
      _sent = false;
      _secondsLeft = 0;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back on step 2 returns to step 1, as on the screens it is modelled on.
      canPop: !_sent,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _useAnotherEmail();
      },
      // The aurora stays still here: the widget tests for this page wait for
      // every animation to finish.
      child: AuthScaffold(
        animate: false,
        appBar: AuthAppBar(
          backEnabled: !_sending,
          onBack: () =>
              _sent ? _useAnotherEmail() : Navigator.of(context).pop(),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: _sent ? _buildSent() : _buildFind(),
        ),
      ),
    );
  }

  // ----------------------------------------------------- step 1: find account

  Widget _buildFind() {
    final compact = isCompactAuthLayout(context);

    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey('find'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact) ...[
            const Center(
              child: AuthOrbit(
                icon: Icons.key_rounded,
                chips: [
                  Icons.lock_rounded,
                  Icons.mail_rounded,
                  Icons.verified_user_rounded,
                ],
                size: 80,
                animate: false,
              ),
            ),
            const SizedBox(height: 20),
            const AuthSteps(labels: _resetSteps, current: 0),
            const SizedBox(height: 22),
          ],
          AuthHeading(
            overline: compact ? null : 'Reset password',
            title: 'Find your account',
            subtitle: 'Enter your username or email address.',
          ),
          SizedBox(height: compact ? 18 : 26),
          AuthCard(
            compact: compact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _emailController,
                  enabled: !_sending,
                  autofocus: _emailController.text.isEmpty,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.email],
                  onFieldSubmitted: (_) => _continue(),
                  decoration: authFieldDecoration(
                    label: 'Username or email address',
                    icon: Icons.person_outline_rounded,
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Please enter your username or email address';
                    }
                    return null;
                  },
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 14),
                  AuthNotice(message: _errorMessage!, isError: true),
                ],
                const SizedBox(height: 20),
                GradientButton(
                  label: 'Continue',
                  icon: Icons.arrow_forward_rounded,
                  busy: _sending,
                  onPressed: _continue,
                ),
                const SizedBox(height: 18),
                const InfoBanner(
                  leading: GoogleLogo(size: 18),
                  message:
                      'Signed up with Google and never set a password? There '
                      'is nothing to reset. Go back and choose Continue with '
                      'Google, then set a password under My Account.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------- step 2: check email

  Widget _buildSent() {
    final canResend = _secondsLeft <= 0 && !_sending;
    final compact = isCompactAuthLayout(context);

    return Column(
      key: const ValueKey('sent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact) ...[
          const Center(
            child: AuthOrbit(
              icon: Icons.mark_email_read_rounded,
              chips: [
                Icons.send_rounded,
                Icons.inbox_rounded,
                Icons.link_rounded,
              ],
              size: 80,
              animate: false,
            ),
          ),
          const SizedBox(height: 20),
          const AuthSteps(labels: _resetSteps, current: 1),
          const SizedBox(height: 22),
        ],
        AuthHeading(
          overline: compact ? null : 'Link sent',
          title: 'Check your email',
        ),
        SizedBox(height: compact ? 16 : 26),
        AuthCard(
          compact: compact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                resetSentMessage(_sentTo),
                style: TextStyle(
                  color: AppColors.inkSoft,
                  fontSize: 14.5,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: compact ? 10 : 16),
              if (compact)
                Text(
                  'It may take a few minutes to arrive. Check your spam '
                  'folder too.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                const InfoBanner(
                  icon: Icons.schedule_rounded,
                  message:
                      'It may take a few minutes to arrive. Check your spam '
                      'folder too.',
                ),
              SizedBox(height: compact ? 6 : 12),
              // A Wrap, so the line breaks instead of overflowing on a narrow
              // phone.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    "Didn't get it?  ",
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  GestureDetector(
                    onTap: canResend ? () => _send(identifier: _sentTo) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        canResend
                            ? 'Get a new link'
                            : 'Get a new link in ${_secondsLeft}s',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: canResend
                              ? AppColors.primaryDeep
                              : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 14),
                AuthNotice(message: _errorMessage!, isError: true),
              ],
              SizedBox(height: compact ? 12 : 18),
              GradientButton(
                label: 'Back to login',
                icon: Icons.login_rounded,
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _sending ? null : _useAnotherEmail,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: const Text('Use a different email'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
