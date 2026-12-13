import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/budget.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/services/report_export_service.dart';
import 'package:personal_shopping_tracker/services/spending_report.dart';

// A Shopee order with a RM 10.00 shop voucher: the items are RM 119.44 and the
// student paid RM 109.44.
const _lines = <(String, double, int)>[
  ('NANO WHITE Fresh Clarifying Whip Foam Cleanser 100ml', 12.53, 4),
  ('LUX Magical Orchid Body Wash 900ml', 14.63, 2),
  ("L'Oreal Paris Elseve Hyaluronic Moisture Shampoo 620ml", 23.93, 1),
  ("L'Oreal Paris Elseve Hyaluron Conditioner 375ml", 16.13, 1),
];

void main() {
  final shares = Expense.shareAdjustment([
    for (final (_, price, quantity) in _lines) price * quantity,
  ], -10);
  final day = DateTime(2026, 10, 10);
  final expenses = [
    for (final (index, (name, price, quantity)) in _lines.indexed)
      Expense(
        id: '$index',
        studentId: 'u1',
        itemName: name,
        price: price,
        quantity: quantity,
        adjustment: shares[index],
        categoryId: '',
        categoryName: 'Personal Care',
        dateTime: day,
        hasTime: false,
        source: ExpenseSource.receipt,
        note: '',
        createdAt: day,
        updatedAt: day,
      ),
  ];
  final report = SpendingReport.build(
    period: BudgetPeriod.monthly,
    range: BudgetRange.forPeriod(BudgetPeriod.monthly, day),
    allExpenses: expenses,
  );

  test('the voucher is shared out to the sen', () {
    expect(shares.fold<double>(0, (a, b) => a + b), closeTo(-10, 0.0001));
    expect(Expense.totalOf(expenses), closeTo(109.44, 0.0001));
  });

  test('the report totals what was paid and shows the discount', () async {
    expect(report.total, closeTo(109.44, 0.0001));
    final rows = {
      for (final row in ReportExportService.summaryRows(report)) row[0]: row[1],
    };
    expect(rows['Price before discounts'], 'RM 119.44');
    expect(rows['Discounts, vouchers and fees'], '-RM 10.00');
    expect(rows['Total spent'], 'RM 109.44');

    const service = ReportExportService();
    expect(await service.buildPdf(report), isNotEmpty);
    expect(service.buildExcel(report), isNotEmpty);
  });

  test('editing the price or quantity drops the old share', () {
    final first = expenses.first;
    expect(first.adjustmentFor(first.price, first.quantity), first.adjustment);
    expect(first.adjustmentFor(first.price, 1), 0);
  });

  test('nothing is shared when there is nothing to share', () {
    expect(Expense.shareAdjustment([5, 5], 0), [0, 0]);
    expect(Expense.shareAdjustment([5], -5), [0]);
  });
}
