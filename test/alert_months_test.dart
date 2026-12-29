import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/app_notification.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/notifications/notifications_page.dart';
import 'package:personal_shopping_tracker/services/budget_alert_service.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

AppNotification _alert(
  String id,
  DateTime? at, {
  String item = '',
  bool full = false,
}) => AppNotification(
  notificationId: id,
  studentId: 'u1',
  title: 'Warning',
  message: 'You have used 92% of your monthly budget.',
  type: NotificationType.warning,
  status: NotificationStatus.read,
  budgetId: 'b',
  budgetPeriodStart: full ? DateTime(2026, 12) : at,
  createdAt: at,
  itemName: item,
  categoryName: item.isEmpty ? '' : 'Food & Beverages',
  expenseDate: item.isEmpty ? null : DateTime(2026, 11, 18),
  budgetPeriod: full ? BudgetPeriod.monthly : null,
  budgetPeriodEnd: full ? DateTime(2026, 12, 31) : null,
  topCategoryName: full ? 'Food & Beverages' : '',
  topCategoryTotal: full ? 780.4 : 0,
);

Expense _expense(String id, String name, DateTime saved, {String? receiptId}) =>
    Expense(
      id: id,
      studentId: 'u1',
      itemName: name,
      price: 5,
      quantity: 1,
      categoryId: 'c',
      categoryName: 'Food & Beverages',
      dateTime: DateTime(2026, 11, 18),
      hasTime: false,
      source: ExpenseSource.manual,
      note: '',
      createdAt: saved,
      updatedAt: saved,
      receiptId: receiptId,
    );

