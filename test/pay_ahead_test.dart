import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/fixed_expense_form.dart';
import 'package:personal_shopping_tracker/models/app_category.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/fixed_expense.dart';
import 'package:personal_shopping_tracker/services/duplicate_guard.dart';
import 'package:personal_shopping_tracker/widgets/pay_ahead_sheet.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

FixedExpense _fixed({
  String id = 'f1',
  String name = 'Honor 50',
  double amount = 63.11,
  FixedFrequency frequency = FixedFrequency.monthly,
  required DateTime start,
  DateTime? end,
  DateTime? recordedThrough,
}) {
  return FixedExpense(
    id: id,
    studentId: 'u1',
    name: name,
    categoryId: 'shopping',
    categoryName: 'Shopping',
    amount: amount,
    frequency: frequency,
    startDate: start,
    endDate: end,
    recordedThrough: recordedThrough,
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 1),
  );
}

Expense _expense({
  String id = 'e1',
  String name = 'Honor 50',
  double price = 63.11,
  String categoryId = 'shopping',
  String categoryName = 'Shopping',
  required DateTime day,
  ExpenseSource source = ExpenseSource.manual,
  String? fixedId,
}) {
  return Expense(
    id: id,
    studentId: 'u1',
    itemName: name,
    price: price,
    quantity: 1,
    categoryId: categoryId,
    categoryName: categoryName,
    dateTime: day,
    hasTime: false,
    source: source,
    note: '',
    createdAt: day,
    updatedAt: day,
    fixedExpenseId: fixedId,
    fixedFrequency: fixedId == null ? null : FixedFrequency.monthly,
  );
}

