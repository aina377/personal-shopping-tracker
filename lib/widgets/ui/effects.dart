import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// One soft glow drifting across an [AuroraBackground].
class AuroraBlob {
  const AuroraBlob({
    required this.color,
    required this.alignment,
    required this.radius,
    this.drift = const Offset(0.18, 0.12),
    this.phase = 0,
  });

  final Color color;

  /// Resting position, in [Alignment] units.
  final Alignment alignment;

  /// Radius as a share of the longest side of the area.
  final double radius;

  /// How far the glow wanders from its resting position, in [Alignment] units.
  final Offset drift;

  /// Offset in the drift cycle, 0..1, so the glows do not move in step.
  final double phase;

  /// Violet, pink and cyan glows for the student dashboard.
  static const List<AuroraBlob> iris = [
    AuroraBlob(
      color: Color(0x998B5CF6),
      alignment: Alignment(-0.95, -0.9),
      radius: 0.6,
    ),
    AuroraBlob(
      color: Color(0x66EC4899),
      alignment: Alignment(1.05, -0.3),
      radius: 0.48,
      drift: Offset(-0.22, 0.16),
      phase: 0.33,
    ),
    AuroraBlob(
      color: Color(0x5522D3EE),
      alignment: Alignment(-0.35, 1.05),
      radius: 0.62,
      drift: Offset(0.25, -0.1),
      phase: 0.66,
    ),
  ];

  /// Northern lights for the full-screen sign-in pages: violet and fuchsia
  /// with a cyan edge over a near-black base.
  static const List<AuroraBlob> night = [
    AuroraBlob(
      color: Color(0x997C3AED),
      alignment: Alignment(-1.1, -1.0),
      radius: 0.55,
      drift: Offset(0.25, 0.12),
    ),
    AuroraBlob(
      color: Color(0x5CD946EF),
      alignment: Alignment(1.15, -0.45),
      radius: 0.42,
      drift: Offset(-0.2, 0.2),
      phase: 0.3,
    ),
    AuroraBlob(
      color: Color(0x6622D3EE),
      alignment: Alignment(-0.8, 1.05),
      radius: 0.5,
      drift: Offset(0.3, -0.12),
      phase: 0.6,
    ),
    AuroraBlob(
      color: Color(0x666366F1),
      alignment: Alignment(1.1, 0.95),
      radius: 0.45,
      drift: Offset(-0.18, -0.15),
      phase: 0.85,
    ),
  ];

  /// Cyan and blue glows for the administrator's console.
  static const List<AuroraBlob> midnight = [
    AuroraBlob(
      color: Color(0x5522D3EE),
      alignment: Alignment(0.95, -0.9),
      radius: 0.62,
    ),
    AuroraBlob(
      color: Color(0x553B82F6),
      alignment: Alignment(-1.0, -0.1),
      radius: 0.55,
      drift: Offset(0.2, 0.18),
      phase: 0.4,
    ),
    AuroraBlob(
      color: Color(0x408B5CF6),
      alignment: Alignment(0.2, 1.0),
      radius: 0.65,
      drift: Offset(-0.2, -0.12),
      phase: 0.75,
    ),
  ];
}

/// A deep gradient with slowly drifting coloured glows behind [child].
///
/// [animate] is off on screens covered by widget tests that wait for every
/// animation to finish, because a drifting aurora never finishes.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({
    required this.child,
    this.gradient = AppGradients.hero,
    this.blobs = AuroraBlob.iris,
    this.animate = true,
    this.borderRadius,
    super.key,
  });

  final Widget child;
  final Gradient gradient;
  final List<AuroraBlob> blobs;
  final bool animate;
  final BorderRadius? borderRadius;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AuroraBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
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
    final background = RepaintBoundary(
      child: CustomPaint(
        painter: _AuroraPainter(
          animation: _controller,
          gradient: widget.gradient,
          blobs: widget.blobs,
        ),
        child: const SizedBox.expand(),
      ),
    );

    final content = Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: background),
        // The dot grid never moves, so it sits in its own layer and is painted
        // once instead of on every frame of the drifting glows.
        const Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _DotGridPainter()),
            ),
          ),
        ),
        widget.child,
      ],
    );

    final radius = widget.borderRadius;
    if (radius == null) return content;
    return ClipRRect(borderRadius: radius, child: content);
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.animation,
    required this.gradient,
    required this.blobs,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Gradient gradient;
  final List<AuroraBlob> blobs;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));

    final longest = math.max(size.width, size.height);
    for (final blob in blobs) {
      final angle = (animation.value + blob.phase) * 2 * math.pi;
      final alignment = Alignment(
        blob.alignment.x + blob.drift.dx * math.sin(angle),
        blob.alignment.y + blob.drift.dy * math.cos(angle),
      );
      final center = alignment.alongSize(size);
      final radius = longest * blob.radius;
      final glowRect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [blob.color, blob.color.withValues(alpha: 0)],
            stops: const [0, 1],
          ).createShader(glowRect),
      );
    }

    // A faint top highlight gives the surface some depth.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.06),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.45],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_AuroraPainter oldDelegate) =>
      oldDelegate.gradient != gradient || oldDelegate.blobs != blobs;
}

