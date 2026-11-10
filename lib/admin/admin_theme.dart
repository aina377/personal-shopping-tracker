import 'package:flutter/material.dart';

/// Brand green used across the application.
///
/// Redeclared here so the admin screens stay self-contained and do not have to
/// import `main.dart`.
const Color adminGreen = Color(0xFF547A65);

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
