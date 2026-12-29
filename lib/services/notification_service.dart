import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_notification.dart';
import '../models/budget.dart';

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
          final notifications =
              snapshot.docs.map(AppNotification.fromFirestore).toList()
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

  /// Stores an alert with status "unread" (SDD 5.8.2.1).
  ///
  /// [message] is built by `BudgetSummary.statusMessage` from the real budget
  /// figures, so the stored alert and the device notification read the same.
  Future<String> createAlert({
    required String studentId,
    required NotificationType type,
    required String message,
    required String budgetId,
    required DateTime budgetPeriodStart,
    String itemName = '',
    String categoryName = '',
    DateTime? expenseDate,
    BudgetPeriod? budgetPeriod,
    DateTime? budgetPeriodEnd,
    String topCategoryName = '',
    double topCategoryTotal = 0,
    String causeText = '',
  }) async {
    final document = _notifications.doc();
    await document.set(<String, dynamic>{
      'studentId': studentId,
      'title': AppNotification.titleFor(type),
      'message': message,
      'type': type.storageValue,
      'status': NotificationStatus.unread.storageValue,
      'budgetId': budgetId,
      'budgetPeriodStart': Timestamp.fromDate(budgetPeriodStart),
      'createdAt': FieldValue.serverTimestamp(),
      if (itemName.isNotEmpty) 'itemName': itemName,
      if (categoryName.isNotEmpty) 'categoryName': categoryName,
      if (expenseDate != null) 'expenseDate': Timestamp.fromDate(expenseDate),
      if (budgetPeriod != null) 'budgetPeriod': budgetPeriod.storageValue,
      if (budgetPeriodEnd != null)
        'budgetPeriodEnd': Timestamp.fromDate(budgetPeriodEnd),
      if (causeText.isNotEmpty) 'causeText': causeText,
      if (topCategoryName.isNotEmpty) ...{
        'topCategoryName': topCategoryName,
        'topCategoryTotal': topCategoryTotal,
      },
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
