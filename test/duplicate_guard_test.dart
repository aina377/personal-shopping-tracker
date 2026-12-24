import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/expense.dart';
import 'package:personal_shopping_tracker/models/fixed_expense.dart';
import 'package:personal_shopping_tracker/ocr/reference_number.dart';
import 'package:personal_shopping_tracker/services/duplicate_guard.dart';
import 'package:personal_shopping_tracker/widgets/duplicate_dialogs.dart';

Expense expense({
  String id = 'e1',
  String name = 'Lunch',
  double price = 10,
  int quantity = 1,
  String categoryId = 'food',
  String categoryName = 'Food',
  DateTime? day,
  String? reference,
  ExpenseSource source = ExpenseSource.manual,
  String? fixedId,
}) {
  final date = day ?? DateTime(2027, 1, 10);
  return Expense(
    id: id,
    studentId: 'student',
    itemName: name,
    price: price,
    quantity: quantity,
    categoryId: categoryId,
    categoryName: categoryName,
    dateTime: date,
    hasTime: false,
    source: source,
    note: '',
    createdAt: date,
    updatedAt: date,
    referenceNumber: reference,
    fixedExpenseId: fixedId,
    fixedFrequency: fixedId == null ? null : FixedFrequency.monthly,
  );
}

FixedExpense monthlyFixed({
  String id = 'f1',
  String name = 'Maxis bill',
  double amount = 30,
  String categoryId = 'bills',
  String categoryName = 'Bills',
  FixedFrequency frequency = FixedFrequency.monthly,
}) {
  return FixedExpense(
    id: id,
    studentId: 'student',
    name: name,
    categoryId: categoryId,
    categoryName: categoryName,
    amount: amount,
    frequency: frequency,
    startDate: DateTime(2027, 1, 5),
    endDate: DateTime(2027, 6, 5),
    createdAt: DateTime(2027),
    updatedAt: DateTime(2027),
  );
}

