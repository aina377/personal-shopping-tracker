import 'package:flutter/material.dart';

import '../widgets/ui/ui.dart';

/// Brand indigo, from the shared design system.
const Color adminPrimary = AppColors.primary;

/// Deeper indigo for text and icons on light surfaces.
Color get adminPrimaryDeep => AppColors.primaryDeep;

/// Page background, the same cool white the student screens use.
Color get adminBackground => AppColors.background;

/// Hairline around white cards.
Color get adminBorder => AppColors.border;

/// Ink colour for headings and values.
Color get adminInk => AppColors.ink;

/// Accent of the administrator's console: a cool teal that sits on the
/// midnight header.
const Color adminAccent = Color(0xFF22D3EE);

/// White rounded card used by every admin list and panel.
BoxDecoration adminCardDecoration({double radius = AppRadii.lg}) {
  return appCardDecoration(radius: radius);
}

/// Two-line page title: "ADMINISTRATION" over the screen name.
class AdminAppBarTitle extends StatelessWidget {
  const AdminAppBarTitle(this.title, {this.light = false, super.key});

  final String title;
  final bool light;

  @override
  Widget build(BuildContext context) {
    return AppPageTitle(title, overline: 'Administration', light: light);
  }
}

/// Floating message used for every admin confirmation and error.
void showAdminMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  showAppMessage(context, message, isError: isError);
}

/// Text-field look shared by the admin forms; the colours come from the theme.
InputDecoration adminFieldDecoration({
  required String label,
  required IconData icon,
  String? hint,
  bool alignLabelWithHint = false,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    alignLabelWithHint: alignLabelWithHint,
    prefixIcon: Icon(icon),
  );
}

/// `dd/MM/yyyy HH:mm`, or a dash while a server timestamp is still pending.
String formatAdminDateTime(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month/${local.year} $hour:$minute';
}

/// `dd/MM/yyyy`, or a dash when the date is not known yet.
String formatAdminDate(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day/$month/${local.year}';
}

/// The midnight header shared by the administrator's screens.
class AdminHeader extends StatelessWidget {
  const AdminHeader({
    required this.child,
    this.radius = AppRadii.hero,
    super.key,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AuroraBackground(
      gradient: AppGradients.admin,
      blobs: AuroraBlob.midnight,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(radius)),
      child: SafeArea(bottom: false, child: child),
    );
  }
}
