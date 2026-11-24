import 'package:flutter/cupertino.dart' show CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/widgets/purchase_date_time_field.dart';

/// 19/11/2026 at 3:54 AM, the moment from the bug report.
DateTime fakeNow() => DateTime(2026, 11, 19, 3, 54);

/// Hosts the field with real state, like the three screens that use it.
Widget host({TimeOfDay? initialTime}) {
  TimeOfDay? time = initialTime;
  return MaterialApp(
    home: Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => PurchaseDateTimeField(
          date: DateTime(2026, 11, 18),
          time: time,
          clock: fakeNow,
          onDateChanged: (_) {},
          onTimeChanged: (value) => setState(() => time = value),
        ),
      ),
    ),
  );
}

CupertinoDatePicker picker(WidgetTester tester) =>
    tester.widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker));

void main() {
  testWidgets('time on: 12-hour time and the remove-time icon', (tester) async {
    await tester.pumpWidget(
      host(initialTime: const TimeOfDay(hour: 19, minute: 23)),
    );

    expect(find.text('7:23 PM'), findsOneWidget);
    expect(find.byIcon(Icons.timer_off_outlined), findsOneWidget);
    expect(
      find.byTooltip(PurchaseDateTimeField.removeTimeLabel),
      findsOneWidget,
    );
    // No text buttons for the toggle any more.
    expect(find.text('No time'), findsNothing);
    expect(find.text('Set a time'), findsNothing);
  });

  testWidgets('the toggle icon has a 48 x 48 tap target', (tester) async {
    await tester.pumpWidget(host());
    final size = tester.getSize(find.byType(IconButton));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('remove-time icon turns the time off at once', (tester) async {
    await tester.pumpWidget(
      host(initialTime: const TimeOfDay(hour: 19, minute: 23)),
    );

    await tester.tap(find.byTooltip(PurchaseDateTimeField.removeTimeLabel));
    await tester.pumpAndSettle();

    expect(find.text('Time not recorded'), findsOneWidget);
    expect(find.byIcon(Icons.alarm_add_outlined), findsOneWidget);
    expect(find.byType(CupertinoDatePicker), findsNothing);
  });

  testWidgets('tapping the box while on opens the wheel on the shown time', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(initialTime: const TimeOfDay(hour: 19, minute: 23)),
    );

    await tester.tap(find.text('7:23 PM'));
    await tester.pumpAndSettle();

    expect(picker(tester).use24hFormat, isFalse);
    expect(picker(tester).initialDateTime.hour, 19);
    expect(picker(tester).initialDateTime.minute, 23);
  });

  testWidgets('add-time icon: Cancel keeps the time off', (tester) async {
    await tester.pumpWidget(host());

    await tester.tap(find.byTooltip(PurchaseDateTimeField.addTimeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Time not recorded'), findsOneWidget);
  });

  testWidgets('add-time icon opens on the current time; Done turns it on', (
    tester,
  ) async {
    await tester.pumpWidget(host());

    await tester.tap(find.byTooltip(PurchaseDateTimeField.addTimeLabel));
    await tester.pumpAndSettle();
    expect(picker(tester).initialDateTime.hour, 3);
    expect(picker(tester).initialDateTime.minute, 54);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('3:54 AM'), findsOneWidget);
  });

  testWidgets('tapping the box while off acts like the add-time icon', (
    tester,
  ) async {
    await tester.pumpWidget(host());

    await tester.tap(find.text('Time not recorded'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
  });

  testWidgets('turning time back on starts from the previously chosen time', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(initialTime: const TimeOfDay(hour: 19, minute: 23)),
    );

    await tester.tap(find.byTooltip(PurchaseDateTimeField.removeTimeLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(PurchaseDateTimeField.addTimeLabel));
    await tester.pumpAndSettle();

    expect(picker(tester).initialDateTime.hour, 19);
    expect(picker(tester).initialDateTime.minute, 23);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('7:23 PM'), findsOneWidget);
  });
}
