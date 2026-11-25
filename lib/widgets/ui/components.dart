import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'effects.dart';

/// The main call to action: a gradient pill with a soft coloured glow.
class GradientButton extends StatelessWidget {
  const GradientButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.gradient = AppGradients.primary,
    this.glowColor = AppColors.primary,
    this.foregroundColor = Colors.white,
    this.height = 56,
    this.radius = AppRadii.md,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Shows a spinner instead of the label, for example while signing in.
  final bool busy;
  final Gradient gradient;
  final Color glowColor;
  final Color foregroundColor;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    final borderRadius = BorderRadius.circular(radius);

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: enabled || busy ? 1 : 0.5,
        child: Pressable(
          enabled: enabled,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: borderRadius,
              boxShadow: enabled ? AppShadows.glow(glowColor) : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: enabled ? onPressed : null,
                borderRadius: borderRadius,
                splashColor: Colors.white.withValues(alpha: 0.18),
                highlightColor: Colors.white.withValues(alpha: 0.06),
                child: SizedBox(
                  height: height,
                  child: Center(
                    child: busy
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: foregroundColor,
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (icon != null) ...[
                                  Icon(icon, color: foregroundColor, size: 21),
                                  const SizedBox(width: 10),
                                ],
                                Flexible(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: foregroundColor,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.1,
                                    ),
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
      ),
    );
  }
}

/// Extended floating action button with the primary gradient and a glow.
class GradientFab extends StatelessWidget {
  const GradientFab({
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(20);

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: enabled ? 1 : 0.55,
        child: Pressable(
          enabled: enabled,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: AppGradients.primary,
              borderRadius: radius,
              boxShadow: AppShadows.glow(AppColors.primary, strength: 0.45),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onPressed,
                borderRadius: radius,
                splashColor: Colors.white.withValues(alpha: 0.18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 17,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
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
    );
  }
}

/// A small rounded label with an optional icon, for statuses and tags.
class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.color,
    this.icon,
    this.solid = false,
    this.dense = false,
    super.key,
  });

  final String label;
  final Color color;
  final IconData? icon;

  /// White background with coloured text, for use on a dark hero.
  final bool solid;
  final bool dense;

  /// A solid pill is white in both appearances, so a colour lightened for the
  /// dark appearance is deepened again to stay readable on it.
  Color get _foreground {
    if (!solid || !AppColors.isDark) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl.lightness > 0.45 ? hsl.withLightness(0.42).toColor() : color;
  }

  @override
  Widget build(BuildContext context) {
    final color = _foreground;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 9 : 12,
        vertical: dense ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: solid ? Colors.white : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(40),
        boxShadow: solid
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 13 : 15, color: color),
            SizedBox(width: dense ? 4 : 5),
          ],
          // Shrinks with an ellipsis rather than overflowing a narrow row.
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: dense ? 11 : 12.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section title with an optional "See all" style action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    this.subtitle,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.4,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(actionLabel!),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_rounded, size: 17),
              ],
            ),
          ),
      ],
    );
  }
}

/// A rounded square with a two-colour gradient, a soft glow and a white icon.
class GradientIconTile extends StatelessWidget {
  const GradientIconTile({
    required this.icon,
    required this.colors,
    this.size = 52,
    this.iconSize,
    this.circle = false,
    this.glow = true,
    super.key,
  });

  final IconData icon;
  final List<Color> colors;
  final double size;
  final double? iconSize;
  final bool circle;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(circle ? size : size * 0.34);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppGradients.pair(colors),
        borderRadius: radius,
        boxShadow: glow ? AppShadows.glow(colors.last, strength: 0.32) : null,
      ),
      child: Stack(
        children: [
          // Glossy highlight in the top-left corner.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.center,
                  colors: [
                    Colors.white.withValues(alpha: 0.35),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Icon(
              icon,
              color: Colors.white,
              size: iconSize ?? size * 0.48,
            ),
          ),
        ],
      ),
    );
  }
}

/// Friendly empty or error state: a glowing icon inside soft rings.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.colors = AppColors.iris,
    this.compact = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final List<Color> colors;

  /// Smaller version for use inside a card.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tile = compact ? 54.0 : 68.0;
    final ring = compact ? 96.0 : 128.0;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: compact ? 18 : 28,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: ring,
            height: ring,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: ring,
                  height: ring,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.last.withValues(alpha: 0.06),
                  ),
                ),
                Container(
                  width: ring * 0.76,
                  height: ring * 0.76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.last.withValues(alpha: 0.09),
                  ),
                ),
                GradientIconTile(
                  icon: icon,
                  colors: colors,
                  size: tile,
                  circle: true,
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 12 : 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 15.5 : 17.5,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 13.5,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (action != null) ...[SizedBox(height: compact ? 14 : 20), action!],
        ],
      ),
    );
  }
}

