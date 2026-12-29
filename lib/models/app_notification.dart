import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/expense_format.dart';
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
    this.itemName = '',
    this.categoryName = '',
    this.expenseDate,
    this.budgetPeriod,
    this.budgetPeriodEnd,
    this.topCategoryName = '',
    this.topCategoryTotal = 0,
    this.causeText = '',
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

  /// The purchase that raised the alert: its item, category and purchase date.
  /// Empty / null on alerts raised before these were stored.
  final String itemName;
  final String categoryName;
  final DateTime? expenseDate;

  bool get hasPurchase => itemName.isNotEmpty;

  /// Whether the budget was weekly or monthly, and the last day of its
  /// period ([budgetPeriodStart] is the first). Null on older alerts.
  final BudgetPeriod? budgetPeriod;
  final DateTime? budgetPeriodEnd;

  /// The category with the most spending in that period, and its total.
  final String topCategoryName;
  final double topCategoryTotal;

  /// Set when a budget change raised the alert instead of a saved expense, for
  /// example "This alert came after you changed your monthly budget to
  /// RM 1800.00." Empty on alerts raised by an expense.
  final String causeText;

  bool get hasCause => causeText.isNotEmpty;

  bool get hasTopCategory => topCategoryName.isNotEmpty;

  /// "Monthly budget · 01/12/2026 – 31/12/2026", so the student can tell which
  /// budget the alert is about. Null on alerts raised before it was stored.
  String? get periodLine {
    final period = budgetPeriod;
    final start = budgetPeriodStart;
    final end = budgetPeriodEnd;
    if (period == null || start == null || end == null) return null;
    return '${period.label} budget · '
        '${formatExpenseDate(start)} – ${formatExpenseDate(end)}';
  }

  /// "Highest spending this month:" (the category and amount follow it).
  String? get topCategoryLead {
    if (!hasTopCategory) return null;
    final unit = budgetPeriod == BudgetPeriod.weekly ? 'week' : 'month';
    return 'Highest spending this $unit:';
  }

  String get topCategoryAmount => 'RM ${topCategoryTotal.toStringAsFixed(2)}';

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
      itemName: data['itemName']?.toString() ?? '',
      categoryName: data['categoryName']?.toString() ?? '',
      expenseDate: asFirestoreDate(data['expenseDate']),
      budgetPeriod: data['budgetPeriod'] == null
          ? null
          : BudgetPeriod.fromStorageValue(data['budgetPeriod']),
      budgetPeriodEnd: asFirestoreDate(data['budgetPeriodEnd']),
      topCategoryName: data['topCategoryName']?.toString() ?? '',
      topCategoryTotal: (data['topCategoryTotal'] as num?)?.toDouble() ?? 0,
      causeText: data['causeText']?.toString() ?? '',
    );
  }

  /// Exact alert wording required by SRS UCD019 and SDD 5.8.2.1.
  static String titleFor(NotificationType type) {
    return switch (type) {
      NotificationType.warning => 'Warning',
      NotificationType.exceeded => 'Budget Exceeded',
    };
  }
}

/// Alerts of one calendar month, for the Notifications list.
class NotificationMonth {
  const NotificationMonth({
    required this.year,
    required this.month,
    required this.notifications,
  });

  final int year;
  final int month;

  /// Newest first.
  final List<AppNotification> notifications;

  static const _names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String get label => '${_names[month - 1]} $year';

  /// Groups alerts by the month they were raised, newest month first. An alert
  /// still waiting for its server time stamp belongs to the current month.
  static List<NotificationMonth> group(
    Iterable<AppNotification> notifications, {
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final byMonth = <int, List<AppNotification>>{};
    for (final notification in notifications) {
      final date = notification.createdAt ?? today;
      byMonth
          .putIfAbsent(date.year * 12 + date.month - 1, () => [])
          .add(notification);
    }
    final keys = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final key in keys)
        NotificationMonth(
          year: key ~/ 12,
          month: key % 12 + 1,
          notifications: byMonth[key]!
            ..sort(
              (a, b) => (b.createdAt ?? today).compareTo(a.createdAt ?? today),
            ),
        ),
    ];
  }
}
