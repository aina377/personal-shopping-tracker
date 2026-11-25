import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import 'effects.dart';

/// Height of the title bar under the status bar.
const double _barHeight = 60;

/// A page that opens on an aurora hero holding its title and headline
/// figures.
///
/// The title row is a pinned header: at rest it sits on the hero's aurora,
/// and as soon as the page scrolls it turns into a compact frosted aurora
/// bar. The top of the screen (and the white status bar icons) therefore
/// always sits on the dark aurora, and because the bar is a real pinned
/// sliver, a field scrolled into view (for example by the keyboard) is never
/// left underneath it.
class AuroraScrollPage extends StatelessWidget {
  const AuroraScrollPage({
    required this.title,
    required this.slivers,
    this.overline,
    this.trailing,
    this.hero,
    this.floatingActionButton,
    this.bottomBar,
    this.gradient = AppGradients.hero,
    this.blobs = AuroraBlob.iris,
    this.animate = true,
    this.bodyPadding = const EdgeInsets.fromLTRB(20, 24, 20, 36),
    super.key,
  });

  final String title;
  final String? overline;

  /// A glass button on the right of the title.
  final Widget? trailing;

  /// The headline content under the title, on the aurora.
  final Widget? hero;

  /// The page content under the hero, already padded by [bodyPadding].
  final List<Widget> slivers;
  final Widget? floatingActionButton;

  /// Pinned to the bottom of the screen, for example a save button.
  final Widget? bottomBar;
  final Gradient gradient;
  final List<AuroraBlob> blobs;

  /// Whether the aurora drifts. Off on forms covered by widget tests that
  /// wait for every animation to finish.
  final bool animate;
  final EdgeInsets bodyPadding;

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final padding = MediaQuery.paddingOf(context);
    final barExtent = padding.top + _barHeight;
    final back = canPop
        ? GlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: 'Back',
            size: 42,
            onPressed: () => Navigator.maybePop(context),
          )
        : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: bottomBar,
        body: CustomScrollView(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _AuroraBarDelegate(
                extent: barExtent,
                title: title,
                overline: overline,
                leading: back,
                trailing: trailing,
                gradient: gradient,
                blobs: blobs,
              ),
            ),
            SliverToBoxAdapter(
              child: _HeroArea(
                // The aurora reaches up behind the title bar, so the two
                // read as one surface while the page is at rest.
                reachUp: barExtent,
                gradient: gradient,
                blobs: blobs,
                animate: animate,
                child: hero,
              ),
            ),
            SliverPadding(
              padding: bodyPadding.copyWith(
                bottom:
                    bodyPadding.bottom +
                    (bottomBar == null ? padding.bottom : 0),
              ),
              sliver: SliverMainAxisGroup(slivers: slivers),
            ),
          ],
        ),
      ),
    );
  }
}

/// The hero content on an aurora that extends [reachUp] pixels above it,
/// behind the transparent title bar.
class _HeroArea extends StatelessWidget {
  const _HeroArea({
    required this.reachUp,
    required this.gradient,
    required this.blobs,
    required this.animate,
    required this.child,
  });

  final double reachUp;
  final Gradient gradient;
  final List<AuroraBlob> blobs;
  final bool animate;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -reachUp,
          left: 0,
          right: 0,
          bottom: 0,
          child: AuroraBackground(
            gradient: gradient,
            blobs: blobs,
            animate: animate,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(AppRadii.hero),
            ),
            child: const SizedBox.expand(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
          // Full width, so a centred hero is centred on the screen.
          child: SizedBox(width: double.infinity, child: child),
        ),
      ],
    );
  }
}

class _AuroraBarDelegate extends SliverPersistentHeaderDelegate {
  const _AuroraBarDelegate({
    required this.extent,
    required this.title,
    required this.overline,
    required this.leading,
    required this.trailing,
    required this.gradient,
    required this.blobs,
  });