/// A fine grid of dots that fades out from the top-right corner, the kind of
/// texture premium dashboards put on their hero surfaces.
class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  static const double _gap = 20;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width, 0);
    final reach = math.max(size.width, size.height) * 0.95;
    final paint = Paint();
    for (var y = _gap / 2; y < size.height; y += _gap) {
      for (var x = _gap / 2; x < size.width; x += _gap) {
        final point = Offset(x, y);
        final fade = 1 - ((point - origin).distance / reach);
        if (fade <= 0) continue;
        paint.color = Colors.white.withValues(alpha: 0.11 * fade);
        canvas.drawCircle(point, 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter oldDelegate) => false;
}

/// A hairline that catches the light: bright at the top-left corner, almost
/// gone in the middle and faint again at the bottom-right.
class _SheenBorderPainter extends CustomPainter {
  const _SheenBorderPainter({required this.radius, required this.strength});

  final double radius;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: strength * 2.4),
            Colors.white.withValues(alpha: strength * 0.3),
            Colors.white.withValues(alpha: strength * 1.2),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_SheenBorderPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.strength != strength;
}

/// Draws the light-catching glass edge of [_SheenBorderPainter] over [child],
/// for example on the cards of the dark appearance.
class SheenBorder extends StatelessWidget {
  const SheenBorder({
    required this.child,
    required this.radius,
    this.strength = 0.06,
    super.key,
  });

  final Widget child;
  final double radius;
  final double strength;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _SheenBorderPainter(
        radius: radius,
        strength: strength,
      ),
      child: child,
    );
  }
}

/// Tilts its child in 3D towards the finger while it is touched, with a soft
/// glare following the finger, then springs back flat.
///
/// It only listens to raw pointer events, so it never competes with the
/// scroll view or with the buttons inside it.
class TiltOnTouch extends StatefulWidget {
  const TiltOnTouch({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadii.xl)),
    this.maxAngle = 0.08,
    this.glare = true,
    super.key,
  });

  final Widget child;

  /// The shape of the child, so the glare stays inside it.
  final BorderRadius borderRadius;

  /// Largest tilt in radians.
  final double maxAngle;
  final bool glare;

  @override
  State<TiltOnTouch> createState() => _TiltOnTouchState();
}

class _TiltOnTouchState extends State<TiltOnTouch> {
  Offset _tilt = Offset.zero;
  bool _touching = false;

