import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../services/notification_service.dart';
import '../services/push_notification_service.dart';
import '../utils/expense_format.dart';
import '../widgets/ui/ui.dart';

/// UCD019 Receive Budget Alert.
///
/// Lists the budget alerts stored for the student, shows which ones are still
/// unread, and lets the student mark them as read. The alerts themselves are
/// raised by `BudgetAlertService` after an expense or budget change.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    required this.studentId,
    this.notificationsStream,
    super.key,
  });

  final String studentId;

  /// Injected only by tests and previews; the app streams the alerts from
  /// Firestore.
  final Stream<List<AppNotification>>? notificationsStream;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  /// Remembered for the lifetime of the application so the student is asked for
  /// the notification permission only once, not on every visit or rebuild.
  static bool? _deviceAlertsEnabled;

  // Created on first use, so the screen can be drawn without Firebase.
  late final NotificationService _notificationService = NotificationService();
  late final Stream<List<AppNotification>> _notificationsStream;
  bool _markingAllAsRead = false;

  @override
  void initState() {
    super.initState();
    _notificationsStream =
        widget.notificationsStream ??
        _notificationService.watchNotifications(widget.studentId);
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
      showAppMessage(
        context,
        'Unable to update this notification.\n$error',
        isError: true,
      );
    }
  }

  Future<void> _markAllAsRead() async {
    setState(() => _markingAllAsRead = true);
    try {
      await _notificationService.markAllAsRead(widget.studentId);
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        context,
        'Unable to mark the notifications as read.\n$error',
        isError: true,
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
            title: const AppPageTitle('Notifications', overline: 'Alerts'),
            actions: [
              if (hasUnread)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: IconButton.filledTonal(
                    tooltip: 'Mark all as read',
                    onPressed: _markingAllAsRead ? null : _markAllAsRead,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.primarySoft,
                      foregroundColor: AppColors.primaryDeep,
                    ),
                    icon: _markingAllAsRead
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.done_all_rounded),
                  ),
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
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Unable to load notifications. Please try again.',
          colors: AppColors.rose,
        ),
      );
    }

    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }

    final bool showPermissionHint = _deviceAlertsEnabled == false;

    if (notifications.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (showPermissionHint) const _PermissionHint(),
          const FadeSlideIn(child: _EmptyNotificationsState()),
        ],
      );
    }

    final int unreadCount = notifications
        .where((notification) => notification.isUnread)
        .length;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      itemCount: notifications.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showPermissionHint) const _PermissionHint(),
              FadeSlideIn(child: _SummaryCard(unreadCount: unreadCount)),
              const SizedBox(height: 20),
            ],
          );
        }

        final AppNotification notification = notifications[index - 1];
        return FadeSlideIn(
          key: ValueKey(notification.notificationId),
          delay: FadeSlideIn.stagger(index),
          child: _NotificationTile(
            notification: notification,
            onTap: () => _markAsRead(notification),
          ),
        );
      },
    );
  }
}

/// Unread count over the explanation of when alerts are raised.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.unreadCount});

  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return GradientHeroCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  unreadCount == 0
                      ? Icons.notifications_rounded
                      : Icons.notifications_active_rounded,
                  color: AppColors.spark,
                  size: 28,
                ),
              ),
              if (unreadCount > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF4D4F),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Text(
                      '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unreadCount == 0
                      ? 'All alerts read'
                      : '$unreadCount unread alert${unreadCount == 1 ? '' : 's'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Budget alerts are raised when your spending reaches 80% of '
                  'your budget and when it goes over.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when the student declined the Android notification permission.
class _PermissionHint extends StatelessWidget {
  const _PermissionHint();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 16),
      child: InfoBanner(
        icon: Icons.notifications_off_rounded,
        color: AppColors.warning,
        message:
            'Device notifications are turned off. Budget alerts are still '
            'recorded in this list, but they will not pop up on your phone. '
            'You can allow notifications for this app in your device '
            'settings.',
      ),
    );
  }
}

class _EmptyNotificationsState extends StatelessWidget {
  const _EmptyNotificationsState();

  @override
  Widget build(BuildContext context) {
    return const SoftCard(
      padding: EdgeInsets.zero,
      child: EmptyState(
        icon: Icons.notifications_none_rounded,
        title: 'No notifications yet.',
        message:
            'Budget alerts will appear here once your spending reaches your '
            'budget warning level.',
        colors: AppColors.cyanPair,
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
    final colors = isExceeded ? AppColors.rose : AppColors.amber;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        onTap: isUnread ? onTap : null,
        color: isUnread ? AppColors.primaryTint : AppColors.surface,
        borderColor: isUnread
            ? colors.last.withValues(alpha: 0.28)
            : AppColors.border,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GradientIconTile(
              icon: isExceeded
                  ? Icons.error_outline_rounded
                  : Icons.warning_amber_rounded,
              colors: colors,
              size: 44,
              glow: isUnread,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notification.title,
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.ink,
                            fontWeight: isUnread
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isUnread)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            gradient: AppGradients.primary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'New',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else
                        Icon(
                          Icons.done_all_rounded,
                          size: 18,
                          color: AppColors.muted,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    notification.message,
                    style: TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatTimestamp(notification.createdAt),
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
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
  return '$day/$month/${timestamp.year} ${formatClockTime(timestamp)}';
}
