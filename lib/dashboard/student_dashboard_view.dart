import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../legal/terms_of_use.dart';
import '../models/budget.dart';
import '../models/expense.dart';
import '../models/user_profile.dart';
import '../services/budget_summary.dart';
import '../widgets/category_badge.dart';
import '../widgets/category_catalogue_builder.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/spending_status_info.dart';
import '../widgets/ui/ui.dart';

/// What the budget card at the top of the dashboard shows.
sealed class DashboardBudget {
  const DashboardBudget();
}

/// No figures to show yet: loading, an error, or no budget for this period.
class DashboardBudgetMessage extends DashboardBudget {
  const DashboardBudgetMessage(
    this.message, {
    this.actionLabel,
    this.loading = false,
  });

  final String message;
  final String? actionLabel;
  final bool loading;
}

/// The active budget and the spending recorded in its period.
class DashboardBudgetActive extends DashboardBudget {
  const DashboardBudgetActive({required this.budget, required this.summary});

  final Budget budget;
  final BudgetSummary summary;
}

/// The Student Dashboard, drawn from plain data so it does not depend on
/// Firebase. `DashboardPage` in `main.dart` streams the data and passes it in.
class StudentDashboardView extends StatelessWidget {
  const StudentDashboardView({
    required this.profile,
    required this.expenses,
    required this.budget,
    required this.unreadAlerts,
    required this.selectedNavIndex,
    required this.onAddExpense,
    required this.onOpenExpenses,
    required this.onOpenBudget,
    required this.onOpenReports,
    required this.onOpenBudgetCheck,
    required this.onOpenNotifications,
    required this.onOpenProfile,
    required this.onNavSelected,
    this.now,
    super.key,
  });

  final UserProfile profile;

  /// Newest first.
  final List<Expense> expenses;
  final DashboardBudget budget;
  final int unreadAlerts;
  final int selectedNavIndex;
  final VoidCallback onAddExpense;
  final VoidCallback onOpenExpenses;
  final VoidCallback onOpenBudget;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenBudgetCheck;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenProfile;
  final ValueChanged<int> onNavSelected;

