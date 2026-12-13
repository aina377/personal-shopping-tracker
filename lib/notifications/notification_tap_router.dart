import 'package:flutter/foundation.dart';

/// Remembers that the student tapped a budget alert in the notification tray.
///
/// The tap can arrive before any screen exists (the app was closed, so the
/// system starts it from the notification), so the tap is stored here rather
/// than acted on straight away. The student dashboard listens, opens the
/// Notifications page, and then calls [consume].
class NotificationTapRouter extends ChangeNotifier {
  NotificationTapRouter._();

  static final NotificationTapRouter instance = NotificationTapRouter._();

  /// A tap older than this is ignored, so an alert tapped long ago cannot throw
  /// a different student onto the Notifications page after they sign in.
  static const Duration tapLifetime = Duration(minutes: 2);

  DateTime? _tappedAt;

  /// True when an unhandled tap is waiting.
  bool hasPendingTap({DateTime? now}) {
    final DateTime? tappedAt = _tappedAt;
    if (tappedAt == null) return false;
    return (now ?? DateTime.now()).difference(tappedAt) <= tapLifetime;
  }

  /// Records a tap and wakes whoever is listening.
  void registerTap({DateTime? now}) {
    _tappedAt = now ?? DateTime.now();
    notifyListeners();
  }

  /// Returns true exactly once per tap, so the page is opened only once.
  bool consume({DateTime? now}) {
    final bool pending = hasPendingTap(now: now);
    _tappedAt = null;
    return pending;
  }
}
