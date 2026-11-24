import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/username.dart';
import 'auth_service.dart';

const Color _primaryGreen = Color(0xFF547A65);
const Color _lightGreen = Color(0xFFE2EEE5);
const Color _backgroundColor = Color(0xFFF7F8F5);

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
      final sendReset = widget.sendReset ?? AuthService().sendPasswordResetEmail;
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
      child: Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _backgroundColor,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: _sending
                ? null
                : () => _sent ? _useAnotherEmail() : Navigator.of(context).pop(),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _sent ? _buildSent() : _buildFind(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------- step 1: find account

  Widget _buildFind() {
    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey('find'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Find your account',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Enter your username or email address.',
            style: TextStyle(color: Colors.grey, fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _emailController,
            enabled: !_sending,
            autofocus: _emailController.text.isEmpty,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _continue(),
            decoration: InputDecoration(
              labelText: 'Username or email address',
              prefixIcon: const Icon(Icons.person_outline),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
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
            _ErrorBox(_errorMessage!),
          ],
          const SizedBox(height: 20),
          _PrimaryButton(
            label: 'Continue',
            busy: _sending,
            onPressed: _sending ? null : _continue,
          ),
          const SizedBox(height: 16),
          const Text(
            'Signed up with Google and never set a password? There is nothing '
            'to reset. Go back and choose Continue with Google, then set a '
            'password under My Account.',
            style: TextStyle(color: Colors.grey, fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------- step 2: check email

  Widget _buildSent() {
    final canResend = _secondsLeft <= 0 && !_sending;

    return Column(
      key: const ValueKey('sent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Check your email',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          resetSentMessage(_sentTo),
          style: const TextStyle(color: Colors.grey, fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _lightGreen,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: _primaryGreen, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'It may take a few minutes to arrive. Check your spam '
                  'folder too.',
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // A Wrap, so the line breaks instead of overflowing on a narrow phone.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text("Didn't get it?  "),
            GestureDetector(
              onTap: canResend ? () => _send(identifier: _sentTo) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  canResend
                      ? 'Get a new link'
                      : 'Get a new link in ${_secondsLeft}s',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: canResend ? _primaryGreen : Colors.grey,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 14),
          _ErrorBox(_errorMessage!),
        ],
        const SizedBox(height: 24),
        _PrimaryButton(
          label: 'Back to login',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: _sending ? null : _useAnotherEmail,
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Use a different email'),
          ),
        ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _primaryGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: busy
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Text(label),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red.shade200),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: Colors.red.shade700)),
          ),
        ],
      ),
    );
  }
}
