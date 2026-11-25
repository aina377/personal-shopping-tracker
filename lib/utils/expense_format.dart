/// Date and time formatting shared by the expense screens, the reports and
/// the report export. Kept free of Flutter so it can be unit tested and used
/// from services.
library;

import '../models/expense.dart';

String formatExpenseDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}

/// Shown instead of a time when none was recorded, never "00:00".
const String timeNotRecordedLabel = 'Time not recorded';

/// 12-hour clock with AM/PM, for example "7:23 PM". Every screen, the reports
/// and the exported files use this one format so a time reads the same
/// everywhere. Midnight is "12:00 AM" and noon is "12:00 PM".
String formatClock12(int hour, int minute) {
  final period = hour >= 12 ? 'PM' : 'AM';
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$hour12:${minute.toString().padLeft(2, '0')} $period';
}

String formatClockTime(DateTime date) => formatClock12(date.hour, date.minute);

/// The expense time, or [timeNotRecordedLabel] when no time was recorded.
String formatExpenseTime(Expense expense) {
  return expense.hasTime
      ? formatClockTime(expense.dateTime)
      : timeNotRecordedLabel;
}

/// "18/11/2026 at 8:36 PM", or "18/11/2026 - Time not recorded".
String formatExpenseDateTime(Expense expense) {
  final date = formatExpenseDate(expense.dateTime);
  return expense.hasTime
      ? '$date at ${formatClockTime(expense.dateTime)}'
      : '$date - $timeNotRecordedLabel';
}
