import '../models/budget.dart';
import '../models/expense.dart';
import '../models/fixed_expense.dart';
import '../models/shopping_list.dart';

/// A fixed expense that an expense about to be added seems to belong to.
class FixedMatch {
  const FixedMatch({
    required this.fixed,
    required this.due,
    required this.payment,
    required this.sameAmount,
  });

  final FixedExpense fixed;

  /// The due date of the fixed expense in the week or month of the new
  /// expense.
  final DateTime due;

  /// The expense the app recorded for that due date. Null while it has not
  /// fallen due yet.
  final Expense? payment;

  /// True when the new expense costs what the fixed expense says.
  final bool sameAmount;
}

/// Decides whether something the student is about to add is already in the
/// app. It only looks; the screens ask the student what to do. Everything is
/// worked out on lists already loaded, so it is easy to test.
class DuplicateGuard {
  const DuplicateGuard._();

  /// A reference number cut down to letters and digits in capitals, so
  /// "inv-0012 345" and "INV0012345" are the same number.
  static String normalizeReference(String? raw) =>
      (raw ?? '').toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// [normalizeReference] with the letters a scanner confuses with digits
  /// turned into those digits, so "CASHIERO21397951" and "CASHIER021397951"
  /// (a letter O for a zero) are the same number.
  static String _comparisonKey(String? raw) =>
      normalizeReference(raw)
          .replaceAll('O', '0')
          .replaceAll('I', '1')
          .replaceAll('L', '1');

  /// A number too short or without a digit says too little to compare.
  static bool isUsableReference(String? raw) {
    final key = normalizeReference(raw);
    return key.length >= 5 && RegExp(r'\d').hasMatch(key);
  }

  /// An expense saved from the same document: the same reference number and
  /// the same total. The total is part of the test because one document can
  /// become several expenses (one per receipt line) and because a short
  /// number can repeat between two shops.
  ///
  /// [total] is what the whole document comes to. [ignoreId] leaves out the
  /// expense being edited.
  static Expense? sameDocument({
    required String? reference,
    required double total,
    required Iterable<Expense> expenses,
    String? ignoreId,
    bool requireTotal = true,
  }) {
    if (!isUsableReference(reference)) return null;
    final key = _comparisonKey(reference);

    final sameNumber = expenses
        .where(
          (expense) =>
              expense.id != ignoreId &&
              _comparisonKey(expense.referenceNumber) == key,
        )
        .toList();
    if (sameNumber.isEmpty) return null;

    if (!requireTotal) return sameNumber.first;
    final recorded = Expense.totalOf(sameNumber);
    return (recorded - total).abs() < 0.005 ? sameNumber.first : null;
  }

  /// Every expense saved with the same reference number, newest first. An
  /// unusable number matches nothing.
  static List<Expense> sameNumber({
    required String? reference,
    required Iterable<Expense> expenses,
    String? ignoreId,
  }) {
    if (!isUsableReference(reference)) return const <Expense>[];
    final key = _comparisonKey(reference);
    return expenses
        .where(
          (expense) =>
              expense.id != ignoreId &&
              _comparisonKey(expense.referenceNumber) == key,
        )
        .toList()
      ..sort(Expense.compareNewestFirst);
  }

  /// Expenses saved from the same purchase as a scanned document, even when
  /// the earlier one came from another screen of it. One purchase shows an
  /// order number on its order screen and another on its payment screen, so
  /// every number read from the document ([references]) is compared with the
  /// number saved on each expense. Two numbers are the same when they are equal
  /// or when one of them (at least 8 characters) starts the other, as an Apple
  /// order "MXL0HFTXGH" starts the merchant reference "MXL0HFTXGHa1".
  ///
  /// This is only used for an expense that came from a scanned document: a
  /// document is one expense, so a number seen twice is the same document.
  static List<Expense> sameScannedDocument({
    required Iterable<String> references,
    required Iterable<Expense> expenses,
    String? ignoreId,
  }) {
    final wanted = [
      for (final reference in references)
        // A code read with the letter O for every 0 has no digit as printed,
        // but it has one once the scanner's confusions are undone.
        if (isUsableReference(_comparisonKey(reference)))
          _comparisonKey(reference),
    ];
    if (wanted.isEmpty) return const <Expense>[];

    bool sameKey(String first, String second) {
      if (first == second) return true;
      final shorter = first.length <= second.length ? first : second;
      final longer = identical(shorter, first) ? second : first;
      return shorter.length >= 8 && longer.startsWith(shorter);
    }

    return expenses.where((expense) {
      if (expense.id == ignoreId) return false;
      // The main number and the others read from the same document.
      return [expense.referenceNumber, ...expense.otherReferences].any((
        number,
      ) {
        if (!isUsableReference(number)) return false;
        final saved = _comparisonKey(number);
        return wanted.any((key) => sameKey(key, saved));
      });
    }).toList()..sort(Expense.compareNewestFirst);
  }

