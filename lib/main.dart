import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'add_expense_page.dart';
import 'admin/admin_dashboard_page.dart';
import 'app_routes.dart';
import 'auth/auth_gate.dart';
import 'auth/auth_service.dart';
import 'models/budget.dart';
import 'models/budget_settings.dart';
import 'models/expense.dart';
import 'models/user_profile.dart';
import 'notifications/notification_bootstrap.dart';
import 'services/budget_service.dart';
import 'services/budget_summary.dart';
import 'services/expense_service.dart';
import 'services/notification_service.dart';
import 'services/push_notification_service.dart';
import 'widgets/category_badge.dart';
import 'widgets/category_catalogue_builder.dart';
import 'widgets/profile_avatar.dart';
import 'widgets/spending_status_info.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Registers the device notification implementation. Phase 1 ships a no-op,
  // so this is safe before the notification feature exists.
  await configureNotifications();

  runApp(const PersonalShoppingTrackerApp());

  // Ask for the Android 13+ notification permission as soon as the app starts,
  // not only when the Notifications page is opened. Asked after runApp so an
  // activity exists to host the system dialog; a denial is not an error.
  unawaited(PushNotifications.instance.requestPermission());
}

const Color primaryGreen = Color(0xFF547A65);
const Color backgroundColor = Color(0xFFF7F8F5);
const Color lightGreen = Color(0xFFE2EEE5);

