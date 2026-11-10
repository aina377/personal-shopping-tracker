import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../services/push_notification_service.dart';

/// Device notification tray implementation used by UCD019 Receive Budget Alert.
///
/// The project uses on-device local notifications instead of Firebase Cloud
/// Messaging, so no server component is needed. [BudgetAlertService] stores the
/// alert in Firestore and then calls [showBudgetAlert] through
/// [PushNotifications.instance].
class LocalPushNotificationService implements PushNotificationService {
  LocalPushNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Stable channel identifier. Android keeps the channel settings once it has
  /// been created, so this value must not change between releases.
  static const String channelId = 'budget_alerts';
  static const String channelName = 'Budget alerts';
  static const String channelDescription =
      'Warnings raised when your spending reaches or passes your budget.';

  /// The launcher icon that already ships with this project.
  static const String _androidIcon = '@mipmap/ic_launcher';

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    channelId,
    channelName,
    description: channelDescription,
    importance: Importance.high,
  );

  static const NotificationDetails _alertDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      icon: _androidIcon,
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin;

  /// Guards against repeating the platform set-up on every alert.
  bool _initialised = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialise() async {
    if (_initialised) return;

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_androidIcon),
      ),
    );
    // Creating the channel up front means the alert is delivered with high
    // importance the very first time it is raised (Android 8.0 and newer).
    await _android?.createNotificationChannel(_channel);

    _initialised = true;
  }

  /// Asks for POST_NOTIFICATIONS on Android 13 and newer.
  ///
  /// Returns false instead of throwing when the permission is denied or the
  /// platform has no notification support, so the caller can simply explain
  /// that alerts will only appear inside the application.
  @override
  Future<bool> requestPermission() async {
    try {
      await initialise();

      final AndroidFlutterLocalNotificationsPlugin? android = _android;
      if (android == null) return false;

      final bool? granted = await android.requestNotificationsPermission();
      if (granted != null) return granted;

      // Older Android versions do not have a runtime permission, so fall back
      // to whether notifications are enabled for the application.
      return await android.areNotificationsEnabled() ?? false;
    } catch (error, stackTrace) {
      debugPrint('Notification permission request failed: $error\n$stackTrace');
      return false;
    }
  }

  /// Shows the alert immediately in the notification tray.
  ///
  /// Failures are logged rather than rethrown: the alert has already been
  /// stored in Firestore by then, so the student still sees it on the
  /// Notifications page even when the device refuses to display it.
  @override
  Future<void> showBudgetAlert({
    required int id,
    required String title,
    required String message,
  }) async {
    try {
      await initialise();
      await _plugin.show(
        id: id,
        title: title,
        body: message,
        notificationDetails: _alertDetails,
      );
    } catch (error, stackTrace) {
      debugPrint('Unable to show the budget alert: $error\n$stackTrace');
    }
  }
}