void main() {
  group('NotificationMonth', () {
    test('groups alerts by month, newest month and alert first', () {
      final months = NotificationMonth.group([
        _alert('a', DateTime(2026, 10, 30)),
        _alert('b', DateTime(2026, 11, 2)),
        _alert('c', DateTime(2026, 11, 20)),
        _alert('d', DateTime(2025, 12, 31)),
      ]);
      expect(months.map((m) => m.label), [
        'November 2026',
        'October 2026',
        'December 2025',
      ]);
      expect(months[0].notifications.map((n) => n.notificationId), ['c', 'b']);
    });

    test('an alert without a time stamp yet is this month', () {
      final months = NotificationMonth.group([
        _alert('a', null),
      ], now: DateTime(2026, 12, 5));
      expect(months.single.label, 'December 2026');
    });
  });

  group('AlertTrigger', () {
    test('is the expense saved last', () {
      final trigger = AlertTrigger.latestOf([
        _expense('1', 'Teh Ais', DateTime(2026, 11, 18, 9)),
        _expense('2', 'Nasi Lemak', DateTime(2026, 11, 18, 12)),
      ])!;
      expect(trigger.itemName, 'Nasi Lemak');
      expect(trigger.categoryName, 'Food & Beverages');
      expect(trigger.date, DateTime(2026, 11, 18));
    });

    test('lines of one receipt say how many more there are', () {
      final trigger = AlertTrigger.latestOf([
        _expense('1', 'Bread', DateTime(2026, 11, 18, 12), receiptId: 'r'),
        _expense('2', 'Milk', DateTime(2026, 11, 18, 12, 0, 1), receiptId: 'r'),
        _expense('3', 'Old', DateTime(2026, 11, 1)),
      ])!;
      expect(trigger.itemName, 'Milk + 1 more');
    });

    test('no expenses gives no trigger', () {
      expect(AlertTrigger.latestOf(const <Expense>[]), isNull);
    });
  });

  group('alerts raised by a budget change', () {
    test('saving an edited budget says it was changed', () {
      final cause = AlertCause.budgetSaved(
        period: BudgetPeriod.monthly,
        amount: 1800,
        isNew: false,
      );
      expect(
        cause.sentence,
        'This alert came after you changed your monthly budget to RM 1800.00.',
      );
      expect(
        cause.deviceSentence,
        'After you changed your monthly budget to RM 1800.00.',
      );
    });

    test('a first budget says it was set', () {
      final cause = AlertCause.budgetSaved(
        period: BudgetPeriod.weekly,
        amount: 120.5,
        isNew: true,
      );
      expect(
        cause.sentence,
        'This alert came after you set your weekly budget to RM 120.50.',
      );
    });

    test('choosing another dashboard budget names the budget', () {
      final cause = AlertCause.activeBudgetChanged(BudgetPeriod.monthly);
      expect(
        cause.sentence,
        'This alert came after you changed your active budget to Monthly.',
      );
    });

    test('the phone notification uses the cause instead of a purchase', () {
      final text = deviceAlertMessage(
        message:
            'You have exceeded your monthly budget by RM251.93 (114% used).',
        period: BudgetPeriod.monthly,
        periodStart: DateTime(2026, 12),
        periodEnd: DateTime(2026, 12, 31),
        cause: AlertCause.activeBudgetChanged(BudgetPeriod.monthly),
        topCategoryName: 'Groceries',
        topCategoryTotal: 780.4,
      );
      expect(
        text,
        'You have exceeded your monthly budget by RM251.93 (114% used).\n'
        'Monthly budget, 01/12/2026 - 31/12/2026. '
        'After you changed your active budget to Monthly. '
        'Top: Groceries RM 780.40.',
      );
    });
  });

  group('alert wording', () {
    test('the period line names the budget and its dates', () {
      final alert = AppNotification(
        notificationId: 'a',
        studentId: 'u1',
        title: 'Warning',
        message: 'm',
        type: NotificationType.warning,
        status: NotificationStatus.unread,
        budgetId: 'b',
        budgetPeriodStart: DateTime(2026, 12, 28),
        createdAt: DateTime(2026, 12, 30),
        budgetPeriod: BudgetPeriod.weekly,
        budgetPeriodEnd: DateTime(2027, 1, 3),
        topCategoryName: 'Groceries',
        topCategoryTotal: 95.2,
      );
      expect(alert.periodLine, 'Weekly budget · 28/12/2026 – 03/01/2027');
      expect(alert.topCategoryLead, 'Highest spending this week:');
      expect(alert.topCategoryAmount, 'RM 95.20');
    });

    test('an older alert has no period line or top category', () {
      final alert = _alert('a', DateTime(2026, 11, 2), item: 'Teh');
      expect(alert.periodLine, isNull);
      expect(alert.topCategoryLead, isNull);
    });

    test(
      'the phone notification gives the period, purchase and top category',
      () {
        final text = deviceAlertMessage(
          message: 'You have used 98% of your monthly budget (RM1769.93 of RM1800.00).',
          period: BudgetPeriod.monthly,
          periodStart: DateTime(2026, 12),
          periodEnd: DateTime(2026, 12, 31),
          trigger: AlertTrigger(
            itemName: 'AIK CHEONG',
            categoryName: 'Groceries',
            date: DateTime(2026, 12, 30),
          ),
          topCategoryName: 'Food & Beverages',
          topCategoryTotal: 780.4,
        );
        expect(
          text,
          'You have used 98% of your monthly budget (RM1769.93 of RM1800.00).\n'
          'Monthly budget, 01/12/2026 - 31/12/2026. '
          'After: AIK CHEONG (Groceries), 30/12/2026. '
          'Top: Food & Beverages RM 780.40.',
        );
      },
    );

    test('the phone notification still works with no purchase', () {
      final text = deviceAlertMessage(
        message: 'm',
        period: BudgetPeriod.weekly,
        periodStart: DateTime(2026, 12, 28),
        periodEnd: DateTime(2027, 1, 3),
      );
      expect(text, 'm\nWeekly budget, 28/12/2026 - 03/01/2027.');
    });
  });

  testWidgets('an alert shows its period, purchase and top category', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => AppPaletteScope(child: child!),
        home: NotificationsPage(
          studentId: 'u1',
          notificationsStream: Stream.value([
            _alert('a', DateTime.now(), item: 'Nasi Lemak', full: true),
            // Older than 'a', so 'a' is always the first card on screen.
            _alert('b', DateTime.now().subtract(const Duration(hours: 1))),
          ]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.text('Monthly budget · 01/12/2026 – 31/12/2026'),
      findsOneWidget,
    );
    expect(
      find.text(
        'This alert came after you saved Nasi Lemak (Food & Beverages) '
        'on 18/11/2026.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Highest spending this month: Food & Beverages, RM 780.40.'),
      findsOneWidget,
    );
  });

  testWidgets('an alert from a budget change shows its cause, not a purchase', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);

    final alert = AppNotification(
      notificationId: 'c',
      studentId: 'u1',
      title: 'Budget Exceeded',
      message: 'You have exceeded your monthly budget by RM251.93 (114% used).',
      type: NotificationType.exceeded,
      status: NotificationStatus.unread,
      budgetId: 'b',
      budgetPeriodStart: DateTime(2026, 12),
      createdAt: DateTime.now(),
      budgetPeriod: BudgetPeriod.monthly,
      budgetPeriodEnd: DateTime(2026, 12, 31),
      causeText: 'This alert came after you changed your monthly budget to RM 1800.00.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => AppPaletteScope(child: child!),
        home: NotificationsPage(
          studentId: 'u1',
          notificationsStream: Stream.value([alert]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.text(
        'This alert came after you changed your monthly budget to RM 1800.00.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('after you saved'), findsNothing);
  });
}
