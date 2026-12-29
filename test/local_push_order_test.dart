import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/notifications/local_push_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a new alert clears the older ones first so it can pop up', () async {
    final calls = <String>[];
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'cancelAll') calls.add('cancelAll');
          if (call.method == 'show') {
            calls.add(
              'show ${(call.arguments as Map)['platformSpecifics']['tag']}',
            );
          }
          return call.method == 'initialize' ? true : null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final service = LocalPushNotificationService(
      plugin: FlutterLocalNotificationsPlugin(),
    );

    await service.showBudgetAlert(alertId: 'a', title: 'Warning', message: 'm');
    await service.showBudgetAlert(alertId: 'b', title: 'Warning', message: 'm');

    expect(calls, ['cancelAll', 'show a', 'cancelAll', 'show b']);
  });
}