  final double extent;
  final String title;
  final String? overline;
  final Widget? leading;
  final Widget? trailing;
  final Gradient gradient;
  final List<AuroraBlob> blobs;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final frosted = overlapsContent || shrinkOffset > 0;

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: frosted ? 1 : 0,
            duration: const Duration(milliseconds: 220),
            child: _FrostedAurora(gradient: gradient, blobs: blobs),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: FadeSlideIn(
              offset: const Offset(0, -10),
              child: _TitleRow(
                title: title,
                overline: overline,
                leading: leading,
                trailing: trailing,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(_AuroraBarDelegate oldDelegate) => true;
}

class _TitleRow extends StatelessWidget {
  const _TitleRow({
    required this.title,
    required this.overline,
    required this.leading,
    required this.trailing,
  });

  final String title;
  final String? overline;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        leading ?? const SizedBox(width: 42),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (overline != null) ...[
                Text(
                  overline!.toUpperCase(),
                  style: TextStyle(
                    color: AppColors.spark.withValues(alpha: 0.9),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        // Balances the back button so the title stays centred.
        trailing ?? const SizedBox(width: 42),
      ],
    );
  }
}

/// The frosted aurora behind the title bar once the page has scrolled.
class _FrostedAurora extends StatelessWidget {
  const _FrostedAurora({required this.gradient, required this.blobs});

  final Gradient gradient;
  final List<AuroraBlob> blobs;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.vertical(bottom: Radius.circular(24));

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.night.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Opacity(
            opacity: 0.94,
            child: AuroraBackground(
              gradient: gradient,
              blobs: blobs,
              animate: false,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of options with a gradient pill that slides to the chosen one, in
/// place of a plain segmented button. [onDark] draws it as glass for an
/// aurora hero.
class SlidingSegmented<T> extends StatelessWidget {
  const SlidingSegmented({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.iconOf,
    this.onDark = false,
    this.enabled = true,
    super.key,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final IconData Function(T value)? iconOf;
  final ValueChanged<T> onChanged;
  final bool onDark;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final index = values.indexOf(selected);
    final x = values.length < 2 ? 0.0 : -1 + 2 * index / (values.length - 1);

    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: onDark
            ? Colors.white.withValues(alpha: 0.1)
            : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: onDark
              ? Colors.white.withValues(alpha: 0.16)
              : AppColors.border,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(x, 0),
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutBack,
              child: FractionallySizedBox(
                widthFactor: 1 / values.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: onDark ? null : AppGradients.primary,
                    color: onDark ? Colors.white : null,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    boxShadow: AppShadows.glow(
                      onDark ? Colors.black : AppColors.violetBright,
                      strength: onDark ? 0.18 : 0.32,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              children: [
                for (final value in values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: value == selected,
                      label: labelOf(value),
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: !enabled || value == selected
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                onChanged(value);
                              },
                        child: _SegmentLabel(
                          label: labelOf(value),
                          icon: iconOf?.call(value),
                          color: value == selected
                              ? (onDark ? AppColors.primaryDark : Colors.white)
                              : (onDark
                                    ? Colors.white.withValues(alpha: 0.72)
                                    : AppColors.inkSoft),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: const Duration(milliseconds: 220),
      builder: (context, color, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One figure on a [GlassFactStrip].
class GlassFact {
  const GlassFact({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

/// A glass strip of two to four short facts, side by side, for an aurora hero.
class GlassFactStrip extends StatelessWidget {
  const GlassFactStrip({required this.facts, super.key});

  final List<GlassFact> facts;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: AppRadii.lg,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var index = 0; index < facts.length; index++) ...[
              if (index > 0) const _FactDivider(),
              Expanded(child: _Fact(fact: facts[index])),
            ],
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.fact});

  final GlassFact fact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Icon(fact.icon, size: 18, color: AppColors.spark),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              fact.value,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            fact.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.58),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _FactDivider extends StatelessWidget {
  const _FactDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}

/// A white pill button for an aurora hero, for example "Set budget".
class HeroPillButton extends StatelessWidget {
  const HeroPillButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(40),
        child: InkWell(
          borderRadius: BorderRadius.circular(40),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(icon, size: 18, color: AppColors.primaryDark),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Actions pinned to the bottom of the screen on frosted glass, for example
/// the save button of a form. Pass it as [AuroraScrollPage.bottomBar].
class FrostedActionBar extends StatelessWidget {
  const FrostedActionBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.background.withValues(alpha: 0.86),
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A frosted search field for an aurora hero.
class GlassSearchField extends StatelessWidget {
  const GlassSearchField({
    required this.controller,
    required this.hintText,
    required this.hasText,
    required this.onChanged,
    required this.onClear,
    super.key,
  });

  final TextEditingController controller;
  final String hintText;

  /// Shows the clear button.
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1.2]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: color, width: width),
        );

    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      cursorColor: AppColors.spark,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: 15,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.55),
          fontWeight: FontWeight.w500,
        ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.1),
        prefixIcon: Icon(
          Icons.search_rounded,
          color: Colors.white.withValues(alpha: 0.8),
        ),
        suffixIcon: hasText
            ? IconButton(
                tooltip: 'Clear search',
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              )
            : null,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        border: border(Colors.white.withValues(alpha: 0.18)),
        enabledBorder: border(Colors.white.withValues(alpha: 0.18)),
        focusedBorder: border(AppColors.spark, 1.6),
      ),
    );
  }
}
