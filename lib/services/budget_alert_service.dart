import '../models/app_notification.dart';
import '../models/budget.dart';
import 'budget_service.dart';
import 'budget_summary.dart';
import 'expense_service.dart';
import 'notification_service.dart';
import 'push_notification_service.dart';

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
  Future<NotificationType?> evaluate({required String studentId}) async {
    final budget = await _activeBudget(studentId);
    if (budget == null) return null;

    final expenses = await _expenseService.fetchStudentExpenses(studentId);
    // Same calculation as the dashboard and the Budget page.
    final summary = BudgetSummary.of(budget, expenses);
    final type = NotificationType.fromSpendingStatus(summary.status);
    if (type == null) return null;

    // The same sentence the dashboard banner shows.
    final message = summary.statusMessage(budget.period);

    final alertId = await _notificationService.createAlert(
      studentId: studentId,
      type: type,
      message: message,
      budgetId: budget.id,
      budgetPeriodStart: budget.startDate,
    );

    // Storing the alert also makes the `sendBudgetAlertPush` Cloud Function
    // push it to the student's phones. This phone shows it straight away so
    // the alert does not wait for the server; the push carries the same
    // [alertId], so it replaces this notification instead of repeating it.
    await PushNotifications.instance.showBudgetAlert(
      alertId: alertId,
      title: AppNotification.titleFor(type),
      message: message,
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
