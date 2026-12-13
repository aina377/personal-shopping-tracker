import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../utils/expense_format.dart';
import 'spending_report.dart';

enum ReportExportFormat {
  pdf('PDF', 'pdf', 'application/pdf'),
  excel(
    'Excel',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );

  const ReportExportFormat(this.label, this.extension, this.mimeType);

  final String label;
  final String extension;
  final String mimeType;
}

/// Thrown when there is nothing to export or the file could not be written.
class ReportExportException implements Exception {
  const ReportExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Exports a [SpendingReport] (UCD024) as a PDF or an Excel .xlsx file and
/// hands it to the platform share sheet, where the student can save it to
/// Files or Drive, or send it.
///
/// The file contains the summary of the selected period, the category totals
/// and every expense (date, time or "Time not recorded", item, category,
/// price, quantity and line total). It is written to the app's temporary
/// folder only; nothing is uploaded by the app.
class ReportExportService {
  const ReportExportService();

  Future<void> exportAndShare(
    SpendingReport report,
    ReportExportFormat format,
  ) async {
    if (report.isEmpty) {
      throw const ReportExportException(
        'No spending is recorded for this period, so there is nothing to export.',
      );
    }

    final Uint8List bytes;
    try {
      bytes = switch (format) {
        ReportExportFormat.pdf => await buildPdf(report),
        ReportExportFormat.excel => buildExcel(report),
      };
    } catch (_) {
      throw const ReportExportException(
        'Unable to create the report file. Please try again.',
      );
    }

    final File file;
    try {
      final directory = await getTemporaryDirectory();
      file = File(
        '${directory.path}${Platform.pathSeparator}'
        '${fileNameFor(report, format)}',
      );
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      throw const ReportExportException(
        'Unable to save the report file on this device.',
      );
    }

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: format.mimeType)],
        subject: titleFor(report),
        text: titleFor(report),
      ),
    );
  }

  /// For example "spending-report-weekly-2026-11-16.pdf".
  static String fileNameFor(SpendingReport report, ReportExportFormat format) {
    final start = report.range.start;
    final date =
        '${start.year}-${start.month.toString().padLeft(2, '0')}-'
        '${start.day.toString().padLeft(2, '0')}';
    return 'spending-report-${report.period.label.toLowerCase()}-$date.'
        '${format.extension}';
  }

  static String titleFor(SpendingReport report) {
    return '${report.period.label} spending report '
        '(${_rangeLabel(report)})';
  }

  static String _rangeLabel(SpendingReport report) {
    return '${formatExpenseDate(report.range.start)} - '
        '${formatExpenseDate(report.range.end)}';
  }

  /// Summary rows shared by both formats.
  static List<List<String>> summaryRows(SpendingReport report) {
    final highest = report.highestCategory;
    final budget = report.budgetAmount;
    final adjustment = _adjustmentOf(report);
    return <List<String>>[
      ['Period', '${report.period.label} (${_rangeLabel(report)})'],
      if (adjustment != 0) ...[
        ['Price before discounts', _ringgit(report.total - adjustment)],
        ['Discounts, vouchers and fees', _signedRinggit(adjustment)],
      ],
      ['Total spent', _ringgit(report.total)],
      ['Number of expenses', '${report.numberOfExpenses}'],
      ['Average per expense', _ringgit(report.averagePerExpense)],
      [
        'Highest category',
        highest == null
            ? '-'
            : '${highest.categoryName} (${_ringgit(highest.total)})',
      ],
      if (budget != null) ...[
        ['Budget', _ringgit(budget)],
        [
          budget - report.total >= 0 ? 'Remaining budget' : 'Over budget',
          _ringgit((budget - report.total).abs()),
        ],
      ],
    ];
  }

  static double _adjustmentOf(SpendingReport report) => _round2(
    report.expenses.fold(0.0, (sum, expense) => sum + expense.adjustment),
  );

  static String _signedRinggit(double amount) =>
      amount == 0 ? '-' : '${amount < 0 ? '-' : '+'}${_ringgit(amount.abs())}';

  // -------------------------------------------------------------------- PDF

  Future<Uint8List> buildPdf(SpendingReport report) async {
    final document = pw.Document(
      title: titleFor(report),
      author: 'Personal Shopping Tracker',
    );
    const brand = PdfColor.fromInt(0xFF4F46E5);
    const brandTint = PdfColor.fromInt(0xFFEEF0FF);

    pw.Widget heading(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
      ),
    );

    pw.Widget table(
      List<String> headers,
      List<List<String>> rows, {
      Map<int, pw.Alignment> alignments = const {},
      Map<int, pw.TableColumnWidth>? widths,
    }) {
      return pw.TableHelper.fromTextArray(
        columnWidths: widths,
        headers: headers.map(_pdfSafe).toList(),
        data: rows.map((row) => row.map(_pdfSafe).toList()).toList(),
        headerStyle: pw.TextStyle(
          color: PdfColors.white,
          fontWeight: pw.FontWeight.bold,
          fontSize: 9,
        ),
        headerDecoration: const pw.BoxDecoration(color: brand),
        cellStyle: const pw.TextStyle(fontSize: 9),
        oddRowDecoration: const pw.BoxDecoration(color: brandTint),
        cellAlignments: alignments,
        border: null,
      );
    }

    // The discount column is only printed when a receipt had one.
    final adjusted = report.expenses.any((expense) => expense.adjustment != 0);
    // Relative widths, so a date or "Qty" is never broken over two lines.
    final columns = <double>[
      1.6,
      1.3,
      2.8,
      1.4,
      1.25,
      0.65,
      if (adjusted) 1.3,
      1.3,
    ];

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: brand, width: 2)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Personal Shopping Tracker',
                style: pw.TextStyle(
                  color: brand,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.SizedBox(height: 8),
          pw.Text(
            _pdfSafe(titleFor(report)),
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            'Generated on ${formatExpenseDate(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          heading('Summary'),
          table(const ['Item', 'Value'], summaryRows(report)),
          heading('Spending by category'),
          table(
            const ['Category', 'Expenses', 'Total', 'Share'],
            [
              for (final category in report.categoryTotals)
                [
                  category.categoryName,
                  '${category.count}',
                  _ringgit(category.total),
                  '${category.percentOf(report.total).toStringAsFixed(1)}%',
                ],
            ],
            alignments: const {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
          heading('Expenses'),
          table(
            [
              'Date',
              'Time',
              'Item',
              'Category',
              'Price',
              'Qty',
              if (adjusted) 'Discount',
              'Total',
            ],
            [
              for (final expense in report.expenses)
                [
                  formatExpenseDate(expense.dateTime),
                  formatExpenseTime(expense),
                  expense.itemName,
                  expense.categoryName,
                  _ringgit(expense.price),
                  '${expense.quantity}',
                  if (adjusted) _signedRinggit(expense.adjustment),
                  _ringgit(expense.totalAmount),
                ],
            ],
            alignments: {
              for (var column = 4; column < columns.length; column++)
                column: pw.Alignment.centerRight,
            },
            widths: {
              for (var column = 0; column < columns.length; column++)
                column: pw.FlexColumnWidth(columns[column]),
            },
          ),
        ],
      ),
    );

    return document.save();
  }

  /// The built-in PDF font covers Latin-1 only, so any other character (for
  /// example an emoji in an item name) is replaced instead of breaking the
  /// export.
  static String _pdfSafe(String text) {
    return String.fromCharCodes(
      text.runes.map((rune) => rune <= 0xFF ? rune : 0x3F),
    );
  }

  // ------------------------------------------------------------------ Excel

  Uint8List buildExcel(SpendingReport report) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Summary');

    final bold = CellStyle(bold: true);

    void header(Sheet sheet, List<String> titles) {
      sheet.appendRow(titles.map(TextCellValue.new).toList());
      final row = sheet.maxRows - 1;
      for (var column = 0; column < titles.length; column++) {
        sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: column,
                    rowIndex: row,
                  ),
                )
                .cellStyle =
            bold;
      }
    }

    // Summary.
    final summary = excel['Summary'];
    header(summary, const ['Item', 'Value']);
    for (final row in summaryRows(report)) {
      summary.appendRow(row.map(TextCellValue.new).toList());
    }
    summary.setColumnWidth(0, 24);
    summary.setColumnWidth(1, 44);

    // Expenses, with numbers stored as numbers so they can be summed.
    final expenses = excel['Expenses'];
    header(expenses, const [
      'Date',
      'Time',
      'Item',
      'Category',
      'Price (RM)',
      'Quantity',
      'Total (RM)',
      'Discount/fee (RM)',
    ]);
    for (final expense in report.expenses) {
      expenses.appendRow(<CellValue?>[
        TextCellValue(formatExpenseDate(expense.dateTime)),
        TextCellValue(formatExpenseTime(expense)),
        TextCellValue(expense.itemName),
        TextCellValue(expense.categoryName),
        DoubleCellValue(_round2(expense.price)),
        IntCellValue(expense.quantity),
        DoubleCellValue(_round2(expense.totalAmount)),
        DoubleCellValue(_round2(expense.adjustment)),
      ]);
    }
    expenses.appendRow(<CellValue?>[
      TextCellValue('Total'),
      null,
      null,
      null,
      null,
      null,
      DoubleCellValue(_round2(report.total)),
      DoubleCellValue(_adjustmentOf(report)),
    ]);
    const widths = <double>[12, 18, 30, 22, 12, 10, 12, 18];
    for (var column = 0; column < widths.length; column++) {
      expenses.setColumnWidth(column, widths[column]);
    }

    // Category totals.
    final categories = excel['Categories'];
    header(categories, const [
      'Category',
      'Expenses',
      'Total (RM)',
      'Share (%)',
    ]);
    for (final category in report.categoryTotals) {
      categories.appendRow(<CellValue?>[
        TextCellValue(category.categoryName),
        IntCellValue(category.count),
        DoubleCellValue(_round2(category.total)),
        DoubleCellValue(
          double.parse(category.percentOf(report.total).toStringAsFixed(1)),
        ),
      ]);
    }
    categories.setColumnWidth(0, 26);
    categories.setColumnWidth(2, 14);

    excel.setDefaultSheet('Summary');
    final bytes = excel.encode();
    if (bytes == null) {
      throw const ReportExportException('Unable to create the Excel file.');
    }
    return Uint8List.fromList(bytes);
  }

  static double _round2(double value) => double.parse(value.toStringAsFixed(2));

  static String _ringgit(double amount) => 'RM ${amount.toStringAsFixed(2)}';
}
