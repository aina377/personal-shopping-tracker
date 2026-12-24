import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/models/fixed_expense.dart';
import 'package:personal_shopping_tracker/ocr/category_keywords.dart';

FixedExpense openEnded(FixedFrequency frequency) => FixedExpense(
  id: 'f',
  studentId: 's',
  name: 'Car loan',
  categoryId: 'transportation',
  categoryName: 'Transportation',
  amount: 500,
  frequency: frequency,
  startDate: DateTime(2027, 1, 5),
  createdAt: DateTime(2027),
  updatedAt: DateTime(2027),
);

void main() {
  group('a fixed expense with no end date', () {
    test('has no end and never finishes', () {
      final fixed = openEnded(FixedFrequency.monthly);
      expect(fixed.hasEnd, isFalse);
      expect(fixed.isFinishedOn(DateTime(2099, 1, 1)), isFalse);
    });

    test('is due every month for as long as asked', () {
      final fixed = openEnded(FixedFrequency.monthly);
      final dues = fixed.dueDatesBetween(
        DateTime(2027),
        DateTime(2028, 12, 31),
      );
      expect(dues, hasLength(24));
      expect(dues.last, DateTime(2028, 12, 5));
    });

    test('is due every week for as long as asked', () {
      final fixed = openEnded(FixedFrequency.weekly);
      expect(
        fixed.dueCountBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 31)),
        4,
      );
    });

    test('always has a next due date', () {
      final fixed = openEnded(FixedFrequency.monthly);
      expect(
        fixed.nextDueOnOrAfter(DateTime(2030, 3, 6)),
        DateTime(2030, 4, 5),
      );
    });
  });

  group('category suggestions from any word of the name', () {
    test('a food word anywhere in the name', () {
      expect(matchCategoryId('Sukiya food'), 'food-beverages');
      expect(matchCategoryId('Lunch at Sukiya'), isNotNull);
    });

    test('a car loan', () {
      expect(matchCategoryId('Loan kereta'), 'transportation');
      expect(matchCategoryId('Car loan'), 'transportation');
    });

    test('snacks from a local shop', () {
      for (final name in [
        'MISTER POTATO CRISPS ORI 125G BOTOL',
        'MERUKU BINTANG',
        'SUKAS UBI SAMBAL 300G',
        'SCH UBI BATANG MASIN 470G',
        'CREAM O VANILLA 120G',
        'BATANG BURUK',
        'BIJI LABU',
        'ROTI MANIS',
      ]) {
        expect(matchCategoryId(name), isNotNull, reason: name);
      }
    });
  });
}
