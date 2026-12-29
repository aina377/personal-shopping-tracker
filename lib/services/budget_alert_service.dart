import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../models/budget.dart';
import '../models/expense.dart';
import '../utils/expense_format.dart';
import 'budget_service.dart';
import 'budget_summary.dart';
import 'expense_service.dart';
import 'notification_service.dart';
import 'push_notification_service.dart';
import 'spending_report.dart';

/// Raises the budget alert described by UCD019.
///
/// Call [evaluate] after an expense or budget change. It recalculates the
/// student's spending for the active budget period and, whenever the status is
/// Warning or Exceeded, stores one notification and shows it on the device.
/// A Safe status never notifies. There is no once-per-level check: every Save
/// that lands in Warning or Exceeded raises one notification.
class BudgetAlertService {
  BudgetAlertService({
    BudgetService? budgetService,
    ExpenseService? expenseService,
    NotificationService? notificationService,
  }) : _budgetService = budgetService ?? BudgetService(),
       _expenseService = expenseService ?? ExpenseService(),
       _notificationService = notificationService ?? NotificationService();

  final BudgetService _budgetService;
  final ExpenseService _expenseService;
  final NotificationService _notificationService;

  /// Returns the alert that was raised, or null when nothing needed sending.
  ///
  /// An alert raised after a saved expense names that expense. A budget change
  /// ([cause]) raises it instead, so the alert says what the student just did.
  Future<NotificationType?> evaluate({
    required String studentId,
    AlertCause? cause,
  }) async {
    final budget = await _activeBudget(studentId);
    if (budget == null) {
      debugPrint('Budget alert check: no active budget for today.');
      return null;
    }

    final expenses = await _expenseService.fetchStudentExpenses(studentId);
    // Same calculation as the dashboard and the Budget page.
    final summary = BudgetSummary.of(budget, expenses);
    final type = NotificationType.fromSpendingStatus(summary.status);
    // Shown only in a debug build, to see why an alert did or did not appear.
    debugPrint(
      'Budget alert check: ${budget.period.name} budget '
      'RM${budget.amount.toStringAsFixed(2)}, spent '
      'RM${summary.totalSpent.toStringAsFixed(2)} '
      '(${summary.roundedPercentUsed}%) -> ${summary.status.label}',
    );
    if (type == null) return null;
    final trigger = cause == null ? AlertTrigger.latestOf(expenses) : null;
    // The same category totals as the Reports page shows for this period.
    final top = SpendingReport.build(
      period: budget.period,
      range: budget.range,
      allExpenses: expenses,
    ).highestCategory;

    // The same sentence the dashboard banner shows.
    final message = summary.statusMessage(budget.period);

    final alertId = await _notificationService.createAlert(
      studentId: studentId,
      type: type,
      message: message,
      budgetId: budget.id,
      budgetPeriodStart: budget.startDate,
      itemName: trigger?.itemName ?? '',
      categoryName: trigger?.categoryName ?? '',
      expenseDate: trigger?.date,
      budgetPeriod: budget.period,
      budgetPeriodEnd: budget.endDate,
      topCategoryName: top?.categoryName ?? '',
      topCategoryTotal: top?.total ?? 0,
      causeText: cause?.sentence ?? '',
    );

    // Storing the alert also makes the `sendBudgetAlertPush` Cloud Function
    // push it to the student's phones. This phone shows it straight away so
    // the alert does not wait for the server; the push carries the same
    // [alertId], so it replaces this notification instead of repeating it.
    await PushNotifications.instance.showBudgetAlert(
      alertId: alertId,
      title: AppNotification.titleFor(type),
      message: deviceAlertMessage(
        message: message,
        period: budget.period,
        periodStart: budget.startDate,
        periodEnd: budget.endDate,
        trigger: trigger,
        cause: cause,
        topCategoryName: top?.categoryName ?? '',
        topCategoryTotal: top?.total ?? 0,
      ),
    );

    return type;
  }