void main() {
  group('findReferenceNumber', () {
    test('reads a labelled receipt number', () {
      expect(
        findReferenceNumber(['SHOPEE', 'Receipt Number: 260808T3HYU63C']),
        '260808T3HYU63C',
      );
    });

    test('reads an invoice number', () {
      expect(findReferenceNumber(['INVOICE NO: 00012345']), '00012345');
    });

    test('reads a reference number', () {
      expect(
        findReferenceNumber(['Reference Number: 8812345678']),
        '8812345678',
      );
    });

    test('does not mistake a date for a number', () {
      expect(findReferenceNumber(['Receipt Date: 15/08/2026']), isNull);
    });

    test('ignores a number with no label', () {
      expect(findReferenceNumber(['TOTAL 12.50', '123456789']), isNull);
    });

    test('ignores a value too short or without a digit', () {
      expect(findReferenceNumber(['Receipt No: 12']), isNull);
      expect(findReferenceNumber(['Receipt No: ABCDEFG']), isNull);
    });

    test('prefers the receipt number over a later order number', () {
      expect(
        findReferenceNumber(['Order No: 55555555', 'Receipt No: 99999999']),
        '99999999',
      );
    });
  });

  group('reference numbers', () {
    test('are compared without spaces, dashes or case', () {
      expect(DuplicateGuard.normalizeReference('inv-0012 345'), 'INV0012345');
    });

    test('a short or digit-less number is not usable', () {
      expect(DuplicateGuard.isUsableReference(null), isFalse);
      expect(DuplicateGuard.isUsableReference('1234'), isFalse);
      expect(DuplicateGuard.isUsableReference('ABCDEF'), isFalse);
      expect(DuplicateGuard.isUsableReference('AB1234'), isTrue);
    });
  });

  group('sameDocument', () {
    test('finds an expense with the same number and total', () {
      final saved = expense(price: 20, reference: 'R-12345');
      final found = DuplicateGuard.sameDocument(
        reference: 'r12345',
        total: 20,
        expenses: [saved],
      );
      expect(found, same(saved));
    });

    test('adds up every line of one document before comparing', () {
      final lines = [
        expense(id: 'a', price: 12, reference: 'R12345'),
        expense(id: 'b', price: 8, reference: 'R12345'),
      ];
      expect(
        DuplicateGuard.sameDocument(
          reference: 'R12345',
          total: 20,
          expenses: lines,
        ),
        isNotNull,
      );
    });

    test('lets a different total through', () {
      expect(
        DuplicateGuard.sameDocument(
          reference: 'R12345',
          total: 25,
          expenses: [expense(price: 20, reference: 'R12345')],
        ),
        isNull,
      );
    });

    test('ignores the expense being edited', () {
      expect(
        DuplicateGuard.sameDocument(
          reference: 'R12345',
          total: 20,
          expenses: [expense(id: 'mine', price: 20, reference: 'R12345')],
          ignoreId: 'mine',
        ),
        isNull,
      );
    });

    test('an unusable number never matches', () {
      expect(
        DuplicateGuard.sameDocument(
          reference: '12',
          total: 20,
          expenses: [expense(price: 20, reference: '12')],
        ),
        isNull,
      );
    });
  });

  group('lookalike', () {
    final today = DateTime(2027, 1, 10);

    test('same name, total and day is a lookalike', () {
      final saved = expense(name: 'Nasi lemak', price: 5);
      expect(
        DuplicateGuard.lookalike(
          name: ' nasi  LEMAK ',
          total: 5,
          day: today,
          expenses: [saved],
        ),
        same(saved),
      );
    });

    test('another day, price or name is not', () {
      final saved = expense(name: 'Nasi lemak', price: 5);
      for (final probe in [
        (name: 'Nasi lemak', total: 5.0, day: DateTime(2027, 1, 11)),
        (name: 'Nasi lemak', total: 6.0, day: today),
        (name: 'Roti canai', total: 5.0, day: today),
      ]) {
        expect(
          DuplicateGuard.lookalike(
            name: probe.name,
            total: probe.total,
            day: probe.day,
            expenses: [saved],
          ),
          isNull,
        );
      }
    });

    test('a payment recorded for a fixed expense is left out', () {
      final payment = expense(
        name: 'Rent',
        price: 100,
        source: ExpenseSource.fixed,
        fixedId: 'f1',
      );
      expect(
        DuplicateGuard.lookalike(
          name: 'Rent',
          total: 100,
          day: today,
          expenses: [payment],
        ),
        isNull,
      );
    });
  });

  group('typing an expense by hand', () {
    final today = DateTime(2027, 1, 10);

    Expense? lookup({
      String name = 'Notebook',
      double total = 4,
      DateTime? day,
      required List<Expense> saved,
      String? reference,
    }) => DuplicateGuard.lookalike(
      name: name,
      total: total,
      day: day ?? today,
      expenses: saved,
      reference: reference,
    );

    test('the same item, price and day is caught whatever the category', () {
      final saved = [
        expense(
          name: 'Notebook',
          price: 4,
          categoryId: 'education',
          categoryName: 'Education',
        ),
      ];
      expect(lookup(saved: saved), isNotNull);
    });

    test('another price is not a duplicate', () {
      expect(
        lookup(total: 5, saved: [expense(name: 'Notebook', price: 4)]),
        isNull,
      );
    });

    test('another quantity (so another total) is not a duplicate', () {
      expect(
        lookup(total: 8, saved: [expense(name: 'Notebook', price: 4)]),
        isNull,
      );
    });

    test('another word in the name is another item', () {
      expect(
        lookup(
          name: 'Notebook SMO',
          saved: [expense(name: 'Notebook', price: 4)],
        ),
        isNull,
      );
      expect(
        lookup(
          name: 'Notebook SMO',
          saved: [expense(name: 'Notebook banggol', price: 4)],
        ),
        isNull,
      );
    });

    test('another day is not a duplicate', () {
      expect(
        lookup(
          day: DateTime(2027, 1, 11),
          saved: [expense(name: 'Notebook', price: 4)],
        ),
        isNull,
      );
    });

    test('a different reference number means another receipt', () {
      final saved = [expense(name: 'Oreo', price: 4.2, reference: 'R11111')];
      expect(
        lookup(name: 'Oreo', total: 4.2, saved: saved, reference: 'R22222'),
        isNull,
      );
      expect(
        lookup(name: 'Oreo', total: 4.2, saved: saved, reference: null),
        isNotNull,
      );
    });

    test('the same number and the same item is asked about, any price', () {
      final saved = [expense(name: 'Oreo', price: 4.2, reference: '123456')];
      expect(
        DuplicateGuard.sameNumberByHand(
          reference: '123456',
          name: 'oreo',
          expenses: saved,
        ),
        isNotEmpty,
      );
    });

    test(
      'the same number with another item is another line of the receipt',
      () {
        final saved = [expense(name: 'Oreo', price: 4.2, reference: '123456')];
        expect(
          DuplicateGuard.sameNumberByHand(
            reference: '123456',
            name: 'Milk',
            expenses: saved,
          ),
          isEmpty,
        );
      },
    );

    test('another item with the same number and price is not a repeat', () {
      final saved = [expense(name: 'Oreo', price: 3, reference: 'INV12345')];
      expect(
        DuplicateGuard.sameNumberByHand(
          reference: 'INV12345',
          name: 'Biskut',
          expenses: saved,
        ),
        isEmpty,
      );
    });

    test('a short number is never compared', () {
      expect(
        DuplicateGuard.sameNumberByHand(
          reference: '123',
          name: 'Oreo',
          expenses: [expense(name: 'Oreo', price: 4.2, reference: '123')],
        ),
        isEmpty,
      );
    });

    test('a receipt with another number is not matched by its items', () {
      final saved = [
        expense(name: 'Roti manis', price: 5, reference: 'R11111'),
      ];
      expect(
        DuplicateGuard.sameReceiptLines(
          lines: [(name: 'Roti manis', total: 5)],
          day: today,
          expenses: saved,
          reference: 'R22222',
        ),
        isEmpty,
      );
    });
  });

  group('sameFixedCommitment', () {
    FixedExpense rent({
      String name = 'Rent house',
      DateTime? start,
      DateTime? end,
      bool open = false,
      String id = 'r1',
    }) => FixedExpense(
      id: id,
      studentId: 'student',
      name: name,
      categoryId: 'utilities',
      categoryName: 'Utilities',
      amount: 133,
      frequency: FixedFrequency.monthly,
      startDate: start ?? DateTime(2026, 12, 1),
      endDate: open ? null : (end ?? DateTime(2027, 1, 31)),
      createdAt: DateTime(2026, 12),
      updatedAt: DateTime(2026, 12),
    );

    FixedExpense? check({
      String name = 'Rent house',
      required DateTime start,
      DateTime? end,
      required List<FixedExpense> saved,
    }) => DuplicateGuard.sameFixedCommitment(
      name: name,
      startDate: start,
      endDate: end,
      fixedExpenses: saved,
    );

    test('the same name and the same dates is a duplicate', () {
      expect(
        check(
          start: DateTime(2026, 12, 1),
          end: DateTime(2027, 1, 31),
          saved: [rent()],
        ),
        isNotNull,
      );
    });

    test('overlapping dates are a duplicate whatever the amount', () {
      expect(
        check(
          start: DateTime(2026, 12, 15),
          end: DateTime(2027, 3, 1),
          saved: [rent()],
        ),
        isNotNull,
      );
    });

    test('a new one with no end overlaps an old one', () {
      expect(check(start: DateTime(2026, 12, 1), saved: [rent()]), isNotNull);
    });

    test('an old one with no end overlaps a later start', () {
      expect(
        check(
          start: DateTime(2028),
          end: DateTime(2028, 6),
          saved: [rent(open: true)],
        ),
        isNotNull,
      );
    });

    test('a new one that starts after the old one ends is a renewal', () {
      expect(
        check(
          start: DateTime(2027, 2, 1),
          end: DateTime(2027, 12, 31),
          saved: [rent()],
        ),
        isNull,
      );
    });

    test(
      'a new one that ends before the old one starts is not a duplicate',
      () {
        expect(
          check(
            start: DateTime(2026, 6, 1),
            end: DateTime(2026, 11, 30),
            saved: [rent()],
          ),
          isNull,
        );
      },
    );

    test('another name is not a duplicate', () {
      expect(
        check(
          name: 'Phone bill',
          start: DateTime(2026, 12, 1),
          end: DateTime(2027, 1, 31),
          saved: [rent()],
        ),
        isNull,
      );
    });

    test('spaces and capitals in the name do not matter', () {
      expect(
        check(
          name: 'rent  HOUSE',
          start: DateTime(2026, 12, 1),
          end: DateTime(2027, 1, 31),
          saved: [rent()],
        ),
        isNotNull,
      );
    });
  });

  group('fixedMatchForExpense', () {
    final bill = monthlyFixed();
    final payment = expense(
      id: 'fx_f1_20270105',
      name: 'Maxis bill',
      price: 30,
      categoryId: 'bills',
      categoryName: 'Bills',
      day: DateTime(2027, 1, 5),
      source: ExpenseSource.fixed,
      fixedId: 'f1',
    );

    test('the same bill in the same month is a same-amount match', () {
      final match = DuplicateGuard.fixedMatchForExpense(
        name: 'Maxis',
        categoryId: 'bills',
        categoryName: 'Bills',
        total: 30,
        day: DateTime(2027, 1, 20),
        fixedExpenses: [bill],
        expenses: [payment],
      );
      expect(match, isNotNull);
      expect(match!.sameAmount, isTrue);
      expect(match.payment, same(payment));
    });

    test('a different amount for the same bill is a correction match', () {
      final match = DuplicateGuard.fixedMatchForExpense(
        name: 'Maxis bill',
        categoryId: 'bills',
        categoryName: 'Bills',
        total: 35,
        day: DateTime(2027, 1, 20),
        fixedExpenses: [bill],
        expenses: [payment],
      );
      expect(match, isNotNull);
      expect(match!.sameAmount, isFalse);
    });

    test('a different amount with nothing recorded yet is not a match', () {
      expect(
        DuplicateGuard.fixedMatchForExpense(
          name: 'Maxis bill',
          categoryId: 'bills',
          categoryName: 'Bills',
          total: 35,
          day: DateTime(2027, 1, 20),
          fixedExpenses: [bill],
          expenses: const [],
        ),
        isNull,
      );
    });

    test('another month has no due date, so no match', () {
      expect(
        DuplicateGuard.fixedMatchForExpense(
          name: 'Maxis bill',
          categoryId: 'bills',
          categoryName: 'Bills',
          total: 30,
          day: DateTime(2027, 8, 20),
          fixedExpenses: [bill],
          expenses: [payment],
        ),
        isNull,
      );
    });

    test('an unrelated purchase of the same price is not a match', () {
      expect(
        DuplicateGuard.fixedMatchForExpense(
          name: 'Lunch',
          categoryId: 'food',
          categoryName: 'Food',
          total: 30,
          day: DateTime(2027, 1, 20),
          fixedExpenses: [bill],
          expenses: [payment],
        ),
        isNull,
      );
    });
  });

  group('expenseMatchForFixed', () {
    Expense? match({
      required List<Expense> expenses,
      double amount = 30,
      String categoryId = 'bills',
    }) {
      return DuplicateGuard.expenseMatchForFixed(
        categoryId: categoryId,
        categoryName: 'Bills',
        amount: amount,
        frequency: FixedFrequency.monthly,
        startDate: DateTime(2027, 1, 5),
        endDate: DateTime(2027, 6, 5),
        today: DateTime(2027, 1, 25),
        expenses: expenses,
      );
    }

    test('finds an Additional expense the fixed one would repeat', () {
      final added = expense(
        price: 30,
        categoryId: 'bills',
        categoryName: 'Bills',
        day: DateTime(2027, 1, 12),
      );
      expect(match(expenses: [added]), same(added));
    });

    test('ignores another amount, another category and fixed payments', () {
      expect(
        match(
          expenses: [
            expense(
              price: 31,
              categoryId: 'bills',
              categoryName: 'Bills',
              day: DateTime(2027, 1, 12),
            ),
            expense(price: 30, day: DateTime(2027, 1, 12)),
            expense(
              price: 30,
              categoryId: 'bills',
              categoryName: 'Bills',
              day: DateTime(2027, 1, 12),
              source: ExpenseSource.fixed,
              fixedId: 'other',
            ),
          ],
        ),
        isNull,
      );
    });

    test('ignores an expense from before the start date', () {
      expect(
        match(
          expenses: [
            expense(
              price: 30,
              categoryId: 'bills',
              categoryName: 'Bills',
              day: DateTime(2026, 12, 20),
            ),
          ],
        ),
        isNull,
      );
    });
  });

  group('same receipt without a readable number', () {
    final day = DateTime(2027, 1, 10);
    final saved = [
      expense(id: 'a', name: 'Roti Manis', price: 1.7, quantity: 3, day: day),
      expense(id: 'b', name: 'Biji Labu', price: 2.6, day: day),
      expense(id: 'c', name: 'Meruku Bintang', price: 3.74, day: day),
    ];

    test('the same items on the same day match', () {
      final found = DuplicateGuard.sameReceiptLines(
        lines: [
          (name: 'ROTI MANIS', total: 5.1),
          (name: 'BIJI LABU', total: 2.6),
          (name: 'MERUKU BINTANG', total: 3.74),
        ],
        day: day,
        expenses: saved,
      );
      expect(found, hasLength(3));
    });

    test('most of the items are enough, one misread line is not', () {
      final found = DuplicateGuard.sameReceiptLines(
        lines: [
          (name: 'ROTI MANIS', total: 5.1),
          (name: 'BIJI LABU', total: 2.6),
          (name: 'MERUKU BINTANG', total: 3.74),
          (name: 'SOMETHING ELSE', total: 9),
        ],
        day: day,
        expenses: saved,
      );
      expect(found, hasLength(3));
    });

    test('another day or other items do not match', () {
      expect(
        DuplicateGuard.sameReceiptLines(
          lines: [(name: 'ROTI MANIS', total: 5.1)],
          day: DateTime(2027, 1, 11),
          expenses: saved,
        ),
        isEmpty,
      );
      expect(
        DuplicateGuard.sameReceiptLines(
          lines: [(name: 'Teh Tarik', total: 2)],
          day: day,
          expenses: saved,
        ),
        isEmpty,
      );
    });

    test('a number misread with a letter O for a zero is still the same', () {
      expect(
        DuplicateGuard.sameDocument(
          reference: 'CASHIERO21397951',
          total: 20,
          expenses: [expense(price: 20, reference: 'CASHIER021397951')],
        ),
        isNotNull,
      );
    });

    test('the same number with another total is found when asked', () {
      expect(
        DuplicateGuard.sameDocument(
          reference: 'R12345',
          total: 25,
          expenses: [expense(price: 20, reference: 'R12345')],
          requireTotal: false,
        ),
        isNotNull,
      );
    });
  });

  group('dialogs', () {
    Future<void> open(
      WidgetTester tester,
      Future<Object?> Function(BuildContext) show,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    testWidgets('same number dialog shows the number, items and date', (
      tester,
    ) async {
      await open(
        tester,
        (context) => showSameReceiptDialog(
          context,
          [
            expense(
              id: 'a',
              name: 'Cream O Vanilla 120g',
              price: 4.5,
              reference: 'R12345',
              day: DateTime(2026, 12, 23),
            ),
            expense(
              id: 'b',
              name: 'Mineral water',
              price: 1.5,
              reference: 'R12345',
              day: DateTime(2026, 12, 23),
            ),
          ],
          reference: 'R12345',
          sameTotal: true,
        ),
      );
      expect(find.text('This document has been uploaded'), findsOneWidget);
      expect(find.textContaining('R12345'), findsOneWidget);
      expect(find.textContaining('Cream O Vanilla 120g'), findsOneWidget);
      expect(find.textContaining('Mineral water'), findsOneWidget);
      expect(find.textContaining('23'), findsWidgets);
      expect(find.textContaining('Is this the same receipt?'), findsOneWidget);
      expect(find.text("Yes, don't add"), findsOneWidget);
      expect(find.text('No, add it'), findsOneWidget);
    });

    testWidgets('same number with another total is only a possible duplicate', (
      tester,
    ) async {
      await open(
        tester,
        (context) => showSameReceiptDialog(
          context,
          [expense(name: 'Mouse', price: 20, reference: 'R12345')],
          reference: 'R12345',
          sameTotal: false,
        ),
      );
      expect(find.text('Possible duplicate receipt'), findsOneWidget);
    });

    testWidgets('same fixed dialog tells the dates and offers both answers', (
      tester,
    ) async {
      await open(
        tester,
        (context) => showSameFixedDialog(
          context,
          monthlyFixed(name: 'Rent house', amount: 133),
          amount: 100,
        ),
      );
      expect(find.text('You already have this commitment'), findsOneWidget);
      expect(find.textContaining('Rent house'), findsOneWidget);
      expect(find.textContaining('edit the existing one'), findsOneWidget);
      expect(find.text("Don't add"), findsOneWidget);
      expect(find.text('Add anyway'), findsOneWidget);
    });

    testWidgets('possible duplicate offers both answers', (tester) async {
      await open(
        tester,
        (context) => showPossibleDuplicateDialog(
          context,
          expense(name: 'Nasi lemak', price: 5),
        ),
      );
      expect(find.text('Possible duplicate'), findsOneWidget);
      expect(find.text("Yes, don't add"), findsOneWidget);
      expect(find.text('No, add it'), findsOneWidget);
    });

    testWidgets('editing changes the buttons to save', (tester) async {
      await open(
        tester,
        (context) => showPossibleDuplicateDialog(
          context,
          expense(id: 'a', name: 'Notebook', price: 5),
          editing: true,
        ),
      );
      expect(find.text("Yes, don't save"), findsOneWidget);
      expect(find.text('No, save it'), findsOneWidget);
      expect(find.text("Yes, don't add"), findsNothing);
    });

    testWidgets('a dialog can be closed with the X', (tester) async {
      await open(
        tester,
        (context) => showPossibleDuplicateDialog(
          context,
          expense(name: 'Nasi lemak', price: 5),
        ),
      );
      expect(find.byTooltip('Close'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Possible duplicate'), findsNothing);
    });

    testWidgets('already recorded offers replace or keep both', (tester) async {
      await open(
        tester,
        (context) => showAlreadyRecordedDialog(
          context,
          expense(name: 'Maxis', price: 30),
        ),
      );
      expect(find.text('This is already recorded'), findsOneWidget);
      expect(find.text('Replace with fixed'), findsOneWidget);
      expect(find.text('Keep both'), findsOneWidget);
    });
  });
}