  /// What typing an expense by hand with a reference number can repeat: an
  /// expense with the same number and the same item name. The price does not
  /// matter (the first one may have been wrong), but a different item under
  /// the same number is simply another line of the same receipt, so it is let
  /// through even when it costs the same.
  static List<Expense> sameNumberByHand({
    required String? reference,
    required String name,
    required Iterable<Expense> expenses,
    String? ignoreId,
  }) {
    final wanted = _normalizeName(name);
    if (wanted.isEmpty) return const <Expense>[];
    return sameNumber(
      reference: reference,
      expenses: expenses,
      ignoreId: ignoreId,
    ).where((expense) => _normalizeName(expense.itemName) == wanted).toList();
  }

  /// True when both numbers are usable and are not the same, which means the
  /// two documents cannot be one document.
  static bool _differentNumbers(String? first, String? second) =>
      isUsableReference(first) &&
      isUsableReference(second) &&
      _comparisonKey(first) != _comparisonKey(second);

  /// The expenses of an earlier receipt that matches a receipt about to be
  /// saved even though its number could not be compared (it was unreadable
  /// or misread): bought on the same day, and at least [share] of the new
  /// lines have an expense with the same name and the same line total.
  /// An expense that has a different number of its own is another receipt.
  ///
  /// [lines] are the new receipt's (name, total) pairs. Returns an empty list
  /// when nothing matches.
  static List<Expense> sameReceiptLines({
    required List<({String name, double total})> lines,
    required DateTime day,
    required Iterable<Expense> expenses,
    double share = 0.6,
    String? reference,
  }) {
    if (lines.isEmpty) return const <Expense>[];
    final date = DateTime(day.year, day.month, day.day);
    final candidates = expenses
        .where(
          (expense) =>
              expense.source != ExpenseSource.fixed &&
              expense.purchaseDay == date &&
              !_differentNumbers(reference, expense.referenceNumber),
        )
        .toList();

    final matched = <Expense>[];
    final used = <String>{};
    var hits = 0;
    for (final line in lines) {
      final wanted = _normalizeName(line.name);
      if (wanted.isEmpty) continue;
      for (final expense in candidates) {
        if (used.contains(expense.id)) continue;
        if ((expense.totalAmount - line.total).abs() >= 0.005) continue;
        if (_normalizeName(expense.itemName) != wanted) continue;
        used.add(expense.id);
        matched.add(expense);
        hits++;
        break;
      }
    }
    return hits / lines.length >= share ? matched : const <Expense>[];
  }

  /// An earlier expense that looks like the same purchase typed twice: the
  /// same name, the same total and the same day. The category does not matter
  /// (the same purchase filed under two categories is still twice), and
  /// neither do the words of the name: "Notebook" and "Notebook SMO" are two
  /// items. An expense with a different reference number is another document.
  static Expense? lookalike({
    required String name,
    required double total,
    required DateTime day,
    required Iterable<Expense> expenses,
    String? ignoreId,
    String? reference,
  }) {
    final wanted = _normalizeName(name);
    if (wanted.isEmpty) return null;
    final date = DateTime(day.year, day.month, day.day);

    for (final expense in expenses) {
      if (expense.id == ignoreId) continue;
      if (expense.source == ExpenseSource.fixed) continue;
      if (expense.purchaseDay != date) continue;
      if (_differentNumbers(reference, expense.referenceNumber)) continue;
      if ((expense.totalAmount - total).abs() >= 0.005) continue;
      if (_normalizeName(expense.itemName) == wanted) return expense;
    }
    return null;
  }

  /// A planned purchase already on the shopping list: the same name. The
  /// price and the quantity are left out, because a student who plans to avoid
  /// buying the same thing twice wants to hear about "Milo" whatever it costs
  /// this time. Two different item codes mean two different products.
  static ShoppingListItem? plannedOnList({
    required String name,
    required Iterable<ShoppingListItem> items,
    String? ignoreId,
    String? reference,
  }) {
    final wanted = _normalizeName(name);
    if (wanted.isEmpty) return null;
    for (final item in items) {
      if (item.itemId == ignoreId) continue;
      if (item.isAdjustment) continue;
      if (_differentNumbers(reference, item.referenceNumber)) continue;
      if (_normalizeName(item.itemName) == wanted) return item;
    }
    return null;
  }

