import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_notification.dart';

/// Data access for budget alerts (SDD NotificationDA).
///
/// Alerts are sorted in memory instead of with `orderBy` so the application
/// does not depend on a composite Firestore index.
class NotificationService {
  NotificationService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _notifications =>
      _firestore.collection('notifications');

  Stream<List<AppNotification>> watchNotifications(String studentId) {
    return _notifications
        .where('studentId', isEqualTo: studentId)
        .snapshots()
        .map((snapshot) {
          final notifications = snapshot.docs
              .map(AppNotification.fromFirestore)
              .toList()
            ..sort((first, second) {
              final firstDate = first.createdAt;
              final secondDate = second.createdAt;
              if (firstDate == null || secondDate == null) return 0;
              return secondDate.compareTo(firstDate);
            });
          return notifications;
        });
  }

  Stream<int> watchUnreadCount(String studentId) {
    return watchNotifications(studentId).map(
      (notifications) =>
          notifications.where((notification) => notification.isUnread).length,
    );
  }

  /// SDD 5.8.2.3.
  Future<void> markAsRead(String notificationId) {
    return _notifications.doc(notificationId).update(<String, dynamic>{
      'status': NotificationStatus.read.storageValue,
    });
  }

  Future<void> markAllAsRead(String studentId) async {
    final snapshot = await _notifications
        .where('studentId', isEqualTo: studentId)
        .where('status', isEqualTo: NotificationStatus.unread.storageValue)
        .get();

    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.update(document.reference, <String, dynamic>{
        'status': NotificationStatus.read.storageValue,
      });
    }
    await batch.commit();
  }

  /// True when this alert level was already raised for this budget period, so
  /// each level is sent only once per period (SRS UCD019 notes).
  Future<bool> hasAlertForPeriod({
    required String studentId,
    required String budgetId,
    required NotificationType type,
  }) async {
    final snapshot = await _notifications
        .where('studentId', isEqualTo: studentId)
        .where('budgetId', isEqualTo: budgetId)
        .where('type', isEqualTo: type.storageValue)
        .limit(1)
        .get();
    return snapshot.docs.isNotEmpty;
  }

  /// Stores an alert with status "unread" (SDD 5.8.2.1).
  Future<String> createAlert({
    required String studentId,
    required NotificationType type,
    required String budgetId,
    required DateTime budgetPeriodStart,
  }) async {
    final document = _notifications.doc();
    await document.set(<String, dynamic>{
      'studentId': studentId,
      'title': AppNotification.titleFor(type),
      'message': AppNotification.messageFor(type),
      'type': type.storageValue,
      'status': NotificationStatus.unread.storageValue,
      'budgetId': budgetId,
      'budgetPeriodStart': Timestamp.fromDate(budgetPeriodStart),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return document.id;
  }

  /// Used when a student deletes their account (UCD005).
  Future<void> deleteNotificationsForStudent(String studentId) async {
    final snapshot = await _notifications
        .where('studentId', isEqualTo: studentId)
        .get();
    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.delete(document.reference);
    }
    await batch.commit();
  }
}
