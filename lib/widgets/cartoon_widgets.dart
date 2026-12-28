import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/player_profile.dart';
import '../theme/vibe_theme.dart';

/// Deep midnight slate background gradient with subtle corner neon glows.
class VibeScaffoldBackground extends StatelessWidget {
  const VibeScaffoldBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [VibeColors.bgDeep, VibeColors.bgElevated, Color(0xFF101426)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.9, -0.85),
                  radius: 0.9,
                  colors: [
                    VibeColors.electricCyan.withValues(alpha: 0.10),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.95, 0.8),
                  radius: 0.95,
                  colors: [
                    VibeColors.hotMagenta.withValues(alpha: 0.10),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// 2D cartoon-styled card with thick 3px rounded border, hard offset shadow,
/// and optional active neon outer glow.
class CartoonCard extends StatelessWidget {
  const CartoonCard({
    super.key,
    required this.child,
    this.borderColor = VibeColors.electricCyan,
    this.backgroundColor = VibeColors.surfaceCard,
    this.borderRadius = VibeTheme.cardRadius,
    this.borderWidth = VibeTheme.cartoonBorderWidth,
    this.padding = const EdgeInsets.all(16),
    this.glow = false,
    this.shadowOffset = const Offset(0, 5),
    this.onTap,
  });

  final Widget child;
  final Color borderColor;
  final Color backgroundColor;
  final double borderRadius;
  final double borderWidth;
  final EdgeInsetsGeometry padding;
  final bool glow;
  final Offset shadowOffset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final box = Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: [
          BoxShadow(
            color: VibeColors.borderDark,
            offset: shadowOffset,
            blurRadius: 0,
          ),
          if (glow)
            BoxShadow(
              color: borderColor.withValues(alpha: 0.34),
              blurRadius: 16,
              spreadRadius: 1,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - borderWidth),
        child: Padding(padding: padding, child: child),
      ),
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        borderRadius: radius,
        child: box,
      ),
    );
  }
}

/// Tactile bouncy 2D cartoon button with scale-down + vertical press offset
/// and haptic feedback.
class BouncyCartoonButton extends StatefulWidget {
  const BouncyCartoonButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.backgroundColor = VibeColors.electricCyan,
    this.borderColor = VibeColors.borderDark,
    this.glowColor,
    this.borderRadius = 18,
    this.borderWidth = VibeTheme.cartoonBorderWidth,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    this.height,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color borderColor;
  final Color? glowColor;
  final double borderRadius;
  final double borderWidth;
  final EdgeInsetsGeometry padding;
  final double? height;
  final bool enabled;

  @override
  State<BouncyCartoonButton> createState() => _BouncyCartoonButtonState();
}

class _BouncyCartoonButtonState extends State<BouncyCartoonButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pressAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
    );
    _pressAnim = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isInteractive => widget.enabled && widget.onPressed != null;

  void _handleTapDown(TapDownDetails _) {
    if (!_isInteractive) return;
    _controller.forward();
  }

  void _handleTapUp(TapUpDetails _) {
    if (!_isInteractive) return;
    _controller.reverse();
  }

  void _handleTapCancel() {
    _controller.reverse();
  }

  void _handleTap() {
    if (!_isInteractive) return;
    HapticFeedback.lightImpact();
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBg = _isInteractive
        ? widget.backgroundColor
        : VibeColors.surfaceLight;
    final effectiveGlow = _isInteractive
        ? (widget.glowColor ?? widget.backgroundColor)
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      onTap: _handleTap,
      child: AnimatedBuilder(
        animation: _pressAnim,
        builder: (context, child) {
          final t = _pressAnim.value;
          final scale = 1.0 - (0.045 * t);
          final translateY = 3.0 * t;
          final shadowY = 4.0 * (1.0 - t);

          return Transform.translate(
            offset: Offset(0, translateY),
            child: Transform.scale(
              scale: scale,
              child: Container(
                height: widget.height,
                padding: widget.padding,
                decoration: BoxDecoration(
                  color: effectiveBg,
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  border: Border.all(
                    color: _isInteractive
                        ? widget.borderColor
                        : VibeColors.textMuted.withValues(alpha: 0.35),
                    width: widget.borderWidth,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: VibeColors.borderDark,
                      offset: Offset(0, shadowY),
                      blurRadius: 0,
                    ),
                    if (effectiveGlow != null)
                      BoxShadow(
                        color: effectiveGlow.withValues(
                          alpha: 0.32 * (1 - 0.5 * t),
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 2),
                      ),
                  ],
                ),
                child: child,
              ),
            ),
          );
        },
        child: Center(child: widget.child),
      ),
    );
  }
}

/// Compact rounded badge pill for game status labels ("PLAYABLE", "LOCKED", etc.).
class NeonBadge extends StatelessWidget {
  const NeonBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.filled = false,
    this.glow = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool filled;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final fgColor = filled ? VibeColors.bgDeep : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color, width: 2),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.55),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fgColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
                color: fgColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thick-bordered 2D cartoon arcade chip used for floating callouts and seat reactions.
class CartoonCalloutChip extends StatelessWidget {
  const CartoonCalloutChip({
    super.key,
    required this.label,
    required this.accentColor,
    this.fontSize = 13,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final String label;
  final Color accentColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accentColor, width: 2.5),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
          BoxShadow(
            color: accentColor.withValues(alpha: 0.55),
            blurRadius: 14,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
          color: VibeColors.textPrimary,
        ),
      ),
    );
  }
}

/// Renders a preset neon-cartoon avatar inside a thick rounded cartoon badge.
class NeonAvatarBadge extends StatelessWidget {
  const NeonAvatarBadge({
    super.key,
    required this.avatar,
    this.size = 48,
    this.isActiveTurn = false,
    this.borderColorOverride,
    this.showTurnTag = false,
  });

  final PresetAvatar avatar;
  final double size;
  final bool isActiveTurn;
  final Color? borderColorOverride;
  final bool showTurnTag;

  @override
  Widget build(BuildContext context) {
    final borderColor = borderColorOverride ?? avatar.accentColor;
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: avatar.bgColor,
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(
          color: isActiveTurn ? VibeColors.electricCyan : borderColor,
          width: isActiveTurn ? 3.5 : 3.0,
        ),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
          if (isActiveTurn)
            BoxShadow(
              color: VibeColors.electricCyan.withValues(alpha: 0.65),
              blurRadius: 16,
              spreadRadius: 2,
            ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(avatar.emoji, style: TextStyle(fontSize: size * 0.52)),
    );

    if (!showTurnTag || !isActiveTurn) return badge;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        badge,
        Positioned(
          bottom: -8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: VibeColors.electricCyan,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: VibeColors.borderDark, width: 2),
            ),
            child: const Text(
              'TURN',
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
                color: VibeColors.bgDeep,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
