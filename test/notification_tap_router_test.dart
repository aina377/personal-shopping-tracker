import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/notifications/notification_tap_router.dart';

void main() {
  final DateTime start = DateTime(2026, 12, 2, 10);

  setUp(() => NotificationTapRouter.instance.consume(now: start));

  test('has no pending tap until an alert is tapped', () {
    expect(NotificationTapRouter.instance.hasPendingTap(now: start), isFalse);
    expect(NotificationTapRouter.instance.consume(now: start), isFalse);
  });

  test('a tap is consumed exactly once', () {
    NotificationTapRouter.instance.registerTap(now: start);

    expect(NotificationTapRouter.instance.consume(now: start), isTrue);
    expect(NotificationTapRouter.instance.consume(now: start), isFalse);
  });

  test('a tap that is too old is ignored', () {
    NotificationTapRouter.instance.registerTap(now: start);
    final DateTime later = start.add(
      NotificationTapRouter.tapLifetime + const Duration(seconds: 1),
    );

    expect(NotificationTapRouter.instance.consume(now: later), isFalse);
  });

  test('listeners are told when an alert is tapped', () {
    int calls = 0;
    void listener() => calls++;
    NotificationTapRouter.instance.addListener(listener);

    NotificationTapRouter.instance.registerTap(now: start);

    NotificationTapRouter.instance.removeListener(listener);
    expect(calls, 1);
  });
}