  /// The planned items with this item code (a barcode, SKU or reference
  /// number). A code names one product, so the same code is the same item
  /// whatever the name or price says.
  static List<ShoppingListItem> plannedWithCode({
    required String? code,
    required Iterable<ShoppingListItem> items,
  }) {
    if (!isUsableReference(code)) return const <ShoppingListItem>[];
    final key = _comparisonKey(code);
    return items
        .where(
          (item) =>
              !item.isAdjustment && _comparisonKey(item.referenceNumber) == key,
        )
        .toList();
  }

  /// An expense already recorded for what is being planned: the same name.
  /// [expenses] are the ones that count in the budget being checked, so
  /// planning the item again may count it twice. The price is left out: the
  /// student wants to know that the item was bought, whatever it cost.
  static Expense? plannedRecorded({
    required String name,
    required Iterable<Expense> expenses,
  }) {
    final wanted = _normalizeName(name);
    if (wanted.isEmpty) return null;
    for (final expense in expenses) {
      if (expense.source == ExpenseSource.fixed) continue;
      if (_normalizeName(expense.itemName) == wanted) return expense;
    }
    return null;
  }

  /// A fixed expense with the same name whose dates overlap the new one's. The
  /// app would record the bill twice in every week or month they share, so
  /// this is asked about whether or not the amount is the same. A fixed
  /// expense that starts after the other ends (a new price from next month)
  /// does not overlap. A null [endDate] means it never ends.
  static FixedExpense? sameFixedCommitment({
    required String name,
    required DateTime startDate,
    DateTime? endDate,
    required Iterable<FixedExpense> fixedExpenses,
    String? ignoreId,
  }) {
    final wanted = _normalizeName(name);
    if (wanted.isEmpty) return null;
    DateTime dayOf(DateTime value) =>
        DateTime(value.year, value.month, value.day);
    final start = dayOf(startDate);
    final end = endDate == null ? null : dayOf(endDate);

    for (final other in fixedExpenses) {
      if (other.id == ignoreId) continue;
      if (_normalizeName(other.name) != wanted) continue;
      final otherEnd = other.endDate == null ? null : dayOf(other.endDate!);
      final startsBeforeOtherEnds =
          otherEnd == null || !start.isAfter(otherEnd);
      final endsAfterOtherStarts =
          end == null || !end.isBefore(dayOf(other.startDate));
      if (startsBeforeOtherEnds && endsAfterOtherStarts) return other;
    }
    return null;
  }

  /// The fixed expense a new expense probably is, when the student buys or
  /// scans a bill the app already records by itself.
  ///
  /// It must fall in the week or month of a due date. It matches when it costs
  /// the same and has the same category (or a name that fits), or when the
  /// name and category fit but the amount differs and the payment is already
  /// recorded, so it can be corrected.
  static FixedMatch? fixedMatchForExpense({
    required String name,
    required String categoryId,
    required String categoryName,
    required double total,
    required DateTime day,
    required Iterable<FixedExpense> fixedExpenses,
    required Iterable<Expense> expenses,
    DateTime? today,
  }) {
    FixedMatch? different;
    final now = today ?? DateTime.now();
    final todayDay = DateTime(now.year, now.month, now.day);
    final paidDay = DateTime(day.year, day.month, day.day);

    for (final fixed in fixedExpenses) {
      final period = BudgetRange.forPeriod(
        fixed.frequency == FixedFrequency.weekly
            ? BudgetPeriod.weekly
            : BudgetPeriod.monthly,
        day,
      );
      final dues = fixed.dueDatesBetween(period.start, period.end);
      DateTime? found = dues.isEmpty ? null : dues.first;
      if (found == null) {
        // Paid before the due date, even in the month before ("31 Jan" for a
        // bill due on 1 Feb): the next due date, when this day falls after the
        // due date before it.
        final next = fixed.nextDueOnOrAfter(paidDay);
        if (next != null &&
            !paidDay.isAfter(todayDay) &&
            paidDay.isAfter(fixed.dueBefore(next))) {
          found = next;
        }
      }
      if (found == null) continue;
      final due = found;

      final sameCategory = _sameCategory(
        categoryId,
        categoryName,
        fixed.categoryId,
        fixed.categoryName,
      );
      final sameName = _namesFit(name, fixed.name);
      final sameAmount = (fixed.amount - total).abs() < 0.005;
      final payment = _paymentFor(fixed, due, expenses);

      if (sameAmount && (sameCategory || sameName)) {
        return FixedMatch(
          fixed: fixed,
          due: due,
          payment: payment,
          sameAmount: true,
        );
      }
      if (sameName && sameCategory && payment != null) {
        different ??= FixedMatch(
          fixed: fixed,
          due: due,
          payment: payment,
          sameAmount: false,
        );
      }
    }
    return different;
  }

