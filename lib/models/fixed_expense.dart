import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

/// How often a fixed expense is paid.
enum FixedFrequency {
  weekly,
  monthly;

  String get storageValue => name;

  String get label => switch (this) {
    FixedFrequency.weekly => 'Weekly',
    FixedFrequency.monthly => 'Monthly',
  };

  static FixedFrequency fromStorageValue(Object? value) {
    return value?.toString() == FixedFrequency.weekly.storageValue
        ? FixedFrequency.weekly
        : FixedFrequency.monthly;
  }
}

/// A commitment that is paid again and again for a fixed amount, such as rent,
/// a phone bill or an instalment. From [startDate] until [endDate] the app
/// records it as an expense on every due date (see `FixedExpenseService`).
/// A commitment with no [endDate] goes on until the student stops it.
///
/// All dates are whole days: a fixed expense has no time of day.
class FixedExpense {
  const FixedExpense({
    required this.id,
    required this.studentId,
    required this.name,
    required this.categoryId,
    required this.categoryName,
    required this.amount,
    required this.frequency,
    required this.startDate,
    required this.createdAt,
    required this.updatedAt,
    this.endDate,
    this.recordedThrough,
  });

  final String id;
  final String studentId;
  final String name;
  final String categoryId;
  final String categoryName;

  /// What is paid on every due date, in RM.
  final double amount;
  final FixedFrequency frequency;

  /// The first due date.
  final DateTime startDate;

  /// No payment is due after this day. The day itself is included. Null means
  /// there is no end: a lifelong commitment, or one the student cannot say
  /// the end of.
  final DateTime? endDate;

  bool get hasEnd => endDate != null;

  /// The last due date already recorded as an expense, or null before the
  /// first one. It is what stops a due date from being recorded twice, and
  /// what keeps a payment the student deleted from coming back.
  final DateTime? recordedThrough;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// A safety limit, about 96 years of weekly payments.
  static const int _maxPayments = 5000;

  /// The due date of payment number [index], counting from 0 at [startDate].
  ///
  /// Weekly payments fall every 7 days. Monthly payments fall on the same day
  /// of every month; a month too short for it (the 31st in April) uses its
  /// last day instead.
  DateTime dueDate(int index) {
    if (frequency == FixedFrequency.weekly) {
      return DateTime(
        startDate.year,
        startDate.month,
        startDate.day + 7 * index,
      );
    }

    final monthIndex = startDate.month - 1 + index;
    final year = startDate.year + monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, math.min(startDate.day, lastDay));
  }

  /// The due dates from [from] to [to], both included, never after
  /// [endDate] when there is one.
  List<DateTime> dueDatesBetween(DateTime from, DateTime to) {
    final first = _dateOnly(from);
    final end = endDate;
    final last = end == null
        ? _dateOnly(to)
        : _earlier(_dateOnly(to), _dateOnly(end));
    final dates = <DateTime>[];

    for (var index = 0; index < _maxPayments; index++) {
      final due = dueDate(index);
      if (due.isAfter(last)) break;
      if (!due.isBefore(first)) dates.add(due);
    }
    return dates;
  }

  /// The next [count] due dates that are neither recorded nor covered by a
  /// payment made ahead, in order, never after [endDate]. Fewer come back when
  /// the commitment ends first.
  List<DateTime> openDues(int count) {
    final recorded = recordedThrough;
    final end = endDate == null ? null : _dateOnly(endDate!);
    final dues = <DateTime>[];
    for (var index = 0; index < _maxPayments && dues.length < count; index++) {
      final due = dueDate(index);
      if (end != null && due.isAfter(end)) break;
      if (recorded != null && !due.isAfter(recorded)) continue;
      dues.add(due);
    }
    return dues;
  }

  /// The due date before [due], or the day one period earlier when [due] is
  /// the first. A payment made after this day and up to [due] is the payment
  /// for [due].
  DateTime dueBefore(DateTime due) {
    final day = _dateOnly(due);
    for (var index = 0; index < _maxPayments; index++) {
      final candidate = dueDate(index);
      if (candidate.isBefore(day)) continue;
      if (index > 0) return dueDate(index - 1);
      break;
    }
    if (frequency == FixedFrequency.weekly) {
      return DateTime(day.year, day.month, day.day - 7);
    }
    final lastDay = DateTime(day.year, day.month, 0).day;
    return DateTime(day.year, day.month - 1, math.min(day.day, lastDay));
  }

  /// How many payments fall between [from] and [to], both included.
  int dueCountBetween(DateTime from, DateTime to) =>
      dueDatesBetween(from, to).length;

  /// The first due date on or after [day], or null when none is left.
  DateTime? nextDueOnOrAfter(DateTime day) {
    final from = _dateOnly(day);
    final lastDay = endDate;
    final end = lastDay == null ? null : _dateOnly(lastDay);

    for (var index = 0; index < _maxPayments; index++) {
      final due = dueDate(index);
      if (end != null && due.isAfter(end)) return null;
      if (!due.isBefore(from)) return due;
    }
    return null;
  }

  /// True once the last due date has passed. One with no end never finishes.
  bool isFinishedOn(DateTime day) {
    final end = endDate;
    return end != null && _dateOnly(day).isAfter(_dateOnly(end));
  }

  factory FixedExpense.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};
    final recorded = data['recordedThrough'];
    final end = data['endDate'];

    return FixedExpense(
      id: document.id,
      studentId: data['studentId']?.toString() ?? '',
      name: data['name']?.toString() ?? 'Unnamed commitment',
      categoryId: data['categoryId']?.toString() ?? '',
      categoryName:
          (data['categoryNameSnapshot'] ?? data['categoryName'])?.toString() ??
          'Uncategorized',
      amount: _asDouble(data['amount']),
      frequency: FixedFrequency.fromStorageValue(data['frequency']),
      startDate: _dateOnly(_asDate(data['startDate'])),
      endDate: end == null ? null : _dateOnly(_asDate(end)),
      recordedThrough: recorded == null ? null : _dateOnly(_asDate(recorded)),
      createdAt: _asDate(data['createdAt']),
      updatedAt: _asDate(data['updatedAt']),
    );
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime _earlier(DateTime first, DateTime second) =>
      first.isBefore(second) ? first : second;

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime _asDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value.toLocal();
    if (value is String) {
      return DateTime.tryParse(value)?.toLocal() ?? DateTime(1970);
    }
    return DateTime(1970);
  }
}