  /// The time used for the greeting; the current time when null.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final budget = this.budget;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        extendBody: true,
        floatingActionButtonLocation: const _NavDockedFabLocation(),
        floatingActionButton: _AddButton(onPressed: onAddExpense),
        bottomNavigationBar: _FloatingNavBar(
          selectedIndex: selectedNavIndex,
          onSelected: onNavSelected,
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: 128 + bottomInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DashboardHero(
                profile: profile,
                budget: budget,
                unreadAlerts: unreadAlerts,
                now: now ?? DateTime.now(),
                onOpenNotifications: onOpenNotifications,
                onOpenProfile: onOpenProfile,
                onOpenBudget: onOpenBudget,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (budget is DashboardBudgetActive) ...[
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 250),
                        child: _BudgetStatusBanner(
                          message: budget.summary.statusMessage(
                            budget.budget.period,
                          ),
                          status: budget.summary.status,
                        ),
                      ),
                      const SizedBox(height: 26),
                    ] else
                      const SizedBox(height: 6),
                    const FadeSlideIn(
                      delay: Duration(milliseconds: 280),
                      child: RecordingReminder(),
                    ),
                    const SizedBox(height: 26),
                    const FadeSlideIn(
                      delay: Duration(milliseconds: 300),
                      child: SectionHeader(
                        'Quick Actions',
                        subtitle: 'Everything you need, one tap away',
                      ),
                    ),
                    const SizedBox(height: 14),
                    _QuickActions(
                      onAddExpense: onAddExpense,
                      onOpenExpenses: onOpenExpenses,
                      onOpenBudget: onOpenBudget,
                      onOpenReports: onOpenReports,
                    ),
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 520),
                      child: _PlanPurchaseCard(onTap: onOpenBudgetCheck),
                    ),
                    const SizedBox(height: 30),
                    const FadeSlideIn(
                      delay: Duration(milliseconds: 560),
                      child: SectionHeader(
                        'Spending Pulse',
                        subtitle: 'Tap a day to see what you spent',
                      ),
                    ),
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 600),
                      child: _SpendingPulse(
                        expenses: expenses,
                        today: now ?? DateTime.now(),
                      ),
                    ),
                    const SizedBox(height: 30),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 640),
                      child: SectionHeader(
                        'Recent Transactions',
                        subtitle: expenses.isEmpty
                            ? null
                            : 'Your latest ${expenses.length < 5 ? expenses.length : 5} purchases',
                        actionLabel: 'See all',
                        onAction: onOpenExpenses,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 680),
                      child: _RecentTransactions(
                        expenses: expenses,
                        onAddExpense: onAddExpense,
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _Footer(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- hero

class _DashboardHero extends StatelessWidget {
  const _DashboardHero({
    required this.profile,
    required this.budget,
    required this.unreadAlerts,
    required this.now,
    required this.onOpenNotifications,
    required this.onOpenProfile,
    required this.onOpenBudget,
  });

  final UserProfile profile;
  final DashboardBudget budget;
  final int unreadAlerts;
  final DateTime now;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenBudget;

  String get _firstName {
    final display = profile.displayName.trim();
    if (display.isNotEmpty) return display.split(RegExp(r'\s+')).first;
    if (profile.username.isNotEmpty) return profile.username;
    final email = profile.email.trim();
    if (email.contains('@')) return email.split('@').first;
    return 'there';
  }

  @override
  Widget build(BuildContext context) {
    return AuroraBackground(
      borderRadius: const BorderRadius.vertical(
        bottom: Radius.circular(AppRadii.hero),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeSlideIn(
                offset: const Offset(0, -12),
                child: Row(
                  children: [
                    Tooltip(
                      message: 'My account',
                      child: Pressable(
                        onTap: onOpenProfile,
                        child: _AvatarRing(profile: profile),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  greetingFor(now),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.waving_hand_rounded,
                                size: 15,
                                color: AppColors.gold,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _firstName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // UCD019: unread budget alerts are counted on the bell so a
                    // student notices one even if the device notification was
                    // missed or the permission was denied.
                    Badge.count(
                      count: unreadAlerts,
                      isLabelVisible: unreadAlerts > 0,
                      offset: const Offset(-2, 2),
                      child: GlassIconButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Notifications',
                        onPressed: onOpenNotifications,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              FadeSlideIn(
                delay: const Duration(milliseconds: 120),
                child: switch (budget) {
                  // Tilts towards the finger while touched.
                  DashboardBudgetActive active => TiltOnTouch(
                    child: _ActiveBudgetCard(
                      budget: active.budget,
                      summary: active.summary,
                      now: now,
                    ),
                  ),
                  DashboardBudgetMessage note => _BudgetMessageCard(
                    message: note.message,
                    actionLabel: note.actionLabel,
                    loading: note.loading,
                    onAction: onOpenBudget,
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarRing extends StatelessWidget {
  const _AvatarRing({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: [
                AppColors.spark,
                AppColors.lilac,
                AppColors.pink,
                AppColors.spark,
              ],
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.night,
            ),
            child: ProfileAvatar(
              profile: profile,
              radius: 23,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              foregroundColor: Colors.white,
            ),
          ),
        ),
        Positioned(
          right: 1,
          bottom: 1,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: AppColors.spark,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.night, width: 2.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActiveBudgetCard extends StatelessWidget {
  const _ActiveBudgetCard({
    required this.budget,
    required this.summary,
    required this.now,
  });

  final Budget budget;
  final BudgetSummary summary;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final status = summary.status;
    final ringColors = switch (status) {
      SpendingStatus.safe => const [AppColors.lilac, AppColors.spark],
      SpendingStatus.warning => const [Color(0xFFFDE68A), Color(0xFFF59E0B)],
      SpendingStatus.exceeded => const [Color(0xFFFDA4AF), Color(0xFFF43F5E)],
    };
    final remaining = summary.remaining;

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 14,
                      color: AppColors.spark,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${budget.period.label} budget'.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              StatusPill(
                label: status.label,
                color: spendingStatusColor(status),
                icon: spendingStatusIcon(status),
                solid: true,
                dense: true,
              ),
              SizedBox(
                width: 34,
                height: 34,
                child: IconButton(
                  tooltip: 'What does this status mean?',
                  padding: EdgeInsets.zero,
                  onPressed: () => showSpendingStatusInfo(context),
                  icon: Icon(
                    Icons.info_outline_rounded,
                    size: 19,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spent so far',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AnimatedAmount(
                        value: summary.totalSpent,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 33,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'of RM ${formatMoney(budget.amount)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              BudgetRing(
                // Clamped at 100%; the label inside shows the real figure.
                progress: summary.progress,
                size: 102,
                strokeWidth: 10,
                colors: ringColors,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${summary.roundedPercentUsed}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    Text(
                      'used',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _HeroStat(
                    icon: remaining >= 0
                        ? Icons.account_balance_wallet_rounded
                        : Icons.trending_up_rounded,
                    label: remaining >= 0 ? 'Remaining' : 'Over budget',
                    value: 'RM ${formatMoney(remaining.abs())}',
                  ),
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _HeroStat(
                    icon: Icons.hourglass_bottom_rounded,
                    label: 'This period',
                    value: budgetDaysLeftLabel(budget, now),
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

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.spark),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BudgetMessageCard extends StatelessWidget {
  const _BudgetMessageCard({
    required this.message,
    required this.actionLabel,
    required this.loading,
    required this.onAction,
  });

  final String message;
  final String? actionLabel;
  final bool loading;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (loading)
                const SizedBox(
                  width: 46,
                  height: 46,
                  child: Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: AppColors.spark,
                    ),
                  ),
                )
              else
                const GradientIconTile(
                  icon: Icons.savings_rounded,
                  colors: [AppColors.spark, AppColors.lilac],
                  size: 46,
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  loading ? 'Getting things ready' : 'Plan your spending',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            Pressable(
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(40),
                child: InkWell(
                  borderRadius: BorderRadius.circular(40),
                  onTap: onAction,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actionLabel!,
                          style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: AppColors.primaryDark,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- body

/// The status sentence under the hero, coloured like the status chip.
class _BudgetStatusBanner extends StatelessWidget {
  const _BudgetStatusBanner({required this.message, required this.status});

  final String message;
  final SpendingStatus status;

  @override
  Widget build(BuildContext context) {
    final color = spendingStatusColor(status);

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(
        children: [
          GradientIconTile(
            icon: spendingStatusIcon(status),
            colors: spendingStatusGradient(status),
            size: 42,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  switch (status) {
                    SpendingStatus.safe => 'Looking good',
                    SpendingStatus.warning => 'Heads up',
                    SpendingStatus.exceeded => 'Budget exceeded',
                  },
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 13.5,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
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

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onAddExpense,
    required this.onOpenExpenses,
    required this.onOpenBudget,
    required this.onOpenReports,
  });

  final VoidCallback onAddExpense;
  final VoidCallback onOpenExpenses;
  final VoidCallback onOpenBudget;
  final VoidCallback onOpenReports;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _QuickAction(
        icon: Icons.add_card_rounded,
        title: 'Add Expense',
        subtitle: 'Record a purchase',
        colors: AppColors.iris,
        onTap: onAddExpense,
      ),
      _QuickAction(
        icon: Icons.receipt_long_rounded,
        title: 'Expenses List',
        subtitle: 'Search and filter',
        colors: AppColors.fuchsia,
        onTap: onOpenExpenses,
      ),
      _QuickAction(
        icon: Icons.savings_rounded,
        title: 'Budget',
        subtitle: 'Weekly or monthly',
        colors: AppColors.amber,
        onTap: onOpenBudget,
      ),
      _QuickAction(
        icon: Icons.insights_rounded,
        title: 'Reports',
        subtitle: 'Charts and exports',
        colors: AppColors.sky,
        onTap: onOpenReports,
      ),
    ];

    Widget animated(int index) => FadeSlideIn(
      delay: Duration(milliseconds: 340 + index * 70),
      child: tiles[index],
    );

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: animated(0)),
            const SizedBox(width: 14),
            Expanded(child: animated(1)),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: animated(2)),
            const SizedBox(width: 14),
            Expanded(child: animated(3)),
          ],
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    final accent = dark ? colors.first : colors.last;

    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: SoftCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: Stack(
            children: [
              // A pool of the tile's own colour lights the top-right corner,
              // like light through tinted glass.
              Positioned(
                right: -46,
                top: -46,
                child: IgnorePointer(
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          colors.last.withValues(alpha: dark ? 0.32 : 0.13),
                          colors.last.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GradientIconTile(icon: icon, colors: colors, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.last.withValues(alpha: dark ? 0.2 : 0.1),
                    border: Border.all(
                      color: accent.withValues(alpha: dark ? 0.28 : 0.16),
                    ),
                  ),
                  child: Icon(
                    Icons.north_east_rounded,
                    size: 15,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last seven days as a small bar chart. Tapping a day shows its total;
/// today is selected at first. One series, so there is no legend: the title
/// names it.
class _SpendingPulse extends StatefulWidget {
  const _SpendingPulse({required this.expenses, required this.today});

  final List<Expense> expenses;
  final DateTime today;

  @override
  State<_SpendingPulse> createState() => _SpendingPulseState();
}

class _SpendingPulseState extends State<_SpendingPulse> {
  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  int _selected = 6;

  @override
  Widget build(BuildContext context) {
    final today = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    final days = [
      for (var offset = 6; offset >= 0; offset--)
        today.subtract(Duration(days: offset)),
    ];
    final firstDay = days.first;
    final previousStart = firstDay.subtract(const Duration(days: 7));

    final totals = List<double>.filled(7, 0);
    var previousTotal = 0.0;
    for (final expense in widget.expenses) {
      final day = DateTime(
        expense.dateTime.year,
        expense.dateTime.month,
        expense.dateTime.day,
      );
      final index = day.difference(firstDay).inDays;
      if (index >= 0 && index < 7) {
        totals[index] += expense.totalAmount;
      } else if (!day.isBefore(previousStart) && day.isBefore(firstDay)) {
        previousTotal += expense.totalAmount;
      }
    }

    final weekTotal = totals.fold<double>(0, (sum, value) => sum + value);
    final peak = totals.fold<double>(
      0,
      (max, value) => value > max ? value : max,
    );
    final change = previousTotal <= 0
        ? null
        : (weekTotal - previousTotal) / previousTotal * 100;
    final selectedDay = days[_selected];

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Last 7 days',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'RM ${formatMoney(weekTotal)} spent  ·  '
                      'RM ${formatMoney(weekTotal / 7)} a day',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (change != null) _ChangeChip(percent: change),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 132,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var index = 0; index < 7; index++)
                  Expanded(
                    child: _PulseBar(
                      label: _weekdays[days[index].weekday - 1],
                      value: totals[index],
                      share: peak <= 0 ? 0 : totals[index] / peak,
                      selected: index == _selected,
                      isToday: index == 6,
                      onTap: () => setState(() => _selected = index),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
            child: Row(
              children: [
                Icon(Icons.touch_app_rounded, size: 16, color: AppColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _selected == 6
                        ? 'Today'
                        : '${_weekdayNames[selectedDay.weekday - 1]}, '
                              '${selectedDay.day}/${selectedDay.month}',
                    style: TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'RM ${formatMoney(totals[_selected])}',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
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

/// Spending this week compared with the week before, with an arrow so the
/// direction never depends on colour.
class _ChangeChip extends StatelessWidget {
  const _ChangeChip({required this.percent});

  final double percent;

  @override
  Widget build(BuildContext context) {
    final up = percent >= 0;
    return Tooltip(
      message: 'Compared with the 7 days before',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              up ? Icons.north_east_rounded : Icons.south_east_rounded,
              size: 14,
              color: AppColors.inkSoft,
            ),
            const SizedBox(width: 4),
            Text(
              '${percent.abs().round()}%',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One day of the pulse chart: a thin rounded bar that grows in, with its
/// weekday underneath. The whole column is the tap target.
class _PulseBar extends StatelessWidget {
  const _PulseBar({
    required this.label,
    required this.value,
    required this.share,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final String label;
  final double value;
  final double share;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label RM ${formatMoney(value)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Empty days keep a short stub so the baseline reads as a row.
                  final height = 6 + (constraints.maxHeight - 6) * share;
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 6, end: height),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (context, animated, _) => AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 18,
                        height: animated,
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                            bottom: Radius.circular(3),
                          ),
                          gradient: selected
                              ? LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [
                                    AppColors.primaryDeep,
                                    AppColors.violetBright,
                                  ],
                                )
                              : null,
                          color: selected
                              ? null
                              : AppColors.isDark
                              ? AppColors.surfaceHigh
                              : const Color(0xFFDCE0FB),
                          boxShadow: selected
                              ? AppShadows.glow(
                                  AppColors.violetBright,
                                  strength: 0.35,
                                )
                              : null,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.ink : AppColors.muted,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isToday ? AppColors.primary : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wide aurora card leading to Check Purchase Budget, straight under the
/// quick actions: it is the question a student asks before buying.
class _PlanPurchaseCard extends StatelessWidget {
  const _PlanPurchaseCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.lg);

    return Semantics(
      button: true,
      label: 'Check purchase budget',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: AppShadows.glow(AppColors.violetBright, strength: 0.3),
          ),
          child: SheenBorder(
            radius: AppRadii.lg,
            strength: 0.1,
            child: AuroraBackground(
              borderRadius: radius,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: radius,
                  splashColor: Colors.white.withValues(alpha: 0.1),
                  highlightColor: Colors.white.withValues(alpha: 0.04),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const GradientIconTile(
                          icon: Icons.shopping_cart_checkout_rounded,
                          colors: [AppColors.spark, Color(0xFF6366F1)],
                          size: 52,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'BEFORE YOU BUY',
                                style: TextStyle(
                                  color: AppColors.spark.withValues(alpha: 0.9),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                'Check purchase budget',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Plan a shopping list and see if it fits '
                                'your budget.',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 12.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [AppColors.spark, AppColors.lilac],
                            ),
                            boxShadow: AppShadows.glow(
                              AppColors.spark,
                              strength: 0.35,
                            ),
                          ),
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            color: AppColors.night,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentTransactions extends StatelessWidget {
  const _RecentTransactions({
    required this.expenses,
    required this.onAddExpense,
  });

  final List<Expense> expenses;
  final VoidCallback onAddExpense;

  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) {
      return SoftCard(
        padding: EdgeInsets.zero,
        child: EmptyState(
          icon: Icons.receipt_long_rounded,
          title: 'No expenses recorded yet.',
          message: 'Your purchases will appear here as soon as you add one.',
          compact: true,
          action: FilledButton.icon(
            onPressed: onAddExpense,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add your first expense'),
          ),
        ),
      );
    }

    // The same catalogue the administrator edits, so each transaction shows
    // its category's icon.
    return CategoryCatalogueBuilder(
      builder: (context, catalogue) {
        final recent = expenses.take(5).toList();
        return SoftCard(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            children: [
              for (var index = 0; index < recent.length; index++) ...[
                if (index > 0)
                  const Divider(indent: 76, endIndent: 16, height: 1),
                FadeSlideIn(
                  delay: Duration(milliseconds: 700 + index * 70),
                  offset: const Offset(18, 0),
                  child: _TransactionTile(
                    itemName: recent[index].itemName,
                    category: recent[index].categoryName,
                    iconName: catalogue.iconNameFor(
                      categoryId: recent[index].categoryId,
                      categoryName: recent[index].categoryName,
                    ),
                    amount: recent[index].totalAmount,
                    date: recent[index].dateTime,
                    fromReceipt: recent[index].source == ExpenseSource.receipt,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.itemName,
    required this.category,
    required this.iconName,
    required this.amount,
    required this.date,
    required this.fromReceipt,
  });

  final String itemName;
  final String category;

  /// Icon name of the expense's category, from the shared catalogue.
  final String iconName;

  /// Amount actually spent on the transaction (price x quantity).
  final double amount;
  final DateTime date;
  final bool fromReceipt;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Today", "Yesterday", "22 Nov", with the year only when it is not this
  /// year.
  String get _shortDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final daysAgo = today.difference(day).inDays;
    if (daysAgo == 0) return 'Today';
    if (daysAgo == 1) return 'Yesterday';
    final label = '${date.day} ${_months[date.month - 1]}';
    return date.year == now.year ? label : '$label ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      child: Row(
        children: [
          CategoryBadge(iconName: iconName, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        itemName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: AppColors.ink,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    if (fromReceipt) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.document_scanner_rounded,
                        size: 14,
                        color: AppColors.cyan,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '$category  ·  $_shortDate',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '-RM ${formatMoney(amount)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              color: AppColors.ink,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.eco_rounded,
          size: 14,
          color: AppColors.primary.withValues(alpha: 0.6),
        ),
        const SizedBox(width: 6),
        Text(
          'Personal Shopping Tracker • UiTM Jasin',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- navigation

/// Frosted glass bar: the page scrolls underneath it, blurred.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget item(int index, IconData icon, IconData selectedIcon, String label) {
      return Expanded(
        child: _NavItem(
          icon: icon,
          selectedIcon: selectedIcon,
          label: label,
          selected: selectedIndex == index,
          onTap: () => onSelected(index),
        ),
      );
    }

    const radius = 28.0;
    final borderRadius = BorderRadius.circular(radius);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF15113D).withValues(alpha: 0.35),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: SheenBorder(
                radius: radius,
                strength: 0.09,
                child: Container(
                  height: 72,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF241D63).withValues(alpha: 0.8),
                        const Color(0xFF0E0B2A).withValues(alpha: 0.88),
                      ],
                    ),
                    borderRadius: borderRadius,
                  ),
                  child: Row(
                    children: [
                      item(0, Icons.home_outlined, Icons.home_rounded, 'Home'),
                      item(
                        1,
                        Icons.receipt_long_outlined,
                        Icons.receipt_long_rounded,
                        'Expenses',
                      ),
                      const SizedBox(width: 76),
                      item(
                        2,
                        Icons.account_balance_wallet_outlined,
                        Icons.account_balance_wallet_rounded,
                        'Budget',
                      ),
                      item(
                        3,
                        Icons.person_outline_rounded,
                        Icons.person_rounded,
                        'Profile',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.white.withValues(alpha: 0.08),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: selected ? 52 : 36,
              height: 30,
              decoration: BoxDecoration(
                gradient: selected ? AppGradients.primary : null,
                borderRadius: BorderRadius.circular(16),
                boxShadow: selected
                    ? AppShadows.glow(AppColors.violetBright, strength: 0.5)
                    : null,
              ),
              child: Icon(
                selected ? selectedIcon : icon,
                size: 22,
                color: selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The round gradient "+" in the middle of the navigation bar.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Add Expense',
      child: Pressable(
        scale: 0.92,
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppGradients.primary,
            border: Border.all(color: AppColors.background, width: 5),
            boxShadow: AppShadows.glow(AppColors.violetBright, strength: 0.5),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: const Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Puts the add button across the top edge of the floating navigation bar.
class _NavDockedFabLocation extends FloatingActionButtonLocation {
  const _NavDockedFabLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry scaffoldGeometry) {
    final fab = scaffoldGeometry.floatingActionButtonSize;
    final x = (scaffoldGeometry.scaffoldSize.width - fab.width) / 2;
    final y = scaffoldGeometry.contentBottom - fab.height * 0.42;
    return Offset(x, y);
  }
}
