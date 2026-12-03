import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/notifications/fcm_service.dart';

void main() {
  group('BudgetAlertPush.fromRemoteMessage', () {
    test('reads the title, message and alert id the Cloud Function sends', () {
      final push = BudgetAlertPush.fromRemoteMessage(
        const RemoteMessage(
          messageId: 'fcm-1',
          notification: RemoteNotification(
            title: 'Budget Exceeded',
            body: 'You have exceeded your weekly budget by RM 12.00.',
          ),
          data: {'notificationId': 'alert-42', 'type': 'exceeded'},
        ),
      );

      expect(push, isNotNull);
      expect(push!.alertId, 'alert-42');
      expect(push.title, 'Budget Exceeded');
      expect(push.message, 'You have exceeded your weekly budget by RM 12.00.');
    });

    test('falls back to the push id when no alert id is attached', () {
      final push = BudgetAlertPush.fromRemoteMessage(
        const RemoteMessage(
          messageId: 'fcm-1',
          notification: RemoteNotification(title: 'Warning', body: '85% used'),
        ),
      );

      expect(push!.alertId, 'fcm-1');
    });

    test('a push with nothing to show is ignored', () {
      expect(
        BudgetAlertPush.fromRemoteMessage(
          const RemoteMessage(data: {'notificationId': 'alert-42'}),
        ),
        isNull,
      );
    });
  });
}
