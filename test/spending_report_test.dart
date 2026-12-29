import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/services/budget_summary.dart';
import 'package:personal_shopping_tracker/services/report_export_service.dart';
import 'package:personal_shopping_tracker/services/spending_report.dart';
import 'package:personal_shopping_tracker/utils/expense_format.dart';

void main() {
  final week = BudgetRange.forPeriod(
    BudgetPeriod.weekly,
    DateTime(2026, 11, 18),
  );
  final expenses = <Expense>[
    _expense('Nasi Lemak', 'Food & Beverages', 6.5, DateTime(2026, 11, 16, 8)),
    _expense(
      'Teh Ais',
      'Food & Beverages',
      3.5,
      DateTime(2026, 11, 18, 20, 36),
    ),
    _expense(
      'Notebook A4',
      'Education',
      12.9,
      DateTime(2026, 11, 18),
      hasTime: false,
    ),
    // Previous week, must be ignored.
    _expense('Bus ticket', 'Transportation', 3, DateTime(2026, 11, 15, 9)),
  ];

  group('SpendingReport', () {
    final report = SpendingReport.build(
      period: BudgetPeriod.weekly,
      range: week,
      allExpenses: expenses,
      budgetAmount: 100,
    );

    test('summarises only the selected period', () {
      expect(report.numberOfExpenses, 3);
      expect(report.total, closeTo(22.9, 0.0001));
      expect(report.averagePerExpense, closeTo(22.9 / 3, 0.0001));
      expect(report.highestCategory!.categoryName, 'Education');
      expect(report.categoryTotals.map((c) => c.categoryName), [
        'Education',
        'Food & Beverages',
      ]);
    });

    test('a weekly report has one bucket per day', () {
      expect(report.buckets.map((b) => b.label), [
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ]);
      expect(report.buckets[0].total, 6.5);
      expect(report.buckets[2].total, closeTo(16.4, 0.0001));
    });

    test('a monthly report has seven-day buckets from the 1st', () {
      final monthly = SpendingReport.build(
        period: BudgetPeriod.monthly,
        range: BudgetRange.forPeriod(
          BudgetPeriod.monthly,
          DateTime(2026, 11, 1),
        ),
        allExpenses: expenses,
      );
      expect(monthly.buckets.map((b) => b.label), [
        'W1',
        'W2',
        'W3',
        'W4',
        'W5',
      ]);
      expect(monthly.buckets.last.start, DateTime(2026, 11, 29));
      expect(monthly.buckets.last.end, DateTime(2026, 11, 30));
      // W3 is 15 to 21 November: 3.00 + 6.50 + 3.50 + 12.90.
      expect(monthly.buckets[2].start, DateTime(2026, 11, 15));
      expect(monthly.buckets[2].total, closeTo(25.9, 0.0001));
      expect(monthly.buckets[1].total, 0);
    });
  });

  group('expense time display', () {
    test('a missing time is never shown as 00:00', () {
      final untimed = expenses[2];
      expect(formatExpenseTime(untimed), timeNotRecordedLabel);
      expect(formatExpenseDateTime(untimed), '18/11/2026 - Time not recorded');
    });

    test('an evening time is shown on the 12-hour clock', () {
      expect(formatExpenseDateTime(expenses[1]), '18/11/2026 at 8:36 PM');
    });
  });

  group('report export', () {
    final report = SpendingReport.build(
      period: BudgetPeriod.weekly,
      range: week,
      allExpenses: expenses,
      budgetAmount: 100,
    );
    const service = ReportExportService();

    test('PDF is a valid PDF document', () async {
      final bytes = await service.buildPdf(report);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    test('Excel workbook holds the summary, expenses and categories', () {
      final workbook = Excel.decodeBytes(service.buildExcel(report));
      expect(
        workbook.tables.keys,
        containsAll(<String>['Summary', 'Expenses', 'Categories']),
      );

      final rows = workbook.tables['Expenses']!.rows;
      // Header, three expenses and the total row.
      expect(rows, hasLength(5));
      final texts = rows
          .expand((row) => row)
          .map((cell) => cell?.value?.toString() ?? '')
          .toList();
      expect(texts, contains('Time not recorded'));
      expect(texts, contains('8:36 PM'));
      expect(workbook.tables['Categories']!.rows, hasLength(3));
    });

    test('file names identify the period and format', () {
      expect(
        ReportExportService.fileNameFor(report, ReportExportFormat.excel),
        'spending-report-weekly-2026-11-16.xlsx',
      );
    });

    test('an empty period cannot be exported', () async {
      final empty = SpendingReport.build(
        period: BudgetPeriod.weekly,
        range: week,
        allExpenses: const <Expense>[],
      );
      await expectLater(
        service.exportAndShare(empty, ReportExportFormat.pdf),
        throwsA(isA<ReportExportException>()),
      );
    });

    group('monthlyBuckets', () {
      Budget monthly(double amount, DateTime start) => Budget(
        id: 'b${start.month}',
        studentId: 'student',
        amount: amount,
        period: BudgetPeriod.monthly,
        startDate: start,
        endDate: DateTime(start.year, start.month + 1, 0),
        createdAt: start,
        updatedAt: start,
      );

      test('has one bar per month, January to December', () {
        final buckets = monthlyBuckets(
          year: 2026,
          expenses: [
            _expense('a', 'Food', 10, DateTime(2026, 10, 31, 23, 50)),
            _expense('b', 'Food', 5, DateTime(2026, 11, 1, 0, 10)),
            _expense('c', 'Food', 7.5, DateTime(2026, 11, 20)),
            _expense('d', 'Food', 4, DateTime(2025, 12, 3)),
          ],
        );
        expect(buckets, hasLength(12));
        expect(buckets.first.label, 'Jan');
        expect(buckets.last.label, 'Dec');
        expect(buckets[9].total, 10);
        expect(buckets[10].total, 12.5);
        // Another year's expense is left out.
        expect(buckets[11].total, 0);
        expect(buckets[10].start, DateTime(2026, 11));
        expect(buckets[10].end, DateTime(2026, 11, 30));
      });

      test('marks the months that went over their monthly budget', () {
        final buckets = monthlyBuckets(
          year: 2026,
          expenses: [
            _expense('a', 'Food', 120, DateTime(2026, 10, 5)),
            _expense('b', 'Food', 80, DateTime(2026, 11, 5)),
          ],
          budgets: [
            monthly(100, DateTime(2026, 10)),
            monthly(100, DateTime(2026, 11)),
          ],
        );
        expect(buckets[9].budgetAmount, 100);
        expect(buckets[9].isOverBudget, isTrue);
        expect(buckets[10].isOverBudget, isFalse);
        // No budget that month, so it can never be over.
        expect(buckets[8].budgetAmount, isNull);
        expect(buckets[8].isOverBudget, isFalse);
        expect(buckets[8].status, isNull);
      });

      test('a month gets the same status as the dashboard would give it', () {
        final buckets = monthlyBuckets(
          year: 2026,
          expenses: [
            _expense('a', 'Food', 50, DateTime(2026, 9, 5)),
            _expense('b', 'Food', 85, DateTime(2026, 10, 5)),
            _expense('c', 'Food', 100, DateTime(2026, 11, 5)),
            _expense('d', 'Food', 100.01, DateTime(2026, 12, 5)),
          ],
          budgets: [
            for (var m = 9; m <= 12; m++) monthly(100, DateTime(2026, m)),
          ],
        );
        expect(buckets[8].status, SpendingStatus.safe);
        expect(buckets[9].status, SpendingStatus.warning);
        // Exactly the budget is still Warning, only above it is Exceeded.
        expect(buckets[10].status, SpendingStatus.warning);
        expect(buckets[11].status, SpendingStatus.exceeded);
        expect(spendingStatusBudgetLabel(SpendingStatus.safe), 'Within budget');
        expect(
          spendingStatusBudgetLabel(SpendingStatus.warning),
          'Approaching budget',
        );
        expect(
          spendingStatusBudgetLabel(SpendingStatus.exceeded),
          'Over budget',
        );
      });
    });
  });
}

Expense _expense(
  String name,
  String category,
  double price,
  DateTime date, {
  bool hasTime = true,
}) {
  return Expense(
    id: name,
    studentId: 'student',
    itemName: name,
    price: price,
    quantity: 1,
    categoryId: category,
    categoryName: category,
    dateTime: date,
    hasTime: hasTime,
    source: ExpenseSource.manual,
    note: '',
    createdAt: date,
    updatedAt: date,
  );
}