void main() {
  group('open dues and the due before', () {
    test('openDues starts at the first one not recorded', () {
      final fixed = _fixed(
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 12, 1),
        recordedThrough: DateTime(2027, 3, 1),
      );
      expect(fixed.openDues(2), [DateTime(2027, 4, 1), DateTime(2027, 5, 1)]);
    });

    test('openDues never goes past the end date', () {
      final fixed = _fixed(
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 4, 1),
        recordedThrough: DateTime(2027, 3, 1),
      );
      expect(fixed.openDues(5), [DateTime(2027, 4, 1)]);
    });

    test('a due date covered ahead is no longer open', () {
      // Paid ahead through 10 July: the next open one is 10 August.
      final fixed = _fixed(
        start: DateTime(2027, 2, 10),
        recordedThrough: DateTime(2027, 7, 10),
      );
      expect(fixed.openDues(1), [DateTime(2027, 8, 10)]);
    });

    test('dueBefore is the due date before, or a period earlier', () {
      final monthly = _fixed(start: DateTime(2027, 1, 31));
      expect(monthly.dueBefore(DateTime(2027, 3, 31)), DateTime(2027, 2, 28));
      expect(monthly.dueBefore(DateTime(2027, 1, 31)), DateTime(2026, 12, 31));
      final weekly = _fixed(
        frequency: FixedFrequency.weekly,
        start: DateTime(2027, 2, 1),
      );
      expect(weekly.dueBefore(DateTime(2027, 2, 8)), DateTime(2027, 2, 1));
      expect(weekly.dueBefore(DateTime(2027, 2, 1)), DateTime(2027, 1, 25));
    });
  });

  group('a payment made before the due date', () {
    final today = DateTime(2027, 1, 31);
    final bill = _fixed(
      name: 'Honor 50',
      start: DateTime(2027, 2, 1),
      end: DateTime(2027, 12, 1),
    );

    test('31 Jan is the payment due on 1 Feb, across the month', () {
      final match = DuplicateGuard.fixedMatchForExpense(
        name: 'Honor 50',
        categoryId: 'shopping',
        categoryName: 'Shopping',
        total: 63.11,
        day: DateTime(2027, 1, 31),
        fixedExpenses: [bill],
        expenses: const [],
        today: today,
      );
      expect(match, isNotNull);
      expect(match!.due, DateTime(2027, 2, 1));
      expect(match.payment, isNull);
      expect(match.sameAmount, isTrue);
    });

    test('26 Dec is the payment due on 10 Jan, 15 days ahead', () {
      final tiktok = _fixed(
        name: 'Cermin Mata',
        amount: 5.32,
        start: DateTime(2027, 1, 10),
        end: DateTime(2027, 3, 10),
      );
      final match = DuplicateGuard.fixedMatchForExpense(
        name: 'Cermin Mata',
        categoryId: 'shopping',
        categoryName: 'Shopping',
        total: 5.32,
        day: DateTime(2026, 12, 26),
        fixedExpenses: [tiktok],
        expenses: const [],
        today: DateTime(2026, 12, 26),
      );
      expect(match?.due, DateTime(2027, 1, 10));
    });

    test('a day in the future is not a payment made early', () {
      final match = DuplicateGuard.fixedMatchForExpense(
        name: 'Honor 50',
        categoryId: 'shopping',
        categoryName: 'Shopping',
        total: 63.11,
        day: DateTime(2027, 1, 31),
        fixedExpenses: [bill],
        expenses: const [],
        today: DateTime(2027, 1, 20),
      );
      expect(match, isNull);
    });

    test('a payment recorded early is found, not recorded again', () {
      final early = _expense(
        id: 'fx_f1_20270201',
        day: DateTime(2027, 1, 31),
        source: ExpenseSource.fixed,
        fixedId: 'f1',
      );
      final covered = _fixed(
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 12, 1),
        recordedThrough: DateTime(2027, 2, 1),
      );
      final match = DuplicateGuard.fixedMatchForExpense(
        name: 'Honor 50',
        categoryId: 'shopping',
        categoryName: 'Shopping',
        total: 63.11,
        day: DateTime(2027, 1, 31),
        fixedExpenses: [covered],
        expenses: [early],
        today: DateTime(2027, 2, 3),
      );
      expect(match?.payment, same(early));
    });

    test('earlyPaymentFor finds the expense paid before the due date', () {
      final paid = _expense(day: DateTime(2027, 1, 31));
      final found = DuplicateGuard.earlyPaymentFor(
        fixed: bill,
        due: DateTime(2027, 2, 1),
        expenses: [paid],
        today: DateTime(2027, 2, 1),
      );
      expect(found, same(paid));
    });

    test('a bill that changes every month matches on name and category', () {
      final tnb = _fixed(
        name: 'TNB bill',
        amount: 80,
        start: DateTime(2027, 2, 10),
      );
      final paid = _expense(
        name: 'TNB bill',
        price: 93.50,
        day: DateTime(2027, 2, 6),
      );
      expect(
        DuplicateGuard.earlyPaymentFor(
          fixed: tnb,
          due: DateTime(2027, 2, 10),
          expenses: [paid],
          today: DateTime(2027, 2, 10),
        ),
        same(paid),
      );
    });

    test('the same amount with another name and category is not matched', () {
      final other = _expense(
        name: 'Lunch',
        categoryId: 'food',
        categoryName: 'Food',
        day: DateTime(2027, 1, 31),
      );
      expect(
        DuplicateGuard.earlyPaymentFor(
          fixed: bill,
          due: DateTime(2027, 2, 1),
          expenses: [other],
          today: DateTime(2027, 2, 1),
        ),
        isNull,
      );
    });

    test('an expense already tied to a fixed expense is not matched', () {
      final linked = _expense(
        day: DateTime(2027, 1, 31),
        source: ExpenseSource.fixed,
        fixedId: 'f1',
      );
      expect(
        DuplicateGuard.earlyPaymentFor(
          fixed: bill,
          due: DateTime(2027, 2, 1),
          expenses: [linked],
          today: DateTime(2027, 2, 1),
        ),
        isNull,
      );
    });

    test('an expense before the due date before it is not matched', () {
      // The payment due on 1 Mar covers 2 Feb to 1 Mar, not January.
      final january = _expense(day: DateTime(2027, 1, 20));
      expect(
        DuplicateGuard.earlyPaymentFor(
          fixed: bill,
          due: DateTime(2027, 3, 1),
          expenses: [january],
          today: DateTime(2027, 3, 1),
        ),
        isNull,
      );
    });
  });

  group('the "I already paid" sheet', () {
    Future<void> openSheet(
      WidgetTester tester, {
      required FixedExpense fixed,
      required Future<void> Function(int, DateTime, double) onPay,
    }) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => AppPaletteScope(child: child!),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPayAheadSheet(
                  context,
                  fixed: fixed,
                  today: DateTime(2027, 2, 3),
                  onPay: onPay,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    final rent = _fixed(
      name: 'Course fee',
      amount: 30,
      start: DateTime(2027, 2, 10),
      end: DateTime(2027, 12, 10),
    );

    testWidgets('one payment is recorded on the day paid', (tester) async {
      int? count;
      DateTime? paidOn;
      double? amount;
      await openSheet(
        tester,
        fixed: rent,
        onPay: (c, d, a) async {
          count = c;
          paidOn = d;
          amount = a;
        },
      );

      expect(find.text('I already paid'), findsOneWidget);
      expect(find.textContaining('covers the payment due on'), findsOneWidget);

      await tester.tap(find.text('Record payment'));
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(count, 1);
      expect(paidOn, DateTime(2027, 2, 3));
      expect(amount, 30.0);
    });

    testWidgets('six payments at once are one expense', (tester) async {
      int? count;
      await openSheet(tester, fixed: rent, onPay: (c, d, a) async => count = c);

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byTooltip('More payments'));
        await tester.pump();
      }
      expect(find.text('6'), findsOneWidget);
      expect(find.textContaining('one expense of RM 180.00'), findsOneWidget);

      await tester.tap(find.text('Record payment'));
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(count, 6);
    });

    testWidgets('a bill of another amount is recorded at that amount', (
      tester,
    ) async {
      double? amount;
      await openSheet(
        tester,
        fixed: rent,
        onPay: (c, d, a) async => amount = a,
      );

      await tester.enterText(find.byType(TextField), '93.50');
      await tester.pump();
      await tester.tap(find.text('Record payment'));
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(amount, 93.5);
    });

    testWidgets('nothing is offered when every payment is recorded', (
      tester,
    ) async {
      final finished = _fixed(
        start: DateTime(2026, 11, 1),
        end: DateTime(2027, 1, 1),
        recordedThrough: DateTime(2027, 1, 1),
      );
      await openSheet(tester, fixed: finished, onPay: (c, d, a) async {});
      expect(find.text('Nothing left to pay ahead'), findsOneWidget);
    });
  });

  group('the form for a fixed expense that exists', () {
    Future<void> openForm(WidgetTester tester, FixedExpense fixed) async {
      tester.view.physicalSize = const Size(1080, 3400);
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
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => FixedExpenseForm(
            studentId: 'u1',
            existing: fixed,
            clock: () => DateTime(2027, 2, 3, 9),
            categoryLoader: () async => Category.defaultCategories,
          ),
        ),
      );
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    testWidgets('a running one offers "I already paid"', (tester) async {
      await openForm(
        tester,
        _fixed(start: DateTime(2027, 2, 10), end: DateTime(2027, 12, 10)),
      );
      await tester.ensureVisible(find.text('I already paid'));
      expect(find.text('Paid before the due date?'), findsOneWidget);
      expect(find.text('I already paid'), findsOneWidget);
    });

    testWidgets('a finished one does not', (tester) async {
      await openForm(
        tester,
        _fixed(start: DateTime(2026, 1, 10), end: DateTime(2026, 6, 10)),
      );
      expect(find.text('Paid before the due date?'), findsNothing);
    });
  });
}
