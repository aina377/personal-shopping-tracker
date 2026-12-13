import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../widgets/ui/ui.dart';
import 'auth_service.dart';

const String kAccountRemovedMessage =
    'This account no longer exists. You have been signed out.';

/// The wait before checking an account whose profile has just disappeared, so
/// that deleting an account inside the app can finish by itself.
const Duration kAccountFirstCheckDelay = Duration(seconds: 1);

/// How often the account is checked again while its profile is missing.
const Duration kAccountCheckInterval = Duration(seconds: 5);

/// Signs the phone out when its account has been deleted or disabled elsewhere,
/// for example in the Firebase Console. Without this the phone stays signed in
/// until Firebase renews the session, and shows a student screen with no
/// profile.
///
/// The account is checked when the screen opens, when the app comes back to the
/// front and while the profile document is missing. Until a missing profile has
/// been checked, [placeholder] is shown instead of [child]. A missing profile alone
/// never signs anyone out: a sign-up has none for a moment, and account
/// deletion removes it before the account itself.
class AccountGuard extends StatefulWidget {
  const AccountGuard({
    required this.profileMissing,
    required this.child,
    this.placeholder = const SizedBox.shrink(),
    this.isAccountRemoved,
    this.signOut,
    super.key,
  });

  final bool profileMissing;
  final Widget child;
  final Widget placeholder;

  /// Injected only by tests; the app asks Firebase Authentication.
  final Future<bool> Function()? isAccountRemoved;
  final Future<void> Function()? signOut;

  @override
  State<AccountGuard> createState() => _AccountGuardState();
}

class _AccountGuardState extends State<AccountGuard>
    with WidgetsBindingObserver {
  Timer? _firstCheck;
  Timer? _timer;

  /// The profile is missing but Firebase says the account is still there.
  bool _stillExists = false;
  bool _checking = false;
  bool _removed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _followProfile();
    _check();
  }

  @override
  void didUpdateWidget(AccountGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileMissing != widget.profileMissing) {
      _stillExists = false;
      _followProfile();
      if (widget.profileMissing) {
        _firstCheck = Timer(kAccountFirstCheckDelay, _check);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _firstCheck?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _followProfile() {
    _firstCheck?.cancel();
    _timer?.cancel();
    _timer = widget.profileMissing
        ? Timer.periodic(kAccountCheckInterval, (_) => _check())
        : null;
  }

  Future<void> _check() async {
    if (_checking || _removed) return;
    _checking = true;
    final missing = widget.profileMissing;
    try {
      final removed = await (widget.isAccountRemoved ?? _askFirebase)();
      if (!mounted) return;
      if (!removed) {
        if (missing && widget.profileMissing && !_stillExists) {
          setState(() => _stillExists = true);
        }
        return;
      }
      _removed = true;
      _timer?.cancel();

      // Held before signing out, which replaces this widget.
      final navigator = Navigator.of(context);
      await (widget.signOut ?? AuthService().signOut)();
      if (!navigator.mounted) return;
      // Screens opened on top would otherwise hide the login page.
      navigator.popUntil((route) => route.isFirst);
      showAppMessage(navigator.context, kAccountRemovedMessage, isError: true);
    } finally {
      _checking = false;
    }
  }

  Future<bool> _askFirebase() async {
    try {
      await FirebaseAuth.instance.currentUser?.reload();
      return false;
    } on FirebaseAuthException catch (error) {
      // Anything else, such as being offline, keeps the user signed in.
      return const {
        'user-not-found',
        'user-disabled',
        'user-token-expired',
        'invalid-user-token',
      }.contains(error.code);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.profileMissing && !_stillExists
      ? widget.placeholder
      : widget.child;
}
