import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../services/push_notification_service.dart';
import 'notification_tap_router.dart';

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

  /// Every alert uses notification id 0 and is told apart by its tag (the
  /// Firestore alert id). That is how the Firebase push, which Android posts
  /// with the same tag and id 0, replaces the on-device alert for the same
  /// budget alert instead of appearing a second time.
  static const int _notificationId = 0;

  static NotificationDetails _alertDetails(String alertId, String message) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        icon: _androidIcon,
        importance: Importance.high,
        priority: Priority.high,
        tag: alertId,
        // The alert has several lines (budget period, status, purchase), so
        // the expanded notification shows all of them instead of one line.
        styleInformation: BigTextStyleInformation(message),
        // Replacing an alert that is already showing must not ring again.
        onlyAlertOnce: true,
        // Without this Android treats the alert as PRIVATE, and a phone whose
        // lock screen hides private content (or that is still waiting for face
        // unlock) shows nothing at all. PUBLIC lets the full alert appear.
        visibility: NotificationVisibility.public,
      ),
    );
  }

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
      // The app is already running (or in the background) when the alert is
      // tapped.
      onDidReceiveNotificationResponse: (_) =>
          NotificationTapRouter.instance.registerTap(),
    );
    // Creating the channel up front means the alert is delivered with high
    // importance the very first time it is raised (Android 8.0 and newer).
    await _android?.createNotificationChannel(_channel);

    _initialised = true;

    // The alert was tapped while the app was closed, so the system started the
    // app from it. The callback above is not called in that case.
    final NotificationAppLaunchDetails? launch = await _plugin
        .getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      NotificationTapRouter.instance.registerTap();
    }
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
    required String alertId,
    required String title,
    required String message,
  }) async {
    try {
      await initialise();
      // Only the newest alert stays in the tray. Once three or four alerts
      // from the app are waiting there, Android groups them under one summary
      // and stops popping up new ones, so every alert after the first few
      // arrived silently. Older alerts are still on the Notifications page.
      await _plugin.cancelAll();
      await _plugin.show(
        id: _notificationId,
        title: title,
        body: message,
        notificationDetails: _alertDetails(alertId, message),
      );
    } catch (error, stackTrace) {
      debugPrint('Unable to show the budget alert: $error\n$stackTrace');
    }
  }
}
