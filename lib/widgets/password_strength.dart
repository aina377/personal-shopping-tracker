import 'package:flutter/material.dart';

import 'ui/ui.dart';

/// How hard a password is to guess, from 0 (empty) to 4.
///
/// Advice only: the forms still accept any password Firebase accepts (six
/// characters or more). Length counts most; mixing kinds of characters adds a
/// step each.
int passwordStrength(String password) {
  if (password.isEmpty) return 0;
  if (password.length < 6) return 1;

  var score = 1;
  if (password.length >= 10) score++;
  final hasLetter = RegExp('[A-Za-z]').hasMatch(password);
  final hasDigit = RegExp('[0-9]').hasMatch(password);
  if (hasLetter && hasDigit) score++;
  final mixedCase =
      RegExp('[a-z]').hasMatch(password) && RegExp('[A-Z]').hasMatch(password);
  if (mixedCase || RegExp('[^A-Za-z0-9]').hasMatch(password)) score++;
  return score > 4 ? 4 : score;
}

/// "Too short", "Weak", "Fair", "Good" or "Strong".
String passwordStrengthLabel(String password) {
  if (password.length < 6) return 'Too short';
  return switch (passwordStrength(password)) {
    1 => 'Weak',
    2 => 'Fair',
    3 => 'Good',
    _ => 'Strong',
  };
}

/// Four bars that fill as the password in [controller] gets stronger. Takes no
/// room while the field is empty.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({required this.controller, super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final password = value.text;
        final score = passwordStrength(password);
        final dark = AppColors.isDark;
        final color = switch (score) {
          <= 1 => dark ? const Color(0xFFFB7185) : AppColors.danger,
          2 => dark ? const Color(0xFFFBBF24) : AppColors.warning,
          _ => AppColors.primaryDeep,
        };

        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          alignment: Alignment.topCenter,
          child: password.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8, left: 2, right: 2),
                  child: Row(
                    children: [
                      for (var step = 1; step <= 4; step++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            height: 5,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: step <= score ? color : AppColors.track,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      const SizedBox(width: 5),
                      SizedBox(
                        width: 66,
                        child: Text(
                          passwordStrengthLabel(password),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          style: TextStyle(
                            color: color,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
