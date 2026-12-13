/// Contract for delivering a budget alert to the device notification tray.
///
/// Phase 1 registers [NoopPushNotificationService] so the rest of the
/// application compiles and behaves correctly before the notification feature
/// is built. The `lib/notifications/` implementation replaces it at startup
/// through [PushNotifications.register], so no other file needs to change.
abstract class PushNotificationService {
  /// Prepares the platform channel. Safe to call more than once.
  Future<void> initialise();

  /// Android 13 and newer require the student to grant POST_NOTIFICATIONS.
  /// Returns false when the permission is denied or unavailable.
  Future<bool> requestPermission();

  /// Displays a budget alert immediately.
  ///
  /// [alertId] is the Firestore id of the stored alert. Showing the same alert
  /// twice (once from the app, once from the push) replaces the notification
  /// instead of stacking a second one.
  Future<void> showBudgetAlert({
    required String alertId,
    required String title,
    required String message,
  });
}

class NoopPushNotificationService implements PushNotificationService {
  const NoopPushNotificationService();

  @override
  Future<void> initialise() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> showBudgetAlert({
    required String alertId,
    required String title,
    required String message,
  }) async {}
}

/// Single registration point for the active notification implementation.
class PushNotifications {
  const PushNotifications._();

  static PushNotificationService _instance =
      const NoopPushNotificationService();

  static PushNotificationService get instance => _instance;

  static void register(PushNotificationService service) {
    _instance = service;
  }
}
