import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/notifications/local_push_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  final List<MethodCall> calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          calls.add(call);
          return switch (call.method) {
            'initialize' || 'requestPermissions' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Iterable<MethodCall> named(String method) =>
      calls.where((MethodCall call) => call.method == method);

  test('asks iOS for permission only when requested', () async {
    final LocalPushNotificationService service = LocalPushNotificationService();

    await service.initialise();
    expect(named('requestPermissions'), isEmpty);

    expect(await service.requestPermission(), isTrue);
    expect(named('requestPermissions'), hasLength(1));
  });

  test('two alerts on iOS do not overwrite each other', () async {
    final LocalPushNotificationService service = LocalPushNotificationService();

    for (final String alertId in <String>['first', 'second']) {
      await service.showBudgetAlert(
        alertId: alertId,
        title: 'Budget warning',
        message: 'You have used 80% of your budget.',
      );
    }

    final List<Object?> ids = named('show')
        .map(
          (MethodCall call) => (call.arguments as Map<Object?, Object?>)['id'],
        )
        .toList();
    expect(ids, hasLength(2));
    expect(ids.toSet(), hasLength(2));
  });
}