  Future<Budget?> _activeBudget(String studentId) async {
    final budgets = await _budgetService.fetchStudentBudgets(studentId);
    if (budgets.isEmpty) return null;

    final settings = await _budgetService.fetchStudentBudgetSettings(studentId);
    return Budget.activeBudgetFor(
      budgets,
      DateTime.now(),
      activeBudgetId: settings?.activeBudgetId,
    );
  }
}

/// The text of the notification on the phone. The tray shows it shorter than
/// the card in the app, so the purchase and the top category share a line. The
/// status sentence comes first because the lock screen shows only that line:
///
/// You have used 98% of your monthly budget (RM1769.93 of RM1800.00).
/// Monthly budget, 01/12/2026 - 31/12/2026. After: AIK CHEONG (Groceries),
/// 30/12/2026. Top: Food & Beverages RM 780.40.
String deviceAlertMessage({
  required String message,
  required BudgetPeriod period,
  required DateTime periodStart,
  required DateTime periodEnd,
  AlertTrigger? trigger,
  AlertCause? cause,
  String topCategoryName = '',
  double topCategoryTotal = 0,
}) {
  final after = cause != null
      ? ' ${cause.deviceSentence}'
      : trigger == null
      ? ''
      : ' After: ${trigger.itemName}'
            '${trigger.categoryName.isEmpty ? '' : ' (${trigger.categoryName})'}'
            ', ${formatExpenseDate(trigger.date)}.';
  final top = topCategoryName.isEmpty
      ? ''
      : ' Top: $topCategoryName RM ${topCategoryTotal.toStringAsFixed(2)}.';
  return '$message\n${period.label} budget, '
      '${formatExpenseDate(periodStart)} - ${formatExpenseDate(periodEnd)}.'
      '$after$top';
}

/// A budget change that raises an alert, in place of a saved expense.
class AlertCause {
  const AlertCause._(this.sentence, this.deviceSentence);

  /// The student saved a budget: [isNew] when it is the first one for the
  /// period, otherwise it was edited.
  factory AlertCause.budgetSaved({
    required BudgetPeriod period,
    required double amount,
    required bool isNew,
  }) {
    final what =
        '${isNew ? 'set' : 'changed'} your ${period.label.toLowerCase()} '
        'budget to RM ${amount.toStringAsFixed(2)}.';
    return AlertCause._('This alert came after you $what', 'After you $what');
  }

  /// The student chose another budget for the dashboard to follow.
  factory AlertCause.activeBudgetChanged(BudgetPeriod period) {
    final what = 'changed your active budget to ${period.label}.';
    return AlertCause._('This alert came after you $what', 'After you $what');
  }

  /// The sentence on the alert card.
  final String sentence;

  /// The same, shorter, for the notification on the phone.
  final String deviceSentence;
}

/// The purchase an alert tells the student about: the expense saved last, so
/// the alert can name its item, category and date. Lines of one receipt are
/// shown as the last line "+ N more".
class AlertTrigger {
  const AlertTrigger({
    required this.itemName,
    required this.categoryName,
    required this.date,
  });

  final String itemName;
  final String categoryName;
  final DateTime date;

  static AlertTrigger? latestOf(Iterable<Expense> expenses) {
    Expense? latest;
    for (final expense in expenses) {
      if (latest == null || expense.createdAt.isAfter(latest.createdAt)) {
        latest = expense;
      }
    }
    if (latest == null) return null;

    final receiptId = latest.receiptId;
    final others = receiptId == null || receiptId.isEmpty
        ? 0
        : expenses
              .where((e) => e.receiptId == receiptId && e.id != latest!.id)
              .length;
    final name = latest.itemName.trim().isEmpty
        ? 'Expense'
        : latest.itemName.trim();
    return AlertTrigger(
      itemName: others == 0 ? name : '$name + $others more',
      categoryName: latest.categoryName,
      date: latest.purchaseDay,
    );
  }
}
