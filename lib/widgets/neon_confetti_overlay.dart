import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/vibe_theme.dart';

/// Bounded celebratory neon confetti particle burst for wins and round-end modals.
///
/// Uses a finite 1600ms [AnimationController] so widget tests using `pumpAndSettle`
/// complete cleanly without hanging on infinite repeating animations.
class NeonConfettiOverlay extends StatefulWidget {
  const NeonConfettiOverlay({
    super.key,
    required this.isPlaying,
    this.triggerKey = 0,
    this.particleCount = 65,
    this.accentColor,
  });

  final bool isPlaying;
  final int triggerKey;
  final int particleCount;
  final Color? accentColor;

  @override
  State<NeonConfettiOverlay> createState() => _NeonConfettiOverlayState();
}

class _NeonConfettiOverlayState extends State<NeonConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_ConfettiPiece> _pieces;

  static const _palette = [
    VibeColors.electricCyan,
    VibeColors.hotMagenta,
    VibeColors.acidLime,
    VibeColors.warmGold,
    VibeColors.comingSoonViolet,
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _pieces = _generatePieces(widget.particleCount);
    if (widget.isPlaying) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant NeonConfettiOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying &&
        (!oldWidget.isPlaying || widget.triggerKey != oldWidget.triggerKey)) {
      _controller.forward(from: 0);
    }
  }

  List<_ConfettiPiece> _generatePieces(int count) {
    final rng = math.Random(42);
    return List.generate(count, (i) {
      final spreadX = (rng.nextDouble() - 0.5) * 1.5;
      final velocityY = 0.52 + rng.nextDouble() * 0.98;
      final radialAngle = (i / math.max(1, count)) * math.pi * 2;
      return _ConfettiPiece(
        startX: 0.08 + rng.nextDouble() * 0.84,
        driftX: spreadX * 0.30,
        fallSpeed: velocityY,
        size: 6 + rng.nextDouble() * 8,
        rotationSpeed: (rng.nextDouble() - 0.5) * 12,
        shapeIndex: i % 4,
        color: _palette[i % _palette.length],
        delay: rng.nextDouble() * 0.16,
        radialAngle: radialAngle,
        radialSpeed: 0.18 + rng.nextDouble() * 0.24,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.value == 0 || _controller.value == 1) {
            return const SizedBox.shrink();
          }
          return CustomPaint(
            painter: _ConfettiPainter(
              progress: _controller.value,
              pieces: _pieces,
              burstColor: widget.accentColor ?? VibeColors.warmGold,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _ConfettiPiece {
  const _ConfettiPiece({
    required this.startX,
    required this.driftX,
    required this.fallSpeed,
    required this.size,
    required this.rotationSpeed,
    required this.shapeIndex,
    required this.color,
    required this.delay,
    required this.radialAngle,
    required this.radialSpeed,
  });

  final double startX;
  final double driftX;
  final double fallSpeed;
  final double size;
  final double rotationSpeed;
  final int shapeIndex;
  final Color color;
  final double delay;
  final double radialAngle;
  final double radialSpeed;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({
    required this.progress,
    required this.pieces,
    required this.burstColor,
  });

  final double progress;
  final List<_ConfettiPiece> pieces;
  final Color burstColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Initial center radial flash & neon spark ring during the first 40% of the burst.
    if (progress < 0.42) {
      final blastT = (progress / 0.42).clamp(0.0, 1.0);
      final easeBlast = Curves.easeOutCubic.transform(blastT);
      final center = Offset(size.width * 0.5, size.height * 0.36);
      final minDim = math.min(size.width, size.height);
      final ringAlpha = (1.0 - blastT) * 0.65;
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0 * (1.0 - blastT * 0.6)
        ..color = burstColor.withValues(alpha: ringAlpha);
      canvas.drawCircle(center, minDim * (0.06 + easeBlast * 0.36), ringPaint);

      final sparkPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.6 * (1.0 - blastT * 0.5)
        ..color = VibeColors.electricCyan.withValues(alpha: ringAlpha);
      for (var i = 0; i < 12; i++) {
        final angle = (i / 12) * math.pi * 2;
        final innerR = minDim * (0.08 + easeBlast * 0.14);
        final outerR = innerR + minDim * (0.09 * (1.0 - blastT * 0.35));
        canvas.drawLine(
          center + Offset(math.cos(angle) * innerR, math.sin(angle) * innerR),
          center + Offset(math.cos(angle) * outerR, math.sin(angle) * outerR),
          sparkPaint,
        );
      }
    }

    final paint = Paint()..style = PaintingStyle.fill;
    final outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = VibeColors.borderDark;

    for (final piece in pieces) {
      final localT = ((progress - piece.delay) / (1.0 - piece.delay)).clamp(
        0.0,
        1.0,
      );
      if (localT <= 0) continue;

      final radialPop = Curves.easeOutCubic.transform(localT);
      final baseX = size.width * (piece.startX + piece.driftX * localT);
      final burstOffsetX =
          math.cos(piece.radialAngle) *
          size.width *
          piece.radialSpeed *
          radialPop *
          0.25;
      final x =
          baseX + burstOffsetX + math.sin(localT * 10 + piece.startX * 12) * 14;
      final y =
          size.height *
          (-0.08 + localT * localT * 0.96 + piece.fallSpeed * localT * 0.44);
      final opacity = (1.0 - math.pow(localT, 2.2)).clamp(0.0, 1.0).toDouble();

      paint.color = piece.color.withValues(alpha: opacity);
      outlinePaint.color = VibeColors.borderDark.withValues(alpha: opacity);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(localT * piece.rotationSpeed);

      final s = piece.size;
      if (piece.shapeIndex == 0) {
        final rect = Rect.fromCenter(
          center: Offset.zero,
          width: s,
          height: s * 0.52,
        );
        canvas.drawRect(rect, paint);
        canvas.drawRect(rect, outlinePaint);
      } else if (piece.shapeIndex == 1) {
        canvas.drawCircle(Offset.zero, s * 0.42, paint);
        canvas.drawCircle(Offset.zero, s * 0.42, outlinePaint);
      } else if (piece.shapeIndex == 2) {
        final path = Path()
          ..moveTo(0, -s * 0.55)
          ..lineTo(s * 0.45, 0)
          ..lineTo(0, s * 0.55)
          ..lineTo(-s * 0.45, 0)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, outlinePaint);
      } else {
        // Neon 4-point star sparkle.
        final inner = s * 0.22;
        final outer = s * 0.65;
        final path = Path()
          ..moveTo(0, -outer)
          ..lineTo(inner, -inner)
          ..lineTo(outer, 0)
          ..lineTo(inner, inner)
          ..lineTo(0, outer)
          ..lineTo(-inner, inner)
          ..lineTo(-outer, 0)
          ..lineTo(-inner, -inner)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, outlinePaint);
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.burstColor != burstColor;
}
