import 'package:flutter/material.dart';

import 'admin/admin_category_page.dart';
import 'budget_check_page.dart';
import 'budget_page.dart';
import 'expense_list_page.dart';
import 'models/user_profile.dart';
import 'notifications/notifications_page.dart';
import 'ocr/receipt_scan_page.dart';
import 'profile/profile_page.dart';
import 'reports_page.dart';

/// Named routes for every screen reached from a dashboard.
///
/// The table is declared once here so each phase 2 feature only has to fill in
/// its own page file; no feature needs to edit `main.dart`.
class AppRoutes {
  const AppRoutes._();

  /// Argument: [UserProfile].
  static const String profile = '/profile';

  /// Argument: student UID as [String].
  static const String notifications = '/notifications';

  /// Argument: student UID as [String].
  static const String scanReceipt = '/scan-receipt';

  /// Argument: student UID as [String].
  static const String expenses = '/expenses';

  /// Argument: student UID as [String].
  static const String budget = '/budget';

  /// Argument: student UID as [String].
  static const String budgetCheck = '/budget-check';

  /// Argument: student UID as [String].
  static const String reports = '/reports';

  /// Argument: admin UID as [String].
  static const String adminCategories = '/admin/categories';

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final arguments = settings.arguments;

    switch (settings.name) {
      case profile:
        return _build(
          settings,
          (context) => ProfilePage(profile: _require<UserProfile>(arguments)),
        );
      case notifications:
        return _build(
          settings,
          (context) =>
              NotificationsPage(studentId: _require<String>(arguments)),
        );
      case scanReceipt:
        return _build(
          settings,
          (context) => ReceiptScanPage(studentId: _require<String>(arguments)),
        );
      case expenses:
        return _build(
          settings,
          (context) => ExpenseListPage(studentId: _require<String>(arguments)),
        );
      case budget:
        return _build(
          settings,
          (context) => BudgetPage(studentId: _require<String>(arguments)),
        );
      case budgetCheck:
        return _build(
          settings,
          (context) => BudgetCheckPage(studentId: _require<String>(arguments)),
        );
      case reports:
        return _build(
          settings,
          (context) => ReportsPage(studentId: _require<String>(arguments)),
        );
      case adminCategories:
        return _build(
          settings,
          (context) => AdminCategoryPage(adminId: _require<String>(arguments)),
        );
    }

    return null;
  }

  static MaterialPageRoute<dynamic> _build(
    RouteSettings settings,
    WidgetBuilder builder,
  ) {
    return MaterialPageRoute<dynamic>(builder: builder, settings: settings);
  }

  static T _require<T>(Object? arguments) {
    if (arguments is T) return arguments;
    throw ArgumentError(
      'Route argument of type $T is required but received: $arguments',
    );
  }
}
