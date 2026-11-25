import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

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

/// The card holding a sign-in form, floating over the aurora: white in the
/// light appearance, frosted navy glass in the dark one, where the aurora
/// glows softly through it.
class AuthCard extends StatelessWidget {
  const AuthCard({required this.child, this.compact = false, super.key});

  final Widget child;

  /// Tighter padding for short screens.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const radius = AppRadii.xl + 2;
    final borderRadius = BorderRadius.circular(radius);
    final glass = AppColors.isDark;

    final pane = Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(18, 18, 18, 16)
          : const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: BoxDecoration(
        color: glass
            ? AppColors.surface.withValues(alpha: 0.78)
            : AppColors.surface,
        borderRadius: borderRadius,
      ),
      child: child,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Stack(
        children: [
          glass
              ? SheenBorder(
                  radius: radius,
                  strength: 0.09,
                  child: ClipRRect(
                    borderRadius: borderRadius,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                      child: pane,
                    ),
                  ),
                )
              : pane,
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(child: Center(child: _CardAccent())),
          ),
        ],
      ),
    );
  }
}

/// The short gradient bar that crowns a sign-in card.
class _CardAccent extends StatelessWidget {
  const _CardAccent();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 74,
      height: 4,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.spark, AppColors.lilac, AppColors.pink],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6)),
        boxShadow: AppShadows.glow(AppColors.lilac, strength: 0.6),
      ),
    );
  }
}

/// A chip that circles the brand mark.
const _orbitIcons = [
  Icons.receipt_long_rounded,
  Icons.shopping_bag_rounded,
  Icons.notifications_rounded,
];

/// The brand mark inside a dashed orbit that small glass chips travel along.
/// [animate] is off where a widget test waits for every animation to finish.
class AuthOrbit extends StatefulWidget {
  const AuthOrbit({
    this.icon = Icons.account_balance_wallet_rounded,
    this.size = 88,
    this.chips = _orbitIcons,
    this.animate = true,
    super.key,
  });

  final IconData icon;
  final double size;
  final List<IconData> chips;
  final bool animate;

  @override
  State<AuthOrbit> createState() => _AuthOrbitState();
}

class _AuthOrbitState extends State<AuthOrbit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.animate && !reduceMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.size * 2.6;
    final height = widget.size * 1.55;
    const chip = 36.0;

    return SizedBox(
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: _controller,
        child: AuthBrandMark(icon: widget.icon, size: widget.size),
        builder: (context, mark) {
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _OrbitPainter(inset: chip / 2)),
              ),
              mark!,
              for (var index = 0; index < widget.chips.length; index++)
                () {
                  final angle =
                      (_controller.value + index / widget.chips.length) *
                          2 *
                          math.pi +
                      0.5;
                  return Positioned(
                    left:
                        (width - chip) / 2 +
                        math.cos(angle) * (width - chip) / 2,
                    top:
                        (height - chip) / 2 +
                        math.sin(angle) * (height - chip) / 2,
                    child: Container(
                      width: chip,
                      height: chip,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.night.withValues(alpha: 0.75),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        boxShadow: AppShadows.glow(
                          AppColors.lilac,
                          strength: 0.35,
                        ),
                      ),
                      child: Icon(
                        widget.chips[index],
                        size: 17,
                        color: AppColors.spark,
                      ),
                    ),
                  );
                }(),
            ],
          );
        },
      ),
    );
  }
}

/// The dashed ellipse the chips travel along.
class _OrbitPainter extends CustomPainter {
  const _OrbitPainter({required this.inset});

  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addOval((Offset.zero & size).deflate(inset));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.2);
    for (final metric in path.computeMetrics()) {
      for (var distance = 0.0; distance < metric.length; distance += 10) {
        canvas.drawPath(metric.extractPath(distance, distance + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => oldDelegate.inset != inset;
}

/// Numbered steps of a sign-up or a reset: finished ones get a tick, the
/// current one glows.
class AuthSteps extends StatelessWidget {
  const AuthSteps({required this.labels, required this.current, super.key});

  final List<String> labels;

  /// Index of the step on screen.
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < labels.length; index++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _line(index > 0, index <= current)),
                    _dot(index),
                    Expanded(
                      child: _line(index < labels.length - 1, index < current),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  labels[index],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(
                      alpha: index == current ? 1 : 0.6,
                    ),
                    fontSize: 11.5,
                    fontWeight: index == current
                        ? FontWeight.w800
                        : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _line(bool visible, bool reached) => Container(
    height: 2,
    color: !visible
        ? Colors.transparent
        : reached
        ? AppColors.spark
        : Colors.white.withValues(alpha: 0.2),
  );

  Widget _dot(int index) {
    final done = index < current;
    final active = index == current;
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? AppColors.spark
            : active
            ? Colors.white
            : Colors.white.withValues(alpha: 0.12),
        border: Border.all(
          color: Colors.white.withValues(alpha: done || active ? 0 : 0.28),
        ),
        boxShadow: active
            ? AppShadows.glow(AppColors.spark, strength: 0.6)
            : null,
      ),
      child: done
          ? const Icon(Icons.check_rounded, size: 17, color: AppColors.night)
          : Text(
              '${index + 1}',
              style: TextStyle(
                color: active ? AppColors.primaryDark : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }
}

/// Glass chips naming what the app does.
class AuthFeatureChips extends StatelessWidget {
  const AuthFeatureChips({super.key});

  @override
  Widget build(BuildContext context) {
    const features = [
      (Icons.document_scanner_rounded, 'Scan receipts'),
      (Icons.notifications_active_rounded, 'Budget alerts'),
      (Icons.insights_rounded, 'Clear reports'),
    ];

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, feature) in features.indexed) ...[
            if (index > 0) const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Row(
                children: [
                  Icon(feature.$1, size: 14, color: AppColors.spark),
                  const SizedBox(width: 6),
                  Text(
                    feature.$2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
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
                color: isError ? AppColors.dangerText : AppColors.primaryDark,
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

/// Branded splash shown while the session, the profile or the dashboard data
/// load.
class BrandLoadingScreen extends StatelessWidget {
  const BrandLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FadeSlideIn(child: AuthOrbit(size: 96)),
          const SizedBox(height: 30),
          const FadeSlideIn(
            delay: Duration(milliseconds: 120),
            child: Text(
              'Personal Shopping Tracker',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            delay: const Duration(milliseconds: 200),
            child: Text(
              'Spend smart. Stay on budget.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 36),
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.8,
              color: AppColors.spark,
            ),
          ),
        ],
      ),
    );
  }
}
