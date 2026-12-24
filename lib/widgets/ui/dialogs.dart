import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'components.dart';
import 'effects.dart';

/// The aurora banner at the top of a bottom sheet: an icon, the title, a line
/// of explanation and, optionally, [child] (for example a live total).
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    this.colors = const [AppColors.spark, Color(0xFF6366F1)],
    this.gradient = AppGradients.hero,
    this.blobs = AuroraBlob.iris,
    this.child,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// The colours of the icon tile.
  final List<Color> colors;
  final Gradient gradient;
  final List<AuroraBlob> blobs;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.lg);
    final subtitle = this.subtitle;
    final child = this.child;

    return SheenBorder(
      radius: AppRadii.lg,
      strength: 0.08,
      // Still, so a sheet never keeps the screen animating.
      child: AuroraBackground(
        animate: false,
        gradient: gradient,
        blobs: blobs,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  GradientIconTile(icon: icon, colors: colors, size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.74),
                              fontSize: 12.5,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (child != null) ...[const SizedBox(height: 14), child],
            ],
          ),
        ),
      ),
    );
  }
}

/// The scrolling body of a bottom sheet: the content keeps clear of the
/// keyboard and the system bars, and never overflows a short screen. Show the
/// sheet with `isScrollControlled: true`.
class SheetBody extends StatelessWidget {
  const SheetBody({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

/// A choice inside a bottom sheet: a coloured tile, a title, an optional
/// second line and a chevron. [selected] shows a check instead.
class SheetOption extends StatelessWidget {
  const SheetOption({
    required this.title,
    required this.onTap,
    this.icon,
    this.leading,
    this.colors = AppColors.iris,
    this.subtitle,
    this.danger = false,
    this.selected = false,
    super.key,
  }) : assert(icon != null || leading != null);

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Replaces the icon tile, for example with a category badge.
  final Widget? leading;
  final List<Color> colors;
  final bool danger;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final radius = BorderRadius.circular(AppRadii.md + 2);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        scale: 0.98,
        child: Material(
          color: danger
              ? AppColors.dangerSoft
              : selected
              ? AppColors.primarySoft
              : AppColors.surfaceAlt,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: danger
                  ? AppColors.danger.withValues(alpha: 0.28)
                  : selected
                  ? AppColors.primary.withValues(alpha: 0.6)
                  : AppColors.border,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  leading ??
                      GradientIconTile(
                        icon: icon!,
                        colors: danger ? AppColors.rose : colors,
                        size: 42,
                        glow: false,
                      ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: danger
                                ? AppColors.dangerText
                                : AppColors.ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.chevron_right_rounded,
                    color: danger
                        ? AppColors.dangerText
                        : selected
                        ? AppColors.primaryDeep
                        : AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The app's dialog: an aurora crown holding a glowing icon, the question, and
/// full-width buttons. [danger] colours it for something that cannot be undone.
class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.icon,
    required this.title,
    required this.confirmLabel,
    required this.onConfirm,
    this.message,
    this.content,
    this.cancelLabel = 'Cancel',
    this.onCancel,
    this.confirmIcon,
    this.danger = false,
    this.colors,
    this.showCancel = true,
    this.showClose = true,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;

  /// Shown under the message, for example a password field.
  final Widget? content;
  final String confirmLabel;

  /// Null disables the confirm button, for example while working.
  final VoidCallback? onConfirm;
  final IconData? confirmIcon;
  final String cancelLabel;

  /// Defaults to closing the dialog with `false`. Pass a callback that does
  /// nothing visible to disable cancelling while working.
  final VoidCallback? onCancel;
  final bool danger;

  /// False for a notice that only needs to be acknowledged.
  final bool showCancel;

  /// A close (X) button in the corner, which dismisses the dialog without
  /// answering it, like tapping outside. It is hidden while the dialog is
  /// working ([onConfirm] is null).
  final bool showClose;

  /// The colours of the icon; indigo, or rose when [danger].
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final tint = colors ?? (danger ? AppColors.rose : AppColors.iris);
    final message = this.message;
    final content = this.content;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: 'Dialog',
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  children: [
                    AuroraBackground(
                      animate: false,
                      // Clips the glows to the crown.
                      borderRadius: BorderRadius.zero,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: Center(
                          child: _DialogOrb(icon: icon, colors: tint),
                        ),
                      ),
                    ),
                    if (showClose && onConfirm != null)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          color: Colors.white,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 20,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (message != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.inkSoft,
                            fontSize: 14,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (content != null) ...[
                        const SizedBox(height: 16),
                        content,
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: onConfirm,
                        style: FilledButton.styleFrom(
                          backgroundColor: danger
                              ? AppColors.danger
                              : AppColors.primary,
                          minimumSize: const Size.fromHeight(50),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (confirmIcon != null) ...[
                              Icon(confirmIcon, size: 19),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                confirmLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showCancel) ...[
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed:
                              onCancel ?? () => Navigator.pop(context, false),
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            foregroundColor: AppColors.inkSoft,
                          ),
                          child: Text(cancelLabel),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The icon of an [AppDialog] inside two soft rings.
class _DialogOrb extends StatelessWidget {
  const _DialogOrb({required this.icon, required this.colors});

  final IconData icon;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    Widget ring(double size, double alpha, Widget child) => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
        border: Border.all(color: Colors.white.withValues(alpha: alpha * 2)),
      ),
      child: child,
    );

    return ring(
      100,
      0.06,
      ring(
        80,
        0.1,
        GradientIconTile(icon: icon, colors: colors, size: 56, circle: true),
      ),
    );
  }
}