  void _follow(PointerEvent event) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(event.position);
    setState(() {
      _touching = true;
      _tilt = Offset(
        (local.dx / box.size.width * 2 - 1).clamp(-1.0, 1.0),
        (local.dy / box.size.height * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _release(PointerEvent event) {
    setState(() {
      _touching = false;
      _tilt = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }

    return Listener(
      onPointerDown: _follow,
      onPointerMove: _follow,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: TweenAnimationBuilder<Offset>(
        tween: Tween<Offset>(begin: Offset.zero, end: _tilt),
        duration: Duration(milliseconds: _touching ? 140 : 650),
        curve: _touching ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
        builder: (context, tilt, child) {
          final transform = Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..rotateX(tilt.dy * widget.maxAngle)
            ..rotateY(-tilt.dx * widget.maxAngle);
          final strength = (tilt.distance / 1.4).clamp(0.0, 1.0);

          return Transform(
            alignment: Alignment.center,
            transform: transform,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                child!,
                if (widget.glare && strength > 0.01)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: widget.borderRadius,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(tilt.dx, tilt.dy),
                              radius: 0.95,
                              colors: [
                                Colors.white.withValues(alpha: 0.2 * strength),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A gradient ring that slowly turns around [child], with a soft glow, for
/// example around a profile photo.
class SpinningRing extends StatefulWidget {
  const SpinningRing({
    required this.child,
    this.colors = const [
      AppColors.spark,
      AppColors.lilac,
      AppColors.pink,
      AppColors.spark,
    ],
    this.thickness = 3,
    this.gap = 4,
    this.period = const Duration(seconds: 7),
    this.glow = true,
    super.key,
  });

  final Widget child;
  final List<Color> colors;
  final double thickness;

  /// Space between the ring and the child.
  final double gap;
  final Duration period;
  final bool glow;

  @override
  State<SpinningRing> createState() => _SpinningRingState();
}

class _SpinningRingState extends State<SpinningRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SpinningRingPainter(
        animation: _controller,
        colors: widget.colors,
        thickness: widget.thickness,
        glow: widget.glow,
      ),
      child: Padding(
        padding: EdgeInsets.all(widget.thickness + widget.gap),
        child: widget.child,
      ),
    );
  }
}

class _SpinningRingPainter extends CustomPainter {
  _SpinningRingPainter({
    required this.animation,
    required this.colors,
    required this.thickness,
    required this.glow,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final List<Color> colors;
  final double thickness;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - thickness) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final shader = SweepGradient(
      colors: colors,
      transform: GradientRotation(animation.value * 2 * math.pi),
    ).createShader(rect);

    if (glow) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness * 2.2
          ..shader = shader
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_SpinningRingPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.thickness != thickness ||
      oldDelegate.glow != glow;
}

/// Frosted glass: tints whatever is behind it lightly and, with [blur] above
/// zero, blurs it.
///
/// The blur is off by default: the glass sits on the smooth aurora, where a
/// blur changes nothing visible but would be recomputed on every frame of the
/// drifting background.
class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = AppRadii.xl,
    this.blur = 0,
    this.opacity = 0.12,
    this.borderOpacity = 0.2,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final double opacity;
  final double borderOpacity;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final pane = CustomPaint(
      foregroundPainter: _SheenBorderPainter(
        radius: radius,
        strength: borderOpacity,
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: opacity + 0.06),
              Colors.white.withValues(alpha: opacity * 0.4),
            ],
          ),
        ),
        child: child,
      ),
    );

    if (blur <= 0) return pane;

    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: pane,
      ),
    );
  }
}

/// Round frosted button for icons on a dark hero, for example the bell.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 46,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final button = Pressable(
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: Colors.white, size: size * 0.48),
          ),
        ),
      ),
    );

    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// Shrinks its child slightly while a finger is down, so taps feel physical.
///
/// It only listens to the pointer: the tap itself is handled by whatever is
/// inside (an [InkWell], a button), unless [onTap] is given.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    this.onTap,
    this.scale = 0.96,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (!widget.enabled || _down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    Widget child = AnimatedScale(
      scale: _down ? widget.scale : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: widget.child,
    );

    if (widget.onTap != null) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: child,
      );
    }

    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: child,
    );
  }
}

/// Fades and slides its child into place once, after [delay].
///
/// One controller covers the delay and the movement, so no timer is left
/// behind when the widget is removed early.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 560),
    this.offset = const Offset(0, 22),
    this.curve = Curves.easeOutCubic,
    super.key,
  });

  /// The delay for the [index]th item of a list, capped so long lists do not
  /// keep the student waiting.
  static Duration stagger(int index, {int stepMs = 60, int maxSteps = 8}) =>
      Duration(milliseconds: stepMs * math.min(index, maxSteps));

  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset offset;
  final Curve curve;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    final total = widget.delay + widget.duration;
    _controller = AnimationController(vsync: this, duration: total);
    final start = total.inMicroseconds == 0
        ? 0.0
        : widget.delay.inMicroseconds / total.inMicroseconds;
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1, curve: widget.curve),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isCompleted || _controller.isAnimating) return;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final value = _progress.value;
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: widget.offset * (1 - value),
            child: child,
          ),
        );
      },
    );
  }
}

/// A ringgit amount that counts up to [value], and glides to a new value when
/// it changes, for example after an expense is added.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount({
    required this.value,
    this.style,
    this.prefix = 'RM ',
    this.duration = const Duration(milliseconds: 1400),
    super.key,
  });

  final double value;
  final TextStyle? style;
  final String prefix;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: duration,
      curve: Curves.easeOutExpo,
      builder: (context, current, _) => Text(
        '$prefix${formatMoney(current)}',
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
        style: style,
      ),
    );
  }
}

/// A whole number that counts up to [value].
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 1100),
    super.key,
  });

  final int value;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, current, _) =>
          Text('${current.round()}', style: style),
    );
  }
}

/// "1,234.50": two decimals with thousands separators. Written by hand because
/// the project does not depend on `intl`.
String formatMoney(double amount) {
  final negative = amount < 0;
  final fixed = amount.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
    buffer.write(whole[i]);
  }
  return '${negative ? '-' : ''}$buffer.${parts[1]}';
}
