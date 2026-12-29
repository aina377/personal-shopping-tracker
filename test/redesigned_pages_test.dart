import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/add_expense_page.dart';
import 'package:personal_shopping_tracker/budget_page.dart';
import 'package:personal_shopping_tracker/expense_detail_page.dart';
import 'package:personal_shopping_tracker/expense_list_page.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/app_notification.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/budget_settings.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/shopping_list.dart';
import 'package:personal_shopping_tracker/notifications/notifications_page.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/ocr/receipt_scan_page.dart';
import 'package:personal_shopping_tracker/reports_page.dart';
import 'package:personal_shopping_tracker/shopping/shopping_list_screen.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

final _now = DateTime.now();

Expense _expense(String id, String name, double price, int daysAgo) {
  final day = DateTime(_now.year, _now.month, _now.day, 12);
  return Expense(
    id: id,
    studentId: 'u1',
    itemName: name,
    price: price,
    quantity: 1,
    categoryId: '',
    categoryName: 'Food',
    dateTime: day.subtract(Duration(days: daysAgo)),
    source: ExpenseSource.manual,
    note: '',
    createdAt: _now,
    updatedAt: _now,
  );
}

/// Returns a photo path without opening the camera or the gallery.
class _FakePicker extends ImagePicker {
  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async => [XFile('receipt.jpg')];

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async => XFile('receipt.jpg');
}

/// Reads a fixed two-line receipt whose Total Paid matches the items.
class _FakeOcr implements OcrService {
  @override
  Future<ReceiptScanResult> parseReceipt(String imagePath) async =>
      const ReceiptScanResult(
        items: [
          ScannedItem(itemName: 'Milo 3in1', price: 12.9),
          ScannedItem(itemName: 'Gardenia bread', price: 4.5, quantity: 2),
        ],
        purchaseDate: null,
        totalPaid: 21.9,
      );

  @override
  Future<List<String>> extractText(String imagePath) async => const [];

  @override
  Future<ScannedItem> parseSingleItem(String imagePath) async =>
      const ScannedItem(itemName: '', price: null);

  @override
  Future<void> dispose() async {}
}

Budget _monthly() {
  final range = BudgetRange.forPeriod(BudgetPeriod.monthly, _now);
  return Budget(
    id: 'm',
    studentId: 'u1',
    amount: 500,
    period: BudgetPeriod.monthly,
    startDate: range.start,
    endDate: range.end,
    createdAt: _now,
    updatedAt: _now,
  );
}