class PersonalShoppingTrackerApp extends StatelessWidget {
  const PersonalShoppingTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Personal Shopping Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: backgroundColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryGreen,
          surface: backgroundColor,
        ),
        fontFamily: 'Roboto',
      ),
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
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({required this.user, required this.profile, super.key});

  final User user;
  final UserProfile profile;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int selectedIndex = 0;

  final AuthService _authService = AuthService();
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Expense saved successfully!')),
    );
  }

  Future<void> _openRoute(String routeName, {Object? arguments}) {
    return Navigator.of(context)
        .pushNamed<void>(routeName, arguments: arguments ?? widget.user.uid);
  }

  Future<void> _openBudget() => _openRoute(AppRoutes.budget);

  Future<void> _openExpenses() async {
    setState(() => selectedIndex = 1);
    await _openRoute(AppRoutes.expenses);
    if (mounted) setState(() => selectedIndex = 0);
  }

  Future<void> _openBudgetCheck() => _openRoute(AppRoutes.budgetCheck);

  Future<void> _openReports() => _openRoute(AppRoutes.reports);

  Future<void> _openNotifications() => _openRoute(AppRoutes.notifications);

  Future<void> _openProfile() =>
      _openRoute(AppRoutes.profile, arguments: widget.profile);

  Future<void> _signOut() async {
    try {
      await _authService.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to sign out. Please try again.\n$error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Expense>>(
      stream: _expensesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Dashboard'),
              backgroundColor: backgroundColor,
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Unable to load expenses from Firebase.\n\n'
                  '${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(color: primaryGreen)),
          );
        }

        final expenses = List<Expense>.of(snapshot.data ?? const <Expense>[]);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: backgroundColor,
            automaticallyImplyLeading: false,
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PERSONAL SHOPPING TRACKER',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Dashboard',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            actions: [
              // The student's photo opens the account page, where it can be
              // changed.
              Tooltip(
                message: 'My account',
                child: GestureDetector(
                  onTap: _openProfile,
                  child: ProfileAvatar(profile: widget.profile, radius: 18),
                ),
              ),
              const SizedBox(width: 4),
              // UCD019: unread budget alerts are counted on the bell so a
              // student notices one even if the device notification was
              // missed or the permission was denied.
              StreamBuilder<int>(
                stream: _unreadAlertsStream,
                builder: (context, snapshot) {
                  final button = IconButton(
                    tooltip: 'Notifications',
                    onPressed: _openNotifications,
                    icon: const Icon(Icons.notifications_none),
                  );
                  final unread = snapshot.data ?? 0;

                  return unread == 0
                      ? button
                      : Badge.count(count: unread, child: button);
                },
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'signOut') {
                    _signOut();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem<String>(
                    value: 'signOut',
                    child: Row(
                      children: [
                        Icon(Icons.logout),
                        SizedBox(width: 10),
                        Text('Sign out'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildBudgetCard(expenses: expenses),
                  const SizedBox(height: 28),
                  const Text(
                    'Quick Actions',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.add_circle_outline,
                          title: 'Add Expense',
                          color: lightGreen,
                          onTap: _openAddExpense,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.receipt_long_outlined,
                          title: 'Expenses List',
                          color: const Color(0xFFE9E5F8),
                          onTap: _openExpenses,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.account_balance_wallet_outlined,
                          title: 'Budget',
                          color: const Color(0xFFFFEBD5),
                          onTap: () {
                            setState(() => selectedIndex = 2);
                            _openBudget();
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.bar_chart,
                          title: 'Reports',
                          color: const Color(0xFFDDECF5),
                          onTap: _openReports,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _openBudgetCheck,
                    icon: const Icon(Icons.shopping_cart_checkout_outlined),
                    label: const Text('Check purchase budget'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Recent Transactions',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton(
                        onPressed: _openExpenses,
                        child: const Text('See all'),
                      ),
                    ],
                  ),
                  if (expenses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('No expenses recorded yet.')),
                    )
                  else
                    // The same catalogue the administrator edits, so each
                    // transaction shows its category's icon.
                    CategoryCatalogueBuilder(
                      builder: (context, catalogue) => Column(
                        children: expenses.take(5).map((expense) {
                          return _TransactionTile(
                            itemName: expense.itemName,
                            category: expense.categoryName,
                            iconName: catalogue.iconNameFor(
                              categoryId: expense.categoryId,
                              categoryName: expense.categoryName,
                            ),
                            amount: expense.totalAmount,
                            date: expense.dateTime,
                          );
                        }).toList(),
                      ),
                    ),
                  const SizedBox(height: 20),
                  const Center(
                    child: Text(
                      'Personal Shopping Tracker • UiTM Jasin',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: selectedIndex,
            backgroundColor: const Color(0xFFEAF0EB),
            indicatorColor: const Color(0xFFCFE5D7),
            onDestinationSelected: (index) {
              setState(() => selectedIndex = index);

              if (index == 1) {
                _openExpenses();
              } else if (index == 2) {
                _openBudget();
              } else if (index == 3) {
                _openProfile();
              }
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                label: 'Expenses',
              ),
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                label: 'Budget',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                label: 'Profile',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBudgetCard({required List<Expense> expenses}) {
    return StreamBuilder<List<Budget>>(
      stream: _budgetsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _BudgetCardMessage(
            message: 'Unable to load your budget. Please try again.',
            actionLabel: 'Manage budget',
            onAction: _openBudget,
          );
        }

        if (!snapshot.hasData) {
          return const _BudgetCardMessage(message: 'Loading your budget...');
        }

        return StreamBuilder<BudgetSettings?>(
          stream: _budgetSettingsStream,
          builder: (context, settingsSnapshot) {
            if (settingsSnapshot.hasError) {
              return _BudgetCardMessage(
                message: 'Unable to load your active budget selection.',
                actionLabel: 'Manage budget',
                onAction: _openBudget,
              );
            }

            if (settingsSnapshot.connectionState == ConnectionState.none ||
                settingsSnapshot.connectionState == ConnectionState.waiting) {
              return const _BudgetCardMessage(
                message: 'Loading your active budget...',
              );
            }

            final budget = Budget.activeBudgetFor(
              snapshot.data!,
              DateTime.now(),
              activeBudgetId: settingsSnapshot.data?.activeBudgetId,
            );
            if (budget == null) {
              return _BudgetCardMessage(
                message: snapshot.data!.isEmpty
                    ? 'You have not created a budget yet. Set a weekly or monthly target to track your spending.'
                    : 'No active budget is available for the current period. Set a target to track your spending.',
                actionLabel: 'Set budget',
                onAction: _openBudget,
              );
            }

            // One shared calculation for the dashboard, the Budget page, the
            // alerts and Check Purchase Budget.
            final summary = BudgetSummary.of(budget, expenses);
            final totalSpent = summary.totalSpent;
            final remainingBudget = summary.remaining;
            final budgetStatus = summary.status.label;
            final budgetStatusColor = summary.statusColor;

            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: primaryGreen,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RM ${totalSpent.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${budget.period.label} budget',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      Text(
                        'RM ${budget.amount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LinearProgressIndicator(
                            // Clamped at 100%; the text beside it shows the
                            // real figure, for example "115% used".
                            value: summary.progress,
                            minHeight: 10,
                            backgroundColor: Colors.white38,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${summary.roundedPercentUsed}% used',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          remainingBudget >= 0
                              ? 'Remaining: RM ${remainingBudget.toStringAsFixed(2)}'
                              : 'Over budget: RM ${remainingBudget.abs().toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(25),
                        ),
                        child: Text(
                          budgetStatus,
                          style: TextStyle(
                            color: budgetStatusColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'What does this status mean?',
                        onPressed: () => showSpendingStatusInfo(context),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.info_outline,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // The same sentence the Warning / Exceeded notification
                  // uses. Safe shows it here only; it never creates a
                  // notification.
                  _BudgetStatusBanner(
                    message: summary.statusMessage(budget.period),
                    status: summary.status,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// One status sentence under the budget figures, with an icon and colour that
/// match the status chip.
class _BudgetStatusBanner extends StatelessWidget {
  const _BudgetStatusBanner({required this.message, required this.status});

  final String message;
  final SpendingStatus status;

  @override
  Widget build(BuildContext context) {
    final color = spendingStatusColor(status);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: color, width: 5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(spendingStatusIcon(status), color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF1F2A24),
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetCardMessage extends StatelessWidget {
  const _BudgetCardMessage({
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: primaryGreen,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            color: Colors.white,
            size: 32,
          ),
          const SizedBox(height: 14),
          Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: primaryGreen,
                backgroundColor: Colors.white,
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 128,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE7EAE5)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, size: 26),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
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
  });

  final String itemName;
  final String category;

  /// Icon name of the expense's category, from the shared catalogue.
  final String iconName;

  /// Amount actually spent on the transaction (price x quantity).
  final double amount;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE7EAE5)),
      ),
      child: Row(
        children: [
          CategoryBadge(iconName: iconName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  itemName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '$category • ${date.day}/${date.month}/${date.year}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '- RM ${amount.toStringAsFixed(2)}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
