import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/ui/ui.dart';

/// Full-screen aurora backdrop shared by every sign-in screen.
///
/// [animate] is turned off on the screens whose widget tests wait for all
/// animations to finish.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    required this.child,
    this.animate = true,
    this.appBar,
    super.key,
  });

  final Widget child;
  final bool animate;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.nightDeep,
        extendBodyBehindAppBar: true,
        appBar: appBar,
        body: AuroraBackground(
          animate: animate,
          gradient: AppGradients.night,
          blobs: AuroraBlob.night,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Transparent app bar with a white back arrow, for screens pushed on top of
/// the login page.
class AuthAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AuthAppBar({this.onBack, this.backEnabled = true, super.key});

  /// Defaults to popping the route.
  final VoidCallback? onBack;
  final bool backEnabled;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      toolbarHeight: kToolbarHeight,
      automaticallyImplyLeading: false,
      leadingWidth: 72,
      leading: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Center(
          child: GlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: 'Back',
            size: 44,
            onPressed: backEnabled
                ? (onBack ?? () => Navigator.of(context).maybePop())
                : null,
          ),
        ),
      ),
    );
  }
}

/// The app's mark: a glowing glass tile holding the wallet icon.
class AuthBrandMark extends StatelessWidget {
  const AuthBrandMark({
    this.icon = Icons.account_balance_wallet_rounded,
    this.size = 88,
    super.key,
  });

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final halo = size * 0.3;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Soft halo behind the tile. Positioned, so it glows past the mark
          // without taking up any room in the layout.
          Positioned(
            left: -halo,
            top: -halo,
            right: -halo,
            bottom: -halo,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.spark.withValues(alpha: 0.35),
                      AppColors.spark.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          GlassCard(
            padding: EdgeInsets.all(size * 0.14),
            radius: size * 0.34,
            opacity: 0.14,
            borderOpacity: 0.3,
            child: Container(
              width: size * 0.72,
              height: size * 0.72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * 0.24),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.spark, AppColors.lilac, AppColors.pink],
                ),
                boxShadow: AppShadows.glow(AppColors.lilac, strength: 0.5),
              ),
              child: Icon(icon, color: AppColors.night, size: size * 0.38),
            ),
          ),
          Positioned(
            right: -size * 0.04,
            top: -size * 0.04,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.spark,
              size: size * 0.24,
            ),
          ),
        ],
      ),
    );
  }
}

/// True on short screens (small phones, landscape, the widget-test surface),
/// where the sign-in pages drop the large brand mark so the form fits.
bool isCompactAuthLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 720;

/// Overline, headline and supporting line in white, centred.
class AuthHeading extends StatelessWidget {
  const AuthHeading({
    required this.title,
    this.overline,
    this.subtitle,
    this.textAlign = TextAlign.center,
    super.key,
  });

  final String title;
  final String? overline;
  final String? subtitle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final crossAxis = textAlign == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;

    return Column(
      crossAxisAlignment: crossAxis,
      children: [
        if (overline != null) ...[
          Text(
            overline!.toUpperCase(),
            textAlign: textAlign,
            style: const TextStyle(
              color: AppColors.spark,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.2,
            ),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          title,
          textAlign: textAlign,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 31,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 10),
          Text(
            subtitle!,
            textAlign: textAlign,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.74),
              fontSize: 15,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

/// The white card holding a sign-in form, floating over the aurora.
class AuthCard extends StatelessWidget {
  const AuthCard({required this.child, this.compact = false, super.key});

  final Widget child;

  /// Tighter padding for short screens.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(18, 18, 18, 16)
          : const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.xl + 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Text-field look for the sign-in forms: a soft tinted fill inside the card.
InputDecoration authFieldDecoration({
  required String label,
  required IconData icon,
  Widget? suffixIcon,
  String? helperText,
}) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    suffixIcon: suffixIcon,
    helperText: helperText,
    helperMaxLines: 2,
    fillColor: AppColors.surfaceAlt,
  );
}

/// "or continue with" divider.
class AuthDivider extends StatelessWidget {
  const AuthDivider(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Divider(color: AppColors.border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(child: Divider(color: AppColors.border)),
      ],
    );
  }
}

/// Error or confirmation message shown inside an auth card.
class AuthNotice extends StatelessWidget {
  const AuthNotice({required this.message, this.isError = false, super.key});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.danger : AppColors.primaryDeep;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: isError ? AppColors.dangerSoft : AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.mark_email_read_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError
                    ? AppColors.dangerText
                    : AppColors.primaryDark,
                fontSize: 13.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small print at the bottom of the sign-in screens.
class AuthFooter extends StatelessWidget {
  const AuthFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.lock_rounded,
          size: 13,
          color: Colors.white.withValues(alpha: 0.5),
        ),
        const SizedBox(width: 6),
        Text(
          'Secured by Firebase  •  UiTM Jasin',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
