import '../models/app_notification.dart';
import '../models/budget.dart';
import '../models/expense.dart';
import 'budget_service.dart';
import 'expense_service.dart';
import 'notification_service.dart';
import 'push_notification_service.dart';

/// Raises the budget alert described by UCD019.
///
/// Call [evaluate] after an expense or budget change. It recalculates the
/// student's spending for the active budget period and, when the status has
/// reached Warning or Exceeded for the first time in that period, stores a
/// notification and shows it on the device. A Safe status never notifies.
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
    final totalSpending = Expense.totalOf(
      expenses.where((expense) => budget.isActiveOn(expense.dateTime)),
    );
    final status = SpendingStatus.evaluate(
      totalSpending: totalSpending,
      budgetAmount: budget.amount,
    );
    final type = NotificationType.fromSpendingStatus(status);
    if (type == null) return null;

    final alreadySent = await _notificationService.hasAlertForPeriod(
      studentId: studentId,
      budgetId: budget.id,
      type: type,
    );
    if (alreadySent) return null;

    await _notificationService.createAlert(
      studentId: studentId,
      type: type,
      budgetId: budget.id,
      budgetPeriodStart: budget.startDate,
    );

    await PushNotifications.instance.showBudgetAlert(
      id: _alertId(budget.id, type),
      title: AppNotification.titleFor(type),
      message: AppNotification.messageFor(type),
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

  /// A stable 31-bit identifier so re-showing the same alert replaces it
  /// instead of stacking duplicates in the notification tray.
  static int _alertId(String budgetId, NotificationType type) {
    return (budgetId.hashCode ^ (type.index + 1)) & 0x7fffffff;
  }
}
