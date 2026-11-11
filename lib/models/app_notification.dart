import 'package:cloud_firestore/cloud_firestore.dart';

import 'budget.dart';
import 'shopping_list.dart' show asFirestoreDate;

/// Budget alert level stored with a notification (SDD table 3.8).
enum NotificationType {
  warning,
  exceeded;

  String get storageValue => name;

  static NotificationType fromStorageValue(Object? value) {
    return value?.toString() == NotificationType.exceeded.storageValue
        ? NotificationType.exceeded
        : NotificationType.warning;
  }

  /// Only Warning and Exceeded raise an alert; Safe never notifies.
  static NotificationType? fromSpendingStatus(SpendingStatus status) {
    return switch (status) {
      SpendingStatus.safe => null,
      SpendingStatus.warning => NotificationType.warning,
      SpendingStatus.exceeded => NotificationType.exceeded,
    };
  }
}

enum NotificationStatus {
  unread,
  read;

  String get storageValue => name;

  static NotificationStatus fromStorageValue(Object? value) {
    return value?.toString() == NotificationStatus.read.storageValue
        ? NotificationStatus.read
        : NotificationStatus.unread;
  }
}

/// A budget alert shown on the student's Notifications page (SDD class 208).
class AppNotification {
  const AppNotification({
    required this.notificationId,
    required this.studentId,
    required this.title,
    required this.message,
    required this.type,
    required this.status,
    required this.budgetId,
    required this.budgetPeriodStart,
    required this.createdAt,
  });

  final String notificationId;
  final String studentId;
  final String title;
  final String message;
  final NotificationType type;
  final NotificationStatus status;

  /// The budget period the alert belongs to. An alert is raised on every Save
  /// that lands in Warning or Exceeded, so these fields only record context.
  final String budgetId;
  final DateTime? budgetPeriodStart;
  final DateTime? createdAt;

  bool get isUnread => status == NotificationStatus.unread;

  factory AppNotification.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    return AppNotification(
      notificationId: document.id,
      studentId: data['studentId']?.toString() ?? '',
      title: data['title']?.toString() ?? '',
      message: data['message']?.toString() ?? '',
      type: NotificationType.fromStorageValue(data['type']),
      status: NotificationStatus.fromStorageValue(data['status']),
      budgetId: data['budgetId']?.toString() ?? '',
      budgetPeriodStart: asFirestoreDate(data['budgetPeriodStart']),
      createdAt: asFirestoreDate(data['createdAt']),
    );
  }

  /// Exact alert wording required by SRS UCD019 and SDD 5.8.2.1.
  static String titleFor(NotificationType type) {
    return switch (type) {
      NotificationType.warning => 'Warning',
      NotificationType.exceeded => 'Budget Exceeded',
    };
  }

  static String messageFor(NotificationType type) {
    return switch (type) {
      NotificationType.warning => 'Warning: You have used 80% of your budget.',
      NotificationType.exceeded =>
        'Budget Exceeded: You have exceeded your budget.',
    };
  }
}
