import 'dart:async';

import 'package:flutter/material.dart';

import 'auth_service.dart';

const Color _primaryGreen = Color(0xFF547A65);
const Color _lightGreen = Color(0xFFE2EEE5);
const Color _backgroundColor = Color(0xFFF7F8F5);

/// Seconds before the verification email can be sent again.
const int kVerifyResendCooldownSeconds = 60;

/// How often the page quietly checks whether the link has been opened.
const Duration kVerifyPollInterval = Duration(seconds: 3);

const String kStillNotVerifiedMessage =
    'Your email address is not verified yet. Open the link in the email we '
    'sent, then try again.';

/// Shown to a new student until they open the link in the verification email.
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
    this.sendEmail,
    this.checkVerified,
    this.cancelSignUp,
    this.signOut,
    this.cooldownSeconds = kVerifyResendCooldownSeconds,
    this.pollInterval = kVerifyPollInterval,
    super.key,
  });

  final String email;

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
      final verified = await (widget.checkVerified ?? _service.refreshEmailVerified)();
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
      builder: (dialogContext) => AlertDialog(
        title: const Text('Wrong email address?'),
        content: Text(
          'This removes the sign-up for ${widget.email}, including the '
          'username you chose, so you can register again with the right '
          'address.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove sign-up'),
          ),
        ],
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

    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        color: _lightGreen,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.mark_email_unread_outlined,
                        size: 40,
                        color: _primaryGreen,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Verify your email',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'We sent a link to ${widget.email}. Open it to confirm '
                    'this address, then come back here.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'This page continues by itself once the link is opened. '
                    'Check your spam folder if it does not arrive.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, fontSize: 13, height: 1.4),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _messageIsError
                            ? Colors.red.shade50
                            : _lightGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _message!,
                        style: TextStyle(
                          color: _messageIsError
                              ? Colors.red.shade700
                              : const Color(0xFF2F4F3E),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _busy ? null : () => _check(),
                      style: FilledButton.styleFrom(
                        backgroundColor: _primaryGreen,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _busy
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text("I've verified my email"),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: canResend ? _resend : null,
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        canResend
                            ? 'Send the email again'
                            : 'Send again in ${_secondsLeft}s',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _busy ? null : _startOver,
                    child: const Text('Wrong email address? Start again'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
