import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_notification.dart';
import '../services/notification_service.dart';
import '../services/push_notification_service.dart';
import '../utils/expense_format.dart';
import '../widgets/ui/ui.dart';

/// UCD019 Receive Budget Alert.
///
/// Lists the budget alerts stored for the student, grouped by month with the
/// newest first, each naming the item, category and date of the purchase that
/// raised it, and lets the student mark them as read by tapping or swiping one, or all at
/// once. The alerts themselves are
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
  _AlertFilter _filter = _AlertFilter.all;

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
        final int unreadCount = notifications
            .where((notification) => notification.isUnread)
            .length;
        final bool loaded = snapshot.hasData && !snapshot.hasError;

        return AuroraScrollPage(
          title: 'Notifications',
          overline: 'Alerts',
          trailing: unreadCount > 0 ? _markAllButton() : null,
          hero: loaded
              ? _AlertsHero(
                  unreadCount: unreadCount,
                  warnings: notifications
                      .where((n) => n.type == NotificationType.warning)
                      .length,
                  exceeded: notifications
                      .where((n) => n.type == NotificationType.exceeded)
                      .length,
                )
              : null,
          slivers: [_buildBody(snapshot, notifications, unreadCount)],
        );
      },
    );
  }

  Widget _markAllButton() {
    if (_markingAllAsRead) {
      return Container(
        width: 42,
        height: 42,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: const CircularProgressIndicator(
          strokeWidth: 2,
          color: Colors.white,
        ),
      );
    }
    return GlassIconButton(
      icon: Icons.done_all_rounded,
      tooltip: 'Mark all as read',
      size: 42,
      onPressed: _markAllAsRead,
    );
  }

  Widget _buildBody(
    AsyncSnapshot<List<AppNotification>> snapshot,
    List<AppNotification> notifications,
    int unreadCount,
  ) {
    if (snapshot.hasError) {
      return const SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Unable to load notifications. Please try again.',
          colors: AppColors.rose,
        ),
      );
    }

    if (!snapshot.hasData) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final bool showPermissionHint = _deviceAlertsEnabled == false;

    if (notifications.isEmpty) {
      return SliverList.list(
        children: [
          if (showPermissionHint) const _PermissionHint(),
          const FadeSlideIn(child: _EmptyNotificationsState()),
        ],
      );
    }

    final shown = _filter == _AlertFilter.unread
        ? notifications.where((n) => n.isUnread).toList()
        : notifications;
    final showUnreadOnly = _filter == _AlertFilter.unread;

    Widget tile(AppNotification notification, int index) => FadeSlideIn(
      key: ValueKey(notification.notificationId),
      delay: FadeSlideIn.stagger(index),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _AlertTile(
          notification: notification,
          onMarkAsRead: () => _markAsRead(notification),
        ),
      ),
    );

    var index = 0;
    return SliverList.list(
      children: [
        if (showPermissionHint) const _PermissionHint(),
        FadeSlideIn(
          child: SlidingSegmented<_AlertFilter>(
            values: _AlertFilter.values,
            selected: _filter,
            labelOf: (filter) => switch (filter) {
              _AlertFilter.all => 'All  ${notifications.length}',
              _AlertFilter.unread => 'Unread  $unreadCount',
            },
            iconOf: (filter) => switch (filter) {
              _AlertFilter.all => Icons.inbox_rounded,
              _AlertFilter.unread => Icons.mark_email_unread_rounded,
            },
            onChanged: (filter) => setState(() => _filter = filter),
          ),
        ),
        const SizedBox(height: 12),
        if (unreadCount > 0)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 16),
            child: Row(
              children: [
                Icon(
                  Icons.swipe_right_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tap an alert, or swipe it right, to mark it as read.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          const SizedBox(height: 6),
        if (showUnreadOnly && shown.isEmpty)
          const FadeSlideIn(
            child: EmptyState(
              icon: Icons.mark_email_read_rounded,
              title: 'Nothing unread.',
              message: 'Every alert has been read.',
              colors: AppColors.iris,
              compact: true,
            ),
          ),
        for (final month in NotificationMonth.group(shown)) ...[
          GroupLabel(month.label),
          const SizedBox(height: 10),
          for (final notification in month.notifications)
            tile(notification, index++),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

enum _AlertFilter { all, unread }

// --------------------------------------------------------------------- hero

/// A glowing bell that rings while alerts are unread, the unread count, and
/// the alerts by level.
class _AlertsHero extends StatelessWidget {
  const _AlertsHero({
    required this.unreadCount,
    required this.warnings,
    required this.exceeded,
  });

  final int unreadCount;
  final int warnings;
  final int exceeded;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          delay: const Duration(milliseconds: 40),
          child: Center(child: _BellOrb(unreadCount: unreadCount)),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: Column(
            children: [
              Text(
                unreadCount == 0
                    ? 'You are all caught up'
                    : '$unreadCount unread alert${unreadCount == 1 ? '' : 's'}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Budget alerts are raised when your spending reaches 80% of '
                'your budget and when it goes over.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          child: GlassFactStrip(
            facts: [
              GlassFact(
                icon: Icons.mark_email_unread_rounded,
                label: 'Unread',
                value: '$unreadCount',
              ),
              GlassFact(
                icon: Icons.warning_amber_rounded,
                label: 'Warnings',
                value: '$warnings',
              ),
              GlassFact(
                icon: Icons.error_outline_rounded,
                label: 'Exceeded',
                value: '$exceeded',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A glass orb holding the bell. With unread alerts, rings ripple out of it
/// and the bell gives a short swing every few seconds.
class _BellOrb extends StatefulWidget {
  const _BellOrb({required this.unreadCount});

  final int unreadCount;

  @override
  State<_BellOrb> createState() => _BellOrbState();
}

class _BellOrbState extends State<_BellOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_BellOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.unreadCount > 0 && !reduceMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 88.0;
    final ringing = widget.unreadCount > 0;

    return SizedBox(
      width: size * 1.7,
      height: size * 1.7,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          // The swing happens in the first fifth of each cycle.
          final swing = t < 0.2
              ? math.sin(t / 0.2 * math.pi * 4) * (1 - t / 0.2) * 0.32
              : 0.0;

          return Stack(
            alignment: Alignment.center,
            children: [
              if (ringing)
                for (final phase in const [0.0, 0.5])
                  _Ripple(progress: (t + phase) % 1, size: size),
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.22),
                      Colors.white.withValues(alpha: 0.06),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                  boxShadow: AppShadows.glow(
                    ringing ? AppColors.spark : AppColors.lilac,
                    strength: 0.35,
                  ),
                ),
                child: Transform.rotate(
                  angle: swing,
                  alignment: const Alignment(0, -0.6),
                  child: Icon(
                    ringing
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_rounded,
                    color: ringing ? AppColors.spark : Colors.white,
                    size: 40,
                  ),
                ),
              ),
              if (ringing)
                Positioned(
                  top: size * 0.35 - 2,
                  right: size * 0.35 - 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF4D4F),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.night, width: 2.5),
                    ),
                    child: Text(
                      '${widget.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                )
              else
                Positioned(
                  top: size * 0.35,
                  right: size * 0.35,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: AppColors.spark,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.night, width: 2.5),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: AppColors.night,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Ripple extends StatelessWidget {
  const _Ripple({required this.progress, required this.size});

  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scale = 1 + progress * 0.7;
    return IgnorePointer(
      child: Container(
        width: size * scale,
        height: size * scale,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.spark.withValues(alpha: 0.45 * (1 - progress)),
            width: 1.6,
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- body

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

/// One budget alert. An unread alert has a coloured edge and a "New" badge;
/// tapping it or swiping it right marks it as read.
class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.notification, required this.onMarkAsRead});

  final AppNotification notification;
  final VoidCallback onMarkAsRead;

  @override
  Widget build(BuildContext context) {
    final bool isUnread = notification.isUnread;
    final bool isExceeded = notification.type == NotificationType.exceeded;
    final colors = isExceeded ? AppColors.rose : AppColors.amber;
    final accent = isExceeded
        ? (AppColors.isDark ? const Color(0xFFFB7185) : AppColors.danger)
        : (AppColors.isDark ? const Color(0xFFFBBF24) : AppColors.warning);

    final card = SoftCard(
      onTap: isUnread ? onMarkAsRead : null,
      padding: EdgeInsets.zero,
      borderColor: isUnread ? accent.withValues(alpha: 0.4) : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The coloured edge of an unread alert.
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: isUnread ? 4 : 0,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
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
                            if (notification.periodLine != null) ...[
                              const SizedBox(height: 4),
                              _PeriodLine(notification.periodLine!),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              notification.message,
                              style: TextStyle(
                                color: isUnread
                                    ? AppColors.inkSoft
                                    : AppColors.muted,
                                fontSize: 13.5,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (notification.hasCause ||
                                notification.hasPurchase ||
                                notification.hasTopCategory) ...[
                              const SizedBox(height: 8),
                              _PurchaseDetails(notification: notification),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                StatusPill(
                                  label: isExceeded ? 'Exceeded' : 'Warning',
                                  color: accent,
                                  icon: isExceeded
                                      ? Icons.error_outline_rounded
                                      : Icons.warning_amber_rounded,
                                  dense: true,
                                ),
                                const Spacer(),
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
              ),
            ],
          ),
        ),
      ),
    );

    if (!isUnread) return card;

    return Dismissible(
      key: ValueKey('read-${notification.notificationId}'),
      direction: DismissDirection.startToEnd,
      background: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppGradients.primary),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.mark_email_read_rounded, color: Colors.white),
                  SizedBox(width: 8),
                  Text(
                    'Mark as read',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      confirmDismiss: (_) async {
        HapticFeedback.lightImpact();
        onMarkAsRead();
        // The row springs back; the live list moves it under "Earlier".
        return false;
      },
      child: card,
    );
  }
}

/// Which budget the alert is about: weekly or monthly, and its dates.
class _PeriodLine extends StatelessWidget {
  const _PeriodLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.date_range_rounded, size: 14, color: AppColors.muted),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// The purchase the alert came after, and the category that took the most of
/// the budget period. Older alerts have neither, so nothing is drawn for them.
class _PurchaseDetails extends StatelessWidget {
  const _PurchaseDetails({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: AppColors.inkSoft,
      fontSize: 13,
      height: 1.45,
      fontWeight: FontWeight.w500,
    );
    final bold = style.copyWith(
      color: AppColors.ink,
      fontWeight: FontWeight.w800,
    );
    final date = notification.expenseDate;
    final category = notification.categoryName;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.primaryDeep.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (notification.hasCause)
            Text(notification.causeText, style: style)
          else if (notification.hasPurchase)
            Text.rich(
              TextSpan(
                style: style,
                children: [
                  const TextSpan(text: 'This alert came after you saved '),
                  TextSpan(text: notification.itemName, style: bold),
                  if (category.isNotEmpty) TextSpan(text: ' ($category)'),
                  if (date != null)
                    TextSpan(text: ' on ${formatExpenseDate(date)}'),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
          if ((notification.hasCause || notification.hasPurchase) &&
              notification.hasTopCategory)
            const SizedBox(height: 4),
          if (notification.hasTopCategory)
            Text.rich(
              TextSpan(
                style: style,
                children: [
                  TextSpan(text: '${notification.topCategoryLead} '),
                  TextSpan(text: notification.topCategoryName, style: bold),
                  TextSpan(text: ', ${notification.topCategoryAmount}.'),
                ],
              ),
            ),
        ],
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
