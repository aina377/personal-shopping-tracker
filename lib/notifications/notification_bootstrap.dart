import '../services/push_notification_service.dart';

/// Registers the device notification implementation at start-up.
///
/// Phase 1 leaves the no-op implementation in place so the application runs
/// unchanged. Phase 2 (notifications) replaces the body of this function with
/// the flutter_local_notifications implementation and registers it through
/// [PushNotifications.register]; `main.dart` does not need to change.
Future<void> configureNotifications() async {
  await PushNotifications.instance.initialise();
}