  /// An expense the student already added that a new fixed expense would
  /// record again: the same category and amount, on a day that falls in the
  /// week or month of one of its due dates.
  static Expense? expenseMatchForFixed({
    required String categoryId,
    required String categoryName,
    required double amount,
    required FixedFrequency frequency,
    required DateTime startDate,
    DateTime? endDate,
    required DateTime today,
    required Iterable<Expense> expenses,
  }) {
    final probe = FixedExpense(
      id: '',
      studentId: '',
      name: '',
      categoryId: categoryId,
      categoryName: categoryName,
      amount: amount,
      frequency: frequency,
      startDate: startDate,
      endDate: endDate,
      createdAt: startDate,
      updatedAt: startDate,
    );

    final candidates = expenses.where((expense) {
      if (expense.source == ExpenseSource.fixed) return false;
      if ((expense.totalAmount - amount).abs() >= 0.005) return false;
      if (!_sameCategory(
        categoryId,
        categoryName,
        expense.categoryId,
        expense.categoryName,
      )) {
        return false;
      }
      final day = expense.purchaseDay;
      if (day.isBefore(startDate) || day.isAfter(today)) return false;

      final period = BudgetRange.forPeriod(
        frequency == FixedFrequency.weekly
            ? BudgetPeriod.weekly
            : BudgetPeriod.monthly,
        day,
      );
      return probe.dueCountBetween(period.start, period.end) > 0;
    }).toList()..sort(Expense.compareNewestFirst);

    return candidates.isEmpty ? null : candidates.first;
  }

  /// The payment recorded for [due]: on the due date itself, or earlier when
  /// the student paid ahead.
  static Expense? _paymentFor(
    FixedExpense fixed,
    DateTime due,
    Iterable<Expense> expenses,
  ) {
    final after = fixed.dueBefore(due);
    for (final expense in expenses) {
      if (expense.fixedExpenseId != fixed.id) continue;
      final day = expense.purchaseDay;
      if (day.isAfter(after) && !day.isAfter(due)) return expense;
    }
    return null;
  }

  /// An expense the student added before [due] that is probably the payment
  /// of [fixed] due on [due]: it was made after the due date before it and
  /// up to [due], is not tied to a fixed expense, and either costs the same
  /// with a fitting name or category, or fits both name and category with
  /// another amount (a bill that changes every month).
  static Expense? earlyPaymentFor({
    required FixedExpense fixed,
    required DateTime due,
    required Iterable<Expense> expenses,
    required DateTime today,
  }) {
    final after = fixed.dueBefore(due);
    final todayDay = DateTime(today.year, today.month, today.day);
    final matches = expenses.where((expense) {
      if (expense.fixedExpenseId != null) return false;
      if (expense.source == ExpenseSource.fixed) return false;
      final day = expense.purchaseDay;
      if (!day.isAfter(after) || day.isAfter(due) || day.isAfter(todayDay)) {
        return false;
      }
      final sameAmount = (expense.totalAmount - fixed.amount).abs() < 0.005;
      final sameName = _namesFit(expense.itemName, fixed.name);
      final sameCategory = _sameCategory(
        fixed.categoryId,
        fixed.categoryName,
        expense.categoryId,
        expense.categoryName,
      );
      return (sameAmount && (sameName || sameCategory)) ||
          (sameName && sameCategory);
    }).toList()..sort(Expense.compareNewestFirst);
    return matches.isEmpty ? null : matches.first;
  }

  static bool _sameCategory(
    String firstId,
    String firstName,
    String secondId,
    String secondName,
  ) {
    if (firstId.isNotEmpty && secondId.isNotEmpty) return firstId == secondId;
    return firstName.trim().toLowerCase() == secondName.trim().toLowerCase();
  }

  static String _normalizeName(String name) =>
      name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// One name holds the other ("Maxis" and "Maxis bill"). Names of fewer than
  /// three letters say too little to compare.
  static bool _namesFit(String first, String second) {
    final a = _normalizeName(first);
    final b = _normalizeName(second);
    if (a.length < 3 || b.length < 3) return false;
    return a.contains(b) || b.contains(a);
  }
}
