import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/ui/ui.dart';
import 'auth_service.dart';
import 'auth_widgets.dart';

/// Seconds before the verification email can be sent again.
const int kVerifyResendCooldownSeconds = 60;

/// How often the page quietly checks whether the link has been opened.
const Duration kVerifyPollInterval = Duration(seconds: 3);

const String kStillNotVerifiedMessage =
    'Your email address is not verified yet. Open the link in the email we '
    'sent, then try again.';

/// Shown to a new account until its owner opens the link in the verification
/// email.
///
/// This stops an address that does not exist, or is mistyped, from becoming a
/// working account: the link can only be opened by whoever can read that inbox.
/// The page checks by itself every few seconds, so it moves on as soon as the
/// link has been opened, even on another device.
///
/// The callbacks exist so tests run without Firebase; the app uses
/// [AuthService].
class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({
    required this.email,
    required this.onVerified,
    this.forAdmin = false,
    this.sendEmail,
    this.checkVerified,
    this.cancelSignUp,
    this.signOut,
    this.cooldownSeconds = kVerifyResendCooldownSeconds,
    this.pollInterval = kVerifyPollInterval,
    super.key,
  });

  final String email;

  /// An administrator account cannot register itself again.
  final bool forAdmin;

  /// Called once, when the address turns out to be verified.
  final VoidCallback onVerified;

  final Future<void> Function()? sendEmail;
  final Future<bool> Function()? checkVerified;
  final Future<void> Function()? cancelSignUp;
  final Future<void> Function()? signOut;
  final int cooldownSeconds;
  final Duration pollInterval;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  AuthService? _auth;
  AuthService get _service => _auth ??= AuthService();

  Timer? _countdown;
  Timer? _poll;
  int _secondsLeft = 0;
  bool _busy = false;
  bool _done = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    // The email was sent when the account was created.
    _startCountdown();
    _poll = Timer.periodic(widget.pollInterval, (_) => _check(quiet: true));
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _countdown?.cancel();
    setState(() => _secondsLeft = widget.cooldownSeconds);
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _secondsLeft = _secondsLeft - 1);
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  void _say(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  /// [quiet] checks (the automatic ones) stay silent unless they succeed.
  Future<void> _check({bool quiet = false}) async {
    if (_done || (_busy && quiet)) return;
    if (!quiet) setState(() => _busy = true);
    try {
      final verified =
          await (widget.checkVerified ?? _service.refreshEmailVerified)();
      if (!mounted || _done) return;
      if (verified) {
        _done = true;
        _poll?.cancel();
        widget.onVerified();
      } else if (!quiet) {
        _say(kStillNotVerifiedMessage, error: true);
      }
    } catch (_) {
      if (!quiet) _say('Connection error. Please try again.', error: true);
    } finally {
      if (mounted && !quiet) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await (widget.sendEmail ?? _service.sendVerificationEmail)();
      _say('We sent the email again to ${widget.email}.');
      _startCountdown();
    } catch (_) {
      _say(
        'Could not send the email. Please wait a moment and try again.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startOver() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        icon: Icons.alternate_email_rounded,
        colors: AppColors.amber,
        title: 'Wrong email address?',
        message: widget.forAdmin
            ? 'This removes the admin account for ${widget.email}, including '
                  'its username. Another admin can then create it again with '
                  'the right address.'
            : 'This removes the sign-up for ${widget.email}, including the '
                  'username you chose, so you can register again with the '
                  'right address.',
        confirmLabel: 'Remove sign-up',
        onConfirm: () => Navigator.pop(dialogContext, true),
        cancelLabel: 'Keep it',
        onCancel: () => Navigator.pop(dialogContext, false),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      // Signing the account out of existence returns the app to the login page.
      await (widget.cancelSignUp ?? _service.cancelUnverifiedSignUp)();
    } catch (_) {
      _say(
        'Could not remove the sign-up. Please try again, or sign out.',
        error: true,
      );
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    try {
      await (widget.signOut ?? _service.signOut)();
    } catch (_) {
      _say('Could not sign out. Please try again.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canResend = _secondsLeft <= 0 && !_busy;
    final compact = isCompactAuthLayout(context);

    // The aurora stays still here: the widget tests for this page wait for
    // every animation to finish.
    return AuthScaffold(
      animate: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact) ...[
            const Center(
              child: AuthOrbit(
                icon: Icons.mark_email_unread_rounded,
                chips: [
                  Icons.send_rounded,
                  Icons.touch_app_rounded,
                  Icons.verified_rounded,
                ],
                size: 80,
                // The widget tests for this page wait for every animation.
                animate: false,
              ),
            ),
            const SizedBox(height: 20),
            const AuthSteps(labels: ['Sign up', 'Verify', 'Start'], current: 1),
            const SizedBox(height: 22),
          ],
          AuthHeading(
            overline: compact ? null : 'One last step',
            title: 'Verify your email',
            subtitle:
                'We sent a link to ${widget.email}. Open it to confirm '
                'this address, then come back here.',
          ),
          SizedBox(height: compact ? 18 : 26),
          AuthCard(
            compact: compact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GradientIconTile(
                      icon: Icons.autorenew_rounded,
                      colors: AppColors.cyanPair,
                      size: 38,
                      glow: false,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'This page continues by itself once the link is '
                        'opened. Check your spam folder if it does not '
                        'arrive.',
                        style: TextStyle(
                          color: AppColors.inkSoft,
                          fontSize: 13.5,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_message != null) ...[
                  const SizedBox(height: 16),
                  AuthNotice(message: _message!, isError: _messageIsError),
                ],
                const SizedBox(height: 20),
                GradientButton(
                  label: "I've verified my email",
                  icon: Icons.verified_rounded,
                  busy: _busy,
                  onPressed: () => _check(),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: canResend ? _resend : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: Icon(
                    canResend ? Icons.send_rounded : Icons.timer_outlined,
                    size: 19,
                  ),
                  label: Text(
                    canResend
                        ? 'Send the email again'
                        : 'Send again in ${_secondsLeft}s',
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _busy ? null : _startOver,
                  child: const Text('Wrong email address? Start again'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              onPressed: _busy ? null : _signOut,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white.withValues(alpha: 0.85),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Sign out'),
            ),
          ),
        ],
      ),
    );
  }
}
