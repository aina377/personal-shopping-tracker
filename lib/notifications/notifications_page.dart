import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../services/notification_service.dart';
import '../services/push_notification_service.dart';

const Color _primaryGreen = Color(0xFF547A65);

/// UCD019 Receive Budget Alert.
///
/// Lists the budget alerts stored for the student, shows which ones are still
/// unread, and lets the student mark them as read. The alerts themselves are
/// raised by `BudgetAlertService` after an expense or budget change.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({required this.studentId, super.key});

  final String studentId;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  /// Remembered for the lifetime of the application so the student is asked for
  /// the notification permission only once, not on every visit or rebuild.
  static bool? _deviceAlertsEnabled;

  final NotificationService _notificationService = NotificationService();
  late final Stream<List<AppNotification>> _notificationsStream;
  bool _markingAllAsRead = false;

  @override
  void initState() {
    super.initState();
    _notificationsStream = _notificationService.watchNotifications(
      widget.studentId,
    );
    _requestDeviceAlertPermission();
  }

  /// Android 13 and newer need POST_NOTIFICATIONS before an alert can appear in
  /// the notification tray. Opening this page is the natural moment to ask.
  Future<void> _requestDeviceAlertPermission() async {
    if (_deviceAlertsEnabled != null) return;

    final bool granted = await PushNotifications.instance.requestPermission();
    _deviceAlertsEnabled = granted;
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _markAsRead(AppNotification notification) async {
    if (!notification.isUnread) return;

    try {
      await _notificationService.markAsRead(notification.notificationId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to update this notification.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _markAllAsRead() async {
    setState(() => _markingAllAsRead = true);
    try {
      await _notificationService.markAllAsRead(widget.studentId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to mark the notifications as read.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _markingAllAsRead = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppNotification>>(
      stream: _notificationsStream,
      builder: (context, snapshot) {
        final List<AppNotification> notifications =
            snapshot.data ?? const <AppNotification>[];
        final bool hasUnread = notifications.any(
          (notification) => notification.isUnread,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              if (hasUnread)
                IconButton(
                  tooltip: 'Mark all as read',
                  onPressed: _markingAllAsRead ? null : _markAllAsRead,
                  icon: _markingAllAsRead
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.done_all),
                ),
            ],
          ),
          body: _buildBody(snapshot, notifications),
        );
      },
    );
  }

  Widget _buildBody(
    AsyncSnapshot<List<AppNotification>> snapshot,
    List<AppNotification> notifications,
  ) {
    if (snapshot.hasError) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Unable to load notifications. Please try again.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }

    final bool showPermissionHint = _deviceAlertsEnabled == false;

    if (notifications.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (showPermissionHint) const _PermissionHint(),
          const _EmptyNotificationsState(),
        ],
      );
    }

    final int unreadCount = notifications
        .where((notification) => notification.isUnread)
        .length;

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: notifications.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showPermissionHint) const _PermissionHint(),
              Text(
                unreadCount == 0
                    ? 'All alerts read'
                    : '$unreadCount unread alert${unreadCount == 1 ? '' : 's'}',
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Budget alerts are raised when your spending reaches 80% of '
                'your budget and when it goes over.',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
            ],
          );
        }

        final AppNotification notification = notifications[index - 1];
        return _NotificationTile(
          notification: notification,
          onTap: () => _markAsRead(notification),
        );
      },
    );
  }
}

/// Shown when the student declined the Android notification permission.
class _PermissionHint extends StatelessWidget {
  const _PermissionHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0EB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        children: [
          Icon(Icons.notifications_off_outlined, color: _primaryGreen),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Device notifications are turned off. Budget alerts are still '
              'recorded in this list, but they will not pop up on your phone. '
              'You can allow notifications for this app in your device '
              'settings.',
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyNotificationsState extends StatelessWidget {
  const _EmptyNotificationsState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF0EB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        children: [
          Icon(Icons.notifications_none_outlined, size: 38),
          SizedBox(height: 10),
          Text(
            'No notifications yet.',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 4),
          Text(
            'Budget alerts will appear here once your spending reaches your '
            'budget warning level.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isUnread = notification.isUnread;
    final bool isExceeded = notification.type == NotificationType.exceeded;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isUnread ? const Color(0xFFEAF0EB) : null,
      child: ListTile(
        onTap: isUnread ? onTap : null,
        leading: CircleAvatar(
          backgroundColor: isExceeded ? Colors.red.shade700 : _primaryGreen,
          foregroundColor: Colors.white,
          child: Icon(
            isExceeded ? Icons.error_outline : Icons.warning_amber_outlined,
          ),
        ),
        title: Text(
          notification.title,
          style: TextStyle(
            fontWeight: isUnread ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(notification.message),
            const SizedBox(height: 4),
            Text(
              _formatTimestamp(notification.createdAt),
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
        isThreeLine: true,
        trailing: isUnread
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.circle, size: 11, color: _primaryGreen),
                  SizedBox(height: 4),
                  Text(
                    'New',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _primaryGreen,
                    ),
                  ),
                ],
              )
            : const Icon(Icons.done, size: 18, color: Colors.grey),
      ),
    );
  }
}

/// Relative wording for recent alerts, falling back to a plain date.
String _formatTimestamp(DateTime? timestamp) {
  if (timestamp == null) return 'Just now';

  final Duration age = DateTime.now().difference(timestamp);
  if (age.isNegative || age.inMinutes < 1) return 'Just now';
  if (age.inMinutes < 60) {
    return '${age.inMinutes} minute${age.inMinutes == 1 ? '' : 's'} ago';
  }
  if (age.inHours < 24) {
    return '${age.inHours} hour${age.inHours == 1 ? '' : 's'} ago';
  }
  if (age.inDays == 1) return 'Yesterday';
  if (age.inDays < 7) return '${age.inDays} days ago';

  final String day = timestamp.day.toString().padLeft(2, '0');
  final String month = timestamp.month.toString().padLeft(2, '0');
  final String hour = timestamp.hour.toString().padLeft(2, '0');
  final String minute = timestamp.minute.toString().padLeft(2, '0');
  return '$day/$month/${timestamp.year} $hour:$minute';
}