/// Rich gradient card with decorative rings, used for the headline figure of
/// a page (report total, expense amount, profile header).
class GradientHeroCard extends StatelessWidget {
  const GradientHeroCard({
    required this.child,
    this.gradient = AppGradients.card,
    this.glowColor,
    this.padding = const EdgeInsets.all(22),
    this.radius = AppRadii.xl,
    super.key,
  });

  final Widget child;
  final Gradient gradient;

  /// Defaults to the brand indigo.
  final Color? glowColor;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: AppShadows.glow(
          glowColor ?? AppColors.primaryDeep,
          strength: 0.3,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: gradient),
          child: Stack(
            // Passes the card's width on to the content, so a centred column
            // is centred in the card rather than shrink-wrapped to the left.
            fit: StackFit.passthrough,
            children: [
              const Positioned(
                right: -50,
                top: -60,
                child: DecorRing(size: 190, opacity: 0.10, stroke: 26),
              ),
              const Positioned(
                left: -40,
                bottom: -70,
                child: DecorRing(size: 160, opacity: 0.07, stroke: 30),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// A translucent ring used to decorate gradient surfaces.
class DecorRing extends StatelessWidget {
  const DecorRing({
    required this.size,
    this.opacity = 0.1,
    this.stroke = 22,
    this.color = Colors.white,
    super.key,
  });

  final double size;
  final double opacity;
  final double stroke;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: color.withValues(alpha: opacity),
            width: stroke,
          ),
        ),
      ),
    );
  }
}

/// A white card with the soft shadow. With [onTap] it ripples and presses.
class SoftCard extends StatelessWidget {
  const SoftCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
    this.radius = AppRadii.lg,
    this.color,
    this.borderColor,
    this.shadow,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// The card surface, the border and the soft shadow of the active
  /// appearance unless given.
  final Color? color;
  final Color? borderColor;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    Widget card = DecoratedBox(
      decoration: appCardDecoration(
        radius: radius,
        color: color,
        borderColor: borderColor,
        shadow: shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );

    // The glass pane of the dark appearance catches the light on its edge.
    if (color == null && AppColors.isDark) {
      card = SheenBorder(radius: radius, child: card);
    }

    if (onTap == null) return card;
    return Pressable(scale: 0.98, child: card);
  }
}

/// Tinted note with an icon, for hints and explanations.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.leading,
    this.color,
    this.background,
    super.key,
  });

  final String message;
  final IconData icon;

  /// Replaces [icon], for example with the Google logo.
  final Widget? leading;

  /// Defaults to the brand indigo.
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? AppColors.primaryDeep;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: color.withValues(alpha: 0.12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: leading == null
                  ? color.withValues(alpha: 0.12)
                  : Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: leading ?? Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                message,
                style: TextStyle(
                  color: AppColors.inkSoft,
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// App bar title with a small overline above it, for example
/// "SPENDING" over "Expenses".
class AppPageTitle extends StatelessWidget {
  const AppPageTitle(
    this.title, {
    this.overline,
    this.light = false,
    super.key,
  });

  final String title;
  final String? overline;

  /// White text, for an app bar over a gradient.
  final bool light;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (overline != null)
          Text(
            overline!.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
              color: light
                  ? Colors.white.withValues(alpha: 0.7)
                  : AppColors.primary,
            ),
          ),
        if (overline != null) const SizedBox(height: 3),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: light ? Colors.white : AppColors.ink,
          ),
        ),
      ],
    );
  }
}

/// Circular budget gauge: a gradient arc that sweeps in when it appears.
class BudgetRing extends StatelessWidget {
  const BudgetRing({
    required this.progress,
    this.size = 108,
    this.strokeWidth = 11,
    this.colors = const [AppColors.lilac, AppColors.spark],
    this.trackColor = const Color(0x2EFFFFFF),
    this.child,
    this.duration = const Duration(milliseconds: 1500),
    super.key,
  });

