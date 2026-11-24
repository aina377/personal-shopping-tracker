import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/utils/expense_format.dart';

/// Regression for "an expense added at 20:36 is shown at 14:36".
///
/// The app stores `Timestamp.fromDate(localTime)` and shows
/// `Timestamp.toDate()`, which converts back to the device's local zone. On a
/// device set to the student's own time zone, the wall-clock time is kept
/// exactly. A different hour only appears when the device (for example an
/// emulator left on GMT) is in another time zone.
void main() {
  test('a stored local time comes back with the same hour and minute', () {
    final entered = DateTime(2026, 11, 18, 20, 36);
    final restored = Timestamp.fromDate(entered).toDate();

    expect(restored, entered);
    expect(formatClockTime(restored), '8:36 PM');
  });

  test('a UTC value is shown in local time, not as the UTC hour', () {
    final entered = DateTime(2026, 11, 18, 20, 36);
    final asUtc = entered.toUtc();
    final restored = Timestamp.fromDate(asUtc).toDate();

    expect(restored.isUtc, isFalse);
    expect(formatClockTime(restored), '8:36 PM');
  });
}
