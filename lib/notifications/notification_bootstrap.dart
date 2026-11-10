import 'package:flutter/foundation.dart';

import '../services/push_notification_service.dart';
import 'local_push_notification_service.dart';

/// Registers the device notification implementation at start-up.
///
/// `main.dart` awaits this before the application starts. It never throws: if
/// the platform channel is unavailable the no-op implementation stays
/// registered, so the application still runs and budget alerts are recorded in
/// Firestore even though they cannot be shown on the device.
Future<void> configureNotifications() async {
  try {
    final LocalPushNotificationService service = LocalPushNotificationService();
    await service.initialise();
    PushNotifications.register(service);
  } catch (error, stackTrace) {
    debugPrint('Device notifications unavailable: $error\n$stackTrace');
    // Leave the no-op implementation registered.
    PushNotifications.register(const NoopPushNotificationService());
  }
}
