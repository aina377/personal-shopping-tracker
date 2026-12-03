import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../services/push_notification_service.dart';
import 'notification_tap_router.dart';

/// The parts of a Firebase push that the app needs in order to show it.
@immutable
class BudgetAlertPush {
  const BudgetAlertPush({
    required this.alertId,
    required this.title,
    required this.message,
  });

  final String alertId;
  final String title;
  final String message;

  /// Reads the push sent by the `sendBudgetAlertPush` Cloud Function. Returns
  /// null for a push that has nothing to show.
  static BudgetAlertPush? fromRemoteMessage(RemoteMessage remote) {
    final RemoteNotification? notification = remote.notification;
    final String title = notification?.title ?? '';
    final String message = notification?.body ?? '';
    if (title.isEmpty && message.isEmpty) return null;

    // The Cloud Function sends the Firestore alert id, which is the tag the
    // on-device alert uses too. Fall back to the push's own id otherwise.
    final String alertId =
        remote.data['notificationId']?.toString() ?? remote.messageId ?? '';

    return BudgetAlertPush(alertId: alertId, title: title, message: message);
  }
}

/// Firebase Cloud Messaging for budget alerts.
///
/// Two jobs:
///  * **Registering this phone.** The phone's FCM token is stored at
///    `users/{uid}/devices/{token}` so the `sendBudgetAlertPush` Cloud Function
///    knows where to send each alert.
///  * **Receiving pushes.** While the app is closed or in the background the
///    system shows the push itself. While the app is open the system shows
///    nothing, so this class shows it through [PushNotifications].
///
/// Every call is best effort and never throws: a phone without Google Play
/// services, or a lost connection, only means no push. The alert is still
/// stored in Firestore and shown on the device by the app.
class FcmService {
  FcmService({FirebaseMessaging? messaging, FirebaseFirestore? firestore})
    // ignore: prefer_initializing_formals
    : _messaging = messaging,
      // ignore: prefer_initializing_formals
      _firestore = firestore;

  static final FcmService instance = FcmService();

  static const Duration _pushTimeout = Duration(seconds: 5);

  // Looked up on first use, so creating this object never touches Firebase.
  FirebaseMessaging? _messaging;
  FirebaseFirestore? _firestore;
  FirebaseMessaging get _fcm => _messaging ??= FirebaseMessaging.instance;
  FirebaseFirestore get _db => _firestore ??= FirebaseFirestore.instance;

  bool _listening = false;
  String? _registeredUid;
  StreamSubscription<String>? _tokenRefresh;

  DocumentReference<Map<String, dynamic>> _deviceDocument(
    String uid,
    String token,
  ) {
    return _db.collection('users').doc(uid).collection('devices').doc(token);
  }

  /// Starts listening for pushes. Safe to call more than once.
  Future<void> listen() async {
    if (_listening) return;
    _listening = true;

    try {
      // App open: the system does not draw the push, so draw it here.
      FirebaseMessaging.onMessage.listen(_showWhileOpen);

      // App in the background: the student tapped the push.
      FirebaseMessaging.onMessageOpenedApp.listen(
        (_) => NotificationTapRouter.instance.registerTap(),
      );

      // App closed: the push launched the app.
      final RemoteMessage? launch = await _fcm.getInitialMessage();
      if (launch != null) NotificationTapRouter.instance.registerTap();
    } catch (error, stackTrace) {
      debugPrint('Push notifications unavailable: $error\n$stackTrace');
    }
  }

  Future<void> _showWhileOpen(RemoteMessage remote) async {
    final BudgetAlertPush? push = BudgetAlertPush.fromRemoteMessage(remote);
    if (push == null) return;

    await PushNotifications.instance.showBudgetAlert(
      alertId: push.alertId,
      title: push.title,
      message: push.message,
    );
  }

  /// Stores this phone's token for [uid] and keeps it current.
  Future<void> registerDevice(String uid) async {
    try {
      _registeredUid = uid;

      final String? token = await _fcm.getToken();
      if (token != null) await _saveToken(uid, token);

      // FCM replaces the token now and then; the new one must be stored too.
      _tokenRefresh ??= _fcm.onTokenRefresh.listen((String refreshed) {
        final String? current = _registeredUid;
        if (current != null) unawaited(_saveToken(current, refreshed));
      });
    } catch (error, stackTrace) {
      debugPrint('Unable to register this device: $error\n$stackTrace');
    }
  }

  Future<void> _saveToken(String uid, String token) async {
    try {
      await _deviceDocument(uid, token).set(<String, dynamic>{
        'token': token,
        'platform': defaultTargetPlatform.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error, stackTrace) {
      debugPrint('Unable to store the push token: $error\n$stackTrace');
    }
  }

  /// Stops this phone receiving the student's alerts. Call it **before**
  /// signing out, while the student is still allowed to edit their own data.
  Future<void> unregisterDevice({String? uid}) async {
    final String? student = uid ?? _registeredUid;
    _registeredUid = null;

    try {
      await _tokenRefresh?.cancel();
      _tokenRefresh = null;

      // The time limits keep sign-out moving on a phone that cannot reach the
      // push service, such as an iPhone running a sideloaded build.
      final String? token = await _fcm.getToken().timeout(_pushTimeout);
      if (student != null && token != null) {
        await _deviceDocument(student, token).delete();
      }
      // A new token is issued the next time someone signs in on this phone, so
      // alerts for the previous student can never reach the next one.
      await _fcm.deleteToken().timeout(_pushTimeout);
    } catch (error, stackTrace) {
      debugPrint('Unable to unregister this device: $error\n$stackTrace');
    }
  }
}
