import 'package:flutter/material.dart';

/// Brand green used across the application.
///
/// Redeclared here so the admin screens stay self-contained and do not have to
/// import `main.dart`.
const Color adminGreen = Color(0xFF547A65);

/// Darker end of the header gradient.
const Color adminGreenDeep = Color(0xFF3B5E4B);

/// Page background, the same cream the student screens use.
const Color adminBackground = Color(0xFFF7F8F5);

/// Hairline around white cards.
const Color adminBorder = Color(0xFFE7EAE5);

/// Ink colour for headings and values.
const Color adminInk = Color(0xFF1F2A24);

/// White rounded card used by every admin list and panel.
BoxDecoration adminCardDecoration({double radius = 20}) {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: adminBorder),
  );
}

/// Two-line page title: the app name in small caps over the screen name, the
/// same pattern the student dashboard uses.
class AdminAppBarTitle extends StatelessWidget {
  const AdminAppBarTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ADMINISTRATION',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

/// Floating snack bar with rounded corners, used for every admin message.
void showAdminMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: isError ? Colors.red.shade700 : adminGreenDeep,
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

/// Text-field look shared by the admin forms: white fill, soft border, green
/// focus ring.
InputDecoration adminFieldDecoration({
  required String label,
  required IconData icon,
  String? hint,
  bool alignLabelWithHint = false,
}) {
  OutlineInputBorder border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    labelText: label,
    hintText: hint,
    alignLabelWithHint: alignLabelWithHint,
    prefixIcon: Icon(icon),
    filled: true,
    fillColor: Colors.white,
    border: border(const Color(0xFFE0E5DE)),
    enabledBorder: border(const Color(0xFFE0E5DE)),
    focusedBorder: border(adminGreen, width: 2),
    errorBorder: border(Colors.red.shade400),
    focusedErrorBorder: border(Colors.red.shade600, width: 2),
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
