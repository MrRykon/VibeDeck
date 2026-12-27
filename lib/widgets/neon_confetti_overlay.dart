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
    this.particleCount = 55,
  });

  final bool isPlaying;
  final int triggerKey;
  final int particleCount;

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
      final spreadX = (rng.nextDouble() - 0.5) * 1.4;
      final velocityY = 0.55 + rng.nextDouble() * 0.95;
      return _ConfettiPiece(
        startX: 0.1 + rng.nextDouble() * 0.8,
        driftX: spreadX * 0.28,
        fallSpeed: velocityY,
        size: 6 + rng.nextDouble() * 7,
        rotationSpeed: (rng.nextDouble() - 0.5) * 10,
        shapeIndex: i % 3,
        color: _palette[i % _palette.length],
        delay: rng.nextDouble() * 0.18,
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
  });

  final double startX;
  final double driftX;
  final double fallSpeed;
  final double size;
  final double rotationSpeed;
  final int shapeIndex;
  final Color color;
  final double delay;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({required this.progress, required this.pieces});

  final double progress;
  final List<_ConfettiPiece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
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

      final x =
          size.width * (piece.startX + piece.driftX * localT) +
          math.sin(localT * 9 + piece.startX * 12) * 14;
      final y =
          size.height *
          (-0.08 + localT * localT * 0.95 + piece.fallSpeed * localT * 0.45);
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
          height: s * 0.55,
        );
        canvas.drawRect(rect, paint);
        canvas.drawRect(rect, outlinePaint);
      } else if (piece.shapeIndex == 1) {
        canvas.drawCircle(Offset.zero, s * 0.42, paint);
        canvas.drawCircle(Offset.zero, s * 0.42, outlinePaint);
      } else {
        final path = Path()
          ..moveTo(0, -s * 0.55)
          ..lineTo(s * 0.45, 0)
          ..lineTo(0, s * 0.55)
          ..lineTo(-s * 0.45, 0)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, outlinePaint);
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
