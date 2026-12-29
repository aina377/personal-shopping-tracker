import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'add_expense_page.dart';
import 'admin/admin_dashboard_page.dart';
import 'app_routes.dart';
import 'auth/auth_gate.dart';
import 'auth/auth_widgets.dart';
import 'dashboard/student_dashboard_view.dart';
import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'models/user_profile.dart';
import 'notifications/fcm_service.dart';
import 'notifications/notification_bootstrap.dart';
import 'notifications/notification_tap_router.dart';
import 'services/budget_alert_service.dart';
import 'services/budget_service.dart';
import 'services/budget_summary.dart';
import 'services/expense_service.dart';
import 'services/fixed_expense_service.dart';
import 'widgets/category_recheck_sheet.dart';
import 'widgets/fixed_due_prompt.dart';
import 'services/notification_service.dart';
import 'services/push_notification_service.dart';
import 'widgets/ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Registers the device notification implementation. Phase 1 ships a no-op,
  // so this is safe before the notification feature exists.
  await configureNotifications();

  // Push notifications from Firebase Cloud Messaging (a tap, or a push that
  // arrives while the app is open). Never throws.
  unawaited(FcmService.instance.listen());

  // The light or dark appearance the student chose on this phone.
  await AppAppearance.instance.load();

  runApp(const PersonalShoppingTrackerApp());

  // Ask for the Android 13+ notification permission as soon as the app starts,
  // not only when the Notifications page is opened. Asked after runApp so an
  // activity exists to host the system dialog; a denial is not an error.
  unawaited(PushNotifications.instance.requestPermission());
}

class PersonalShoppingTrackerApp extends StatelessWidget {
  const PersonalShoppingTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppAppearance.instance,
      builder: (context, mode, _) => MaterialApp(
        title: 'Personal Shopping Tracker',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        // The screens switch palette at once (see AppPaletteScope), so the
        // Material widgets switch at once too instead of fading across.
        themeAnimationDuration: Duration.zero,
        builder: (context, child) =>
            AppPaletteScope(child: child ?? const SizedBox.shrink()),
        onGenerateRoute: AppRoutes.onGenerateRoute,
        home: AuthGate(
          studentBuilder: (user, profile) => DashboardPage(
            key: ValueKey(user.uid),
            user: user,
            profile: profile,
          ),
          adminBuilder: (user, profile) =>
              AdminDashboardPage(key: ValueKey(user.uid), profile: profile),
        ),
      ),
    );
  }
}

/// The Student Dashboard. This widget streams the student's data from
/// Firestore; [StudentDashboardView] draws it.
class DashboardPage extends StatefulWidget {
  const DashboardPage({required this.user, required this.profile, super.key});

  final User user;
  final UserProfile profile;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int selectedIndex = 0;

  final BudgetService _budgetService = BudgetService();
  final ExpenseService _expenseService = ExpenseService();
  final NotificationService _notificationService = NotificationService();
  late final Stream<List<Expense>> _expensesStream;
  late final Stream<List<Budget>> _budgetsStream;
  late final Stream<BudgetSettings?> _budgetSettingsStream;
  late final Stream<int> _unreadAlertsStream;

  @override
  void initState() {
    super.initState();
    _expensesStream = _expenseService.watchStudentExpenses(widget.user.uid);
    _budgetsStream = _budgetService.watchStudentBudgets(widget.user.uid);
    _budgetSettingsStream = _budgetService.watchStudentBudgetSettings(
      widget.user.uid,
    );
    _unreadAlertsStream = _notificationService.watchUnreadCount(
      widget.user.uid,
    );

    // Tell the Cloud Function which phone to send this student's alerts to.
    unawaited(FcmService.instance.registerDevice(widget.user.uid));

    // Record the fixed expenses that fell due since the app was last open.
    unawaited(_recordFixedExpenses());

    // The administrator may have added a category or keyword since the last
    // opening: offer to move past expenses that now fit it better.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_offerCategoryRecheck()),
    );