/// Pushes [page] over a blank home, as the dashboard does. The aurora never
/// stops moving, so the test pumps for a fixed time instead of settling.
Future<void> _open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);

  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: const Scaffold(),
    ),
  );
  navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
  // The nested stream builders each need a frame for their first event.
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  group('Expenses', () {
    final expenses = [
      _expense('a', 'Nasi lemak', 8.5, 0),
      _expense('b', 'Iced latte', 9.9, 0),
      _expense('c', 'Notebook', 12.9, 1),
    ];

    testWidgets('groups purchases by day with each day\'s total', (
      tester,
    ) async {
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value(expenses),
        ),
      );

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('RM 18.40'), findsOneWidget);
      expect(find.text('RM 12.90'), findsWidgets);
    });

    testWidgets('searching narrows the list', (tester) async {
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value(expenses),
        ),
      );

      await tester.enterText(find.byType(TextField), 'latte');
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Iced latte'), findsOneWidget);
      expect(find.text('Nasi lemak'), findsNothing);
      expect(find.text('1 of 3 expenses'.toUpperCase()), findsOneWidget);
    });

    testWidgets('swiping a purchase left asks before deleting it', (
      tester,
    ) async {
      await _open(
        tester,
        ExpenseListPage(
          studentId: 'u1',
          expensesStream: Stream.value(expenses),
        ),
      );

      await tester.drag(find.text('Iced latte'), const Offset(-500, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Delete expense?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Iced latte'), findsOneWidget);
    });
  });

  group('Budget', () {
    testWidgets('shows the dashboard target and offers the missing one', (
      tester,
    ) async {
      await _open(
        tester,
        BudgetPage(
          studentId: 'u1',
          budgetsStream: Stream.value([_monthly()]),
          budgetSettingsStream: Stream.value(
            BudgetSettings(activeBudgetId: 'm', updatedAt: _now),
          ),
          expensesStream: Stream.value([_expense('a', 'Lunch', 100, 0)]),
        ),
      );

      expect(find.text('20%'), findsWidgets);
      expect(find.text('Monthly budget'), findsOneWidget);
      expect(find.text('Add a weekly target'), findsOneWidget);
      expect(find.text('On dashboard'), findsOneWidget);
    });

    testWidgets('without any budget the hero invites one', (tester) async {
      await _open(
        tester,
        BudgetPage(
          studentId: 'u1',
          budgetsStream: Stream.value(const <Budget>[]),
          budgetSettingsStream: Stream.value(null),
          expensesStream: Stream.value(const <Expense>[]),
        ),
      );

      expect(find.text('No budget yet'), findsOneWidget);
      expect(find.text('Add a weekly target'), findsOneWidget);
      expect(find.text('Add a monthly target'), findsOneWidget);
    });
  });

  testWidgets('Reports shows each period\'s budget without it being selected', (
    tester,
  ) async {
    final week = BudgetRange.forPeriod(BudgetPeriod.weekly, _now);
    await _open(
      tester,
      ReportsPage(
        studentId: 'u1',
        budgetsStream: Stream.value([
          _monthly(),
          Budget(
            id: 'w',
            studentId: 'u1',
            amount: 120,
            period: BudgetPeriod.weekly,
            startDate: week.start,
            endDate: week.end,
            createdAt: _now,
            updatedAt: _now,
          ),
        ]),
        // Only the weekly budget is on the dashboard.
        budgetSettingsStream: Stream.value(
          BudgetSettings(activeBudgetId: 'w', updatedAt: _now),
        ),
        expensesStream: Stream.value([_expense('a', 'Lunch', 12, 0)]),
      ),
    );

    expect(find.textContaining('RM 120.00 budget'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('RM 500.00 budget'), findsOneWidget);
  });

  testWidgets('Reports switches between weekly and monthly', (tester) async {
    await _open(
      tester,
      ReportsPage(
        studentId: 'u1',
        budgetsStream: Stream.value(const <Budget>[]),
        budgetSettingsStream: Stream.value(null),
        expensesStream: Stream.value([_expense('a', 'Lunch', 12, 0)]),
      ),
    );

    expect(find.text('This month'), findsOneWidget);

    await tester.tap(find.text('Weekly'));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('This week'), findsOneWidget);
    expect(find.text('Spending by day'), findsOneWidget);
  });

  testWidgets('Reports charts spending month by month for a year', (
    tester,
  ) async {
    await _open(
      tester,
      ReportsPage(
        studentId: 'u1',
        budgetsStream: Stream.value(const <Budget>[]),
        budgetSettingsStream: Stream.value(null),
        expensesStream: Stream.value([
          _expense('a', 'Lunch', 12, 0),
          _expense('b', 'Old lunch', 30, 70),
        ]),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Spending by month'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Spending by month'), findsOneWidget);
    expect(find.text('${_now.year}'), findsOneWidget);

    // A bar can be tapped anywhere in its column, so a short or empty month
    // still shows its amount.
    final charts = tester.widgetList<BarChart>(find.byType(BarChart)).toList();
    expect(charts, isNotEmpty);
    for (final chart in charts) {
      expect(chart.data.barTouchData.allowTouchBarBackDraw, isTrue);
    }
    expect(find.text('Next year'), findsNothing);

    // The three status colours are always explained, with the thresholds.
    for (final label in [
      'Within budget (Safe)',
      'Approaching budget (Warning)',
      'Over budget (Exceeded)',
    ]) {
      await tester.ensureVisible(find.text(label));
      expect(find.text(label), findsOneWidget);
    }
    expect(
      find.text(
        'Warning starts at 80% of the budget. Over budget means above 100%.',
      ),
      findsOneWidget,
    );

    // The year can be stepped back, and the next arrow then comes back.
    await tester.ensureVisible(find.byTooltip('Previous year'));
    await tester.tap(find.byTooltip('Previous year'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('${_now.year - 1}'), findsOneWidget);
    expect(find.text('Total RM 0.00'), findsOneWidget);
  });

  testWidgets('Reports opens a month when its name on the chart is tapped', (
    tester,
  ) async {
    await _open(
      tester,
      ReportsPage(
        studentId: 'u1',
        budgetsStream: Stream.value(const <Budget>[]),
        budgetSettingsStream: Stream.value(null),
        expensesStream: Stream.value([_expense('a', 'Lunch', 12, 0)]),
      ),
    );
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct',
      'Nov', 'Dec', //
    ];

    await tester.tap(find.text('Weekly'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('This week'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Spending by month'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(names[_now.month - 1]));
    await tester.pump();
    await tester.tap(find.text(names[_now.month - 1]));
    // The scroll animation starts on the frame after the tap.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    // Back on the monthly report of the month tapped, scrolled up to it.
    expect(find.text('This month'), findsOneWidget);

    if (_now.month >= 3) {
      await tester.scrollUntilVisible(
        find.text('Spending by month'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Jan'));
      await tester.pump();
      await tester.tap(find.text('Jan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('${_now.month - 1} months ago'), findsOneWidget);
    }
  });

  testWidgets('Add Expense previews the total as it is typed', (tester) async {
    await _open(
      tester,
      AddExpensePage(
        studentId: 'u1',
        clock: () => DateTime(2026, 11, 19, 3, 54),
        categoryLoader: () async => Category.defaultCategories,
      ),
    );

    expect(find.text('Your item'), findsOneWidget);

    // Two scan cards make the header tall, so the screen is made taller to
    // keep the quantity buttons in view.
    tester.view.physicalSize = const Size(1080, 3400);
    await tester.pump();

    await tester.enterText(find.byType(TextFormField).first, 'Nasi lemak');
    await tester.enterText(find.byType(TextFormField).at(1), '8.50');
    await tester.tap(find.byTooltip('Increase quantity'));
    await tester.pumpAndSettle();

    expect(find.text('Nasi lemak'), findsWidgets);
    expect(find.text('RM 17.00'), findsOneWidget);
    expect(find.text('RM 8.50 × 2'), findsOneWidget);
  });

  testWidgets('Notifications separate new alerts and can show only unread', (
    tester,
  ) async {
    AppNotification alert(String id, NotificationStatus status) =>
        AppNotification(
          notificationId: id,
          studentId: 'u1',
          title: 'Budget Warning $id',
          message: 'You have used 92% of your monthly budget.',
          type: NotificationType.warning,
          status: status,
          budgetId: 'b',
          budgetPeriodStart: _now,
          createdAt: _now,
        );

    await _open(
      tester,
      NotificationsPage(
        studentId: 'u1',
        notificationsStream: Stream.value([
          alert('A', NotificationStatus.unread),
          alert('B', NotificationStatus.read),
        ]),
      ),
    );

    expect(find.text('1 unread alert'), findsOneWidget);

    const names = [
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
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Budget Warning B'),
      200,
      scrollable: scrollable,
    );
    await tester.pump();
    // Both alerts were raised this month, so they sit under one month heading.
    expect(
      find.text('${names[_now.month - 1].toUpperCase()} ${_now.year}'),
      findsOneWidget,
    );
    expect(find.text('Budget Warning B'), findsOneWidget);

    await tester.ensureVisible(find.text('Unread  1'));
    await tester.pump();
    await tester.tap(find.text('Unread  1'));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Budget Warning A'), findsOneWidget);
    expect(find.text('Budget Warning B'), findsNothing);
  });

  testWidgets('Check Purchase Budget gives the verdict and lists the items', (
    tester,
  ) async {
    ShoppingListItem item(String id, String name, double price) =>
        ShoppingListItem(
          itemId: id,
          itemName: name,
          price: price,
          quantity: 1,
          inputMethod: ShoppingItemInputMethod.manual,
          createdAt: _now,
        );

    await _open(
      tester,
      ShoppingListScreen(
        studentId: 'u1',
        budgetsStream: Stream.value([_monthly()]),
        budgetSettingsStream: Stream.value(
          BudgetSettings(activeBudgetId: 'm', updatedAt: _now),
        ),
        expensesStream: Stream.value([_expense('a', 'Lunch', 300, 0)]),
        itemsStream: Stream.value([
          item('x', 'Rice 5kg', 150),
          item('y', 'Cooking oil', 20),
        ]),
      ),
    );

    // RM 300 spent + RM 170 planned of RM 500 is 94%: a warning.
    expect(find.text('94%'), findsOneWidget);
    expect(find.text('Approaching the limit'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cooking oil'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Rice 5kg'), findsOneWidget);
    expect(find.text('2 items  ·  RM 170.00'), findsOneWidget);
  });

  testWidgets('Scan Receipt reviews the items read from the photo', (
    tester,
  ) async {
    await _open(
      tester,
      ReceiptScanPage(
        studentId: 'u1',
        ocrService: _FakeOcr(),
        imagePicker: _FakePicker(),
      ),
    );

    expect(find.text('Scan your receipt'), findsOneWidget);

    await tester.tap(find.text('Upload from Gallery'));
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(find.text('2 items read'), findsOneWidget);
    expect(find.text('RM 21.90'), findsWidgets);
    expect(find.text('Matches Total Paid'), findsOneWidget);
    expect(find.text('Save Expenses'), findsOneWidget);
    expect(find.text('Milo 3in1'), findsOneWidget);
  });

  testWidgets('Expense details shows the total and offers edit and delete', (
    tester,
  ) async {
    var edits = 0;
    var deletes = 0;
    await _open(
      tester,
      ExpenseDetailPage(
        expense: _expense('a', 'Gardenia bread', 4.5, 0),
        onEdit: () => edits++,
        onDelete: () => deletes++,
      ),
    );

    expect(find.text('Gardenia bread'), findsOneWidget);
    expect(find.text('RM 4.50'), findsWidgets);

    await tester.tap(find.text('Edit expense'));
    await tester.tap(find.text('Delete'));
    await tester.pump();

    expect(edits, 1);
    expect(deletes, 1);
  });
}