  /// 0..1; values outside are clamped.
  final double progress;
  final double size;
  final double strokeWidth;
  final List<Color> colors;
  final Color trackColor;
  final Widget? child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: progress.clamp(0.0, 1.0)),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => CustomPaint(
        painter: _RingPainter(
          value: value,
          strokeWidth: strokeWidth,
          colors: colors,
          trackColor: trackColor,
        ),
        child: child,
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.strokeWidth,
    required this.colors,
    required this.trackColor,
  });

  final double value;
  final double strokeWidth;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = trackColor,
    );

    if (value <= 0) return;

    const start = -math.pi / 2;
    final sweep = 2 * math.pi * value;
    // The round cap pokes out before the start of the arc; starting the
    // gradient that much earlier keeps the cap in the first colour.
    final capAngle = strokeWidth / 2 / radius;
    final shader = SweepGradient(
      colors: colors,
      endAngle: math.max(sweep + capAngle * 2, 0.01),
      transform: GradientRotation(start - capAngle),
    ).createShader(rect);

    // A blurred copy underneath makes the arc glow.
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..shader = shader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..shader = shader,
    );

    // A bright knob at the tip of the arc.
    final tip = Offset(
      center.dx + radius * math.cos(start + sweep),
      center.dy + radius * math.sin(start + sweep),
    );
    canvas.drawCircle(tip, strokeWidth * 0.32, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.colors != colors ||
      oldDelegate.trackColor != trackColor;
}

/// Thin gradient progress bar with rounded ends that fills in on appear.
class GradientProgressBar extends StatelessWidget {
  const GradientProgressBar({
    required this.value,
    required this.colors,
    this.height = 10,
    this.trackColor,
    super.key,
  });

  final double value;
  final List<Color> colors;
  final double height;

  /// The track of the active appearance unless given.
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        // Full width even inside a Column that only loosely constrains it,
        // so the track always spans the row and the fill starts on the left.
        width: double.infinity,
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(color: trackColor ?? AppColors.track),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 1200),
              curve: Curves.easeOutCubic,
              builder: (context, current, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: current,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(height),
                    gradient: LinearGradient(colors: colors),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The multicolour Google "G", drawn so no image asset is needed.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({this.size = 20, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  static const _blue = Color(0xFF4285F4);
  static const _green = Color(0xFF34A853);
  static const _yellow = Color(0xFFFBBC05);
  static const _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );

    Paint arc(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = color;

    double rad(double degrees) => degrees * math.pi / 180;

    canvas.drawArc(rect, rad(-40), rad(85), false, arc(_blue));
    canvas.drawArc(rect, rad(45), rad(90), false, arc(_green));
    canvas.drawArc(rect, rad(135), rad(75), false, arc(_yellow));
    canvas.drawArc(rect, rad(210), rad(110), false, arc(_red));

    // The crossbar of the G.
    canvas.drawRect(
      Rect.fromLTWH(
        size.width / 2,
        size.height / 2 - stroke / 2,
        size.width / 2 - stroke * 0.1,
        stroke,
      ),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_GoogleLogoPainter oldDelegate) => false;
}

/// Floating message with an icon, used for confirmations and errors on every
/// screen.
void showAppMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: isError ? const Color(0xFFB42318) : AppColors.ink,
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: isError ? Colors.white : AppColors.spark,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

/// Greeting for the time of day, used on both dashboards.
String greetingFor(DateTime now) {
  final hour = now.hour;
  if (hour >= 5 && hour < 12) return 'Good morning';
  if (hour >= 12 && hour < 18) return 'Good afternoon';
  return 'Good evening';
}

/// Small upper-case label above a group of cards, for example "ACCOUNT".
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {this.danger = false, this.trailing, super.key});

  final String text;
  final bool danger;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                color: danger ? AppColors.dangerText : AppColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Draws a dashed rounded outline over [child], for empty slots such as
/// "Add a weekly target" or "Attach receipt photo".
class DashedOutline extends StatelessWidget {
  const DashedOutline({
    required this.child,
    this.color,
    this.radius = AppRadii.lg,
    super.key,
  });

  final Widget child;

  /// The brand indigo, softened, unless given.
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashedOutlinePainter(
        color: color ?? AppColors.primary.withValues(alpha: 0.45),
        radius: radius,
      ),
      child: child,
    );
  }
}

class _DashedOutlinePainter extends CustomPainter {
  const _DashedOutlinePainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final metric in path.computeMetrics()) {
      for (var distance = 0.0; distance < metric.length; distance += 11) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutlinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