    // Tapping a budget alert in the notification tray opens the Notifications
    // page. The tap may already be waiting if it is what launched the app.
    NotificationTapRouter.instance.addListener(_openNotificationsFromTap);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _openNotificationsFromTap(),
    );
  }

  @override
  void dispose() {
    NotificationTapRouter.instance.removeListener(_openNotificationsFromTap);
    super.dispose();
  }

  /// Fixed expenses are recorded by the app, not a server, so each opening
  /// catches up on every due date that has passed. It stays quiet on failure:
  /// the next opening tries again.
  Future<void> _recordFixedExpenses() async {
    try {
      final service = FixedExpenseService();
      var recorded = 0;
      // A payment that looks like an expense the student already added is not
      // recorded until they say whether it is the same one. Each answer lets
      // the payments after it be recorded, so this goes round again.
      for (var round = 0; round < 30; round++) {
        final result = await service.recordDueAsking(widget.user.uid);
        recorded += result.recorded;
        if (result.questions.isEmpty) break;

        // Gives the dashboard a moment to appear first.
        await Future<void>.delayed(const Duration(seconds: 3));
        var closed = false;
        for (final question in result.questions) {
          if (!mounted) return;
          final answer = await showFixedDueQuestion(context, question);
          if (answer == null) {
            closed = true; // Asked again the next time the app opens.
            continue;
          }
          await service.answerDueQuestion(question, alreadyPaid: answer);
          recorded++;
        }
        if (closed) break;
      }
      if (recorded > 0) {
        await BudgetAlertService().evaluate(studentId: widget.user.uid);
      }
    } catch (_) {
      // See above.
    }
  }

  Future<void> _offerCategoryRecheck() async {
    // Gives the dashboard a moment to appear and any notification tap to open
    // its page first.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    await offerCategoryRecheck(context, studentId: widget.user.uid);
  }

  void _openNotificationsFromTap() {
    if (!mounted) return;
    if (NotificationTapRouter.instance.consume()) _openNotifications();
  }

  Future<void> _openAddExpense() async {
    final expense = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => AddExpensePage(studentId: widget.user.uid),
      ),
    );

    if (!mounted || expense == null) return;

    // Firestore StreamBuilder akan mengemas kini dashboard secara automatik.
    showAppMessage(
      context,
      expense['fixed'] == true
          ? 'Fixed expense saved successfully!'
          : 'Expense saved successfully!',
    );
  }

  Future<void> _openRoute(String routeName, {Object? arguments}) {
    return Navigator.of(context)
        .pushNamed<void>(routeName, arguments: arguments ?? widget.user.uid);
  }

  /// Opens a screen from the navigation bar, then shows Home as selected again
  /// once the student comes back.
  Future<void> _openFromNav(int index, Future<void> Function() open) async {
    setState(() => selectedIndex = index);
    await open();
    if (mounted) setState(() => selectedIndex = 0);
  }

  Future<void> _openBudget() =>
      _openFromNav(2, () => _openRoute(AppRoutes.budget));

  Future<void> _openExpenses() =>
      _openFromNav(1, () => _openRoute(AppRoutes.expenses));

  Future<void> _openBudgetCheck() => _openRoute(AppRoutes.budgetCheck);

  Future<void> _openReports() => _openRoute(AppRoutes.reports);

  Future<void> _openNotifications() => _openRoute(AppRoutes.notifications);

  Future<void> _openProfile() => _openFromNav(
    3,
    () => _openRoute(AppRoutes.profile, arguments: widget.profile),
  );

  void _onNavSelected(int index) {
    switch (index) {
      case 1:
        _openExpenses();
      case 2:
        _openBudget();
      case 3:
        _openProfile();
      default:
        setState(() => selectedIndex = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Expense>>(
      stream: _expensesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return AuroraScrollPage(
            title: 'Dashboard',
            slivers: [
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Unable to load expenses from Firebase.',
                  message: '${snapshot.error}',
                  colors: AppColors.rose,
                ),
              ),
            ],
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const BrandLoadingScreen();
        }

        final expenses = List<Expense>.of(snapshot.data ?? const <Expense>[]);

        return StreamBuilder<int>(
          stream: _unreadAlertsStream,
          builder: (context, unreadSnapshot) => _buildWithBudget(
            expenses: expenses,
            unreadAlerts: unreadSnapshot.data ?? 0,
          ),
        );
      },
    );
  }

  Widget _buildWithBudget({
    required List<Expense> expenses,
    required int unreadAlerts,
  }) {
    return StreamBuilder<List<Budget>>(
      stream: _budgetsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _view(
            expenses: expenses,
            unreadAlerts: unreadAlerts,
            budget: const DashboardBudgetMessage(
              'Unable to load your budget. Please try again.',
              actionLabel: 'Manage budget',
            ),
          );
        }

        if (!snapshot.hasData) {
          return _view(
            expenses: expenses,
            unreadAlerts: unreadAlerts,
            budget: const DashboardBudgetMessage(
              'Loading your budget...',
              loading: true,
            ),
          );
        }

        return StreamBuilder<BudgetSettings?>(
          stream: _budgetSettingsStream,
          builder: (context, settingsSnapshot) => _view(
            expenses: expenses,
            unreadAlerts: unreadAlerts,
            budget: _budgetState(
              budgets: snapshot.data!,
              settingsSnapshot: settingsSnapshot,
              expenses: expenses,
            ),
          ),
        );
      },
    );
  }

  DashboardBudget _budgetState({
    required List<Budget> budgets,
    required AsyncSnapshot<BudgetSettings?> settingsSnapshot,
    required List<Expense> expenses,
  }) {
    if (settingsSnapshot.hasError) {
      return const DashboardBudgetMessage(
        'Unable to load your active budget selection.',
        actionLabel: 'Manage budget',
      );
    }

    if (settingsSnapshot.connectionState == ConnectionState.none ||
        settingsSnapshot.connectionState == ConnectionState.waiting) {
      return const DashboardBudgetMessage(
        'Loading your active budget...',
        loading: true,
      );
    }

    final budget = Budget.activeBudgetFor(
      budgets,
      DateTime.now(),
      activeBudgetId: settingsSnapshot.data?.activeBudgetId,
    );
    if (budget == null) {
      return DashboardBudgetMessage(
        budgets.isEmpty
            ? 'You have not created a budget yet. Set a weekly or monthly target to track your spending.'
            : 'No active budget is available for the current period. Set a target to track your spending.',
        actionLabel: 'Set budget',
      );
    }

    // One shared calculation for the dashboard, the Budget page, the alerts
    // and Check Purchase Budget.
    return DashboardBudgetActive(
      budget: budget,
      summary: BudgetSummary.of(budget, expenses),
    );
  }

  Widget _view({
    required List<Expense> expenses,
    required int unreadAlerts,
    required DashboardBudget budget,
  }) {
    return StudentDashboardView(
      profile: widget.profile,
      expenses: expenses,
      budget: budget,
      unreadAlerts: unreadAlerts,
      selectedNavIndex: selectedIndex,
      onAddExpense: _openAddExpense,
      onOpenExpenses: _openExpenses,
      onOpenBudget: _openBudget,
      onOpenReports: _openReports,
      onOpenBudgetCheck: _openBudgetCheck,
      onOpenNotifications: _openNotifications,
      onOpenProfile: _openProfile,
      onNavSelected: _onNavSelected,
    );
  }
}
