import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Interactive 8-slice neon cartoon party wheel ("Vibe Spin") for deciding
/// who goes first, picking icebreakers, or adding Dominoes house challenges.
class VibeSpinSheet extends StatefulWidget {
  const VibeSpinSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const VibeSpinSheet(),
    );
  }

  @override
  State<VibeSpinSheet> createState() => _VibeSpinSheetState();
}

class _VibeSpinSheetState extends State<VibeSpinSheet>
    with SingleTickerProviderStateMixin {
  static const List<({String label, String detail, Color color})> _slices = [
    (
      label: 'HOST\nGOES 1ST',
      detail: 'The room host starts this round!',
      color: VibeColors.electricCyan,
    ),
    (
      label: 'ALL-FIVES\nROUND',
      detail: 'Turn on All-Fives bonus scoring for extra chaos!',
      color: VibeColors.warmGold,
    ),
    (
      label: 'SWAP\nSEATS',
      detail: 'Two players trade seats before dealing!',
      color: VibeColors.hotMagenta,
    ),
    (
      label: 'BLITZ\n15s',
      detail: 'Play with the 15-second Blitz Turn Timer!',
      color: VibeColors.acidLime,
    ),
    (
      label: 'YOUNGEST\nDEALS',
      detail: 'Youngest player deals & starts first!',
      color: VibeColors.comingSoonViolet,
    ),
    (
      label: 'NO\nMERCY',
      detail: 'Winner picks a playful victory chant!',
      color: VibeColors.danger,
    ),
    (
      label: 'HIGH\nDOUBLE',
      detail: 'Highest double opens the chain!',
      color: VibeColors.electricCyan,
    ),
    (
      label: 'WILD\nPICK',
      detail: 'Spin winner chooses the next party rule!',
      color: VibeColors.warmGold,
    ),
  ];

  late final AnimationController _controller;
  final math.Random _rng = math.Random();
  double _currentAngle = 0;
  double _startAngle = 0;
  double _targetAngle = 0;
  int? _winnerIndex;
  bool _isSpinning = false;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 2200),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            HapticFeedback.heavyImpact();
            setState(() {
              _isSpinning = false;
              _currentAngle = _targetAngle % (2 * math.pi);
              _winnerIndex = _computeSelectedSlice(_currentAngle);
            });
          }
        });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int _computeSelectedSlice(double angle) {
    final sliceAngle = (2 * math.pi) / _slices.length;
    // Pointer sits at top (-pi/2).
    final normalized = ((-math.pi / 2) - angle) % (2 * math.pi);
    final positive = normalized < 0 ? normalized + 2 * math.pi : normalized;
    return (positive / sliceAngle).floor() % _slices.length;
  }

  void _spin() {
    if (_isSpinning) return;
    HapticFeedback.mediumImpact();
    _startAngle = _currentAngle;
    final extraTurns = 4 + _rng.nextInt(3);
    final randomOffset = _rng.nextDouble() * 2 * math.pi;
    _targetAngle = _startAngle + (extraTurns * 2 * math.pi) + randomOffset;
    setState(() {
      _isSpinning = true;
      _winnerIndex = null;
    });
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final winner = _winnerIndex != null ? _slices[_winnerIndex!] : null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: CartoonCard(
          borderColor: VibeColors.hotMagenta,
          backgroundColor: VibeColors.bgElevated,
          glow: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text('🎡', style: TextStyle(fontSize: 24)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Vibe Spin Wheel',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: VibeColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 246,
                height: 256,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final eased = Curves.easeOutQuart.transform(
                          _controller.value,
                        );
                        final angle = _isSpinning
                            ? _startAngle + (_targetAngle - _startAngle) * eased
                            : _currentAngle;
                        return Transform.rotate(
                          angle: angle,
                          child: CustomPaint(
                            size: const Size(236, 236),
                            painter: _WheelPainter(slices: _slices),
                          ),
                        );
                      },
                    ),
                    const Positioned(
                      top: 0,
                      child: Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 40,
                        color: VibeColors.warmGold,
                      ),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: VibeColors.bgDeep,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: VibeColors.warmGold,
                          width: 3,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'VD',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.warmGold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (winner != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: winner.color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: winner.color, width: 2.5),
                  ),
                  child: Column(
                    children: [
                      Text(
                        winner.label.replaceAll('\n', ' '),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: winner.color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        winner.detail,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: VibeColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              BouncyCartoonButton(
                backgroundColor: VibeColors.hotMagenta,
                enabled: !_isSpinning,
                onPressed: _spin,
                child: Text(
                  _isSpinning ? 'SPINNING...' : 'SPIN THE VIBE WHEEL!',
                  style: const TextStyle(
                    color: VibeColors.textPrimary,
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter({required this.slices});

  final List<({String label, String detail, Color color})> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final sliceAngle = (2 * math.pi) / slices.length;

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = VibeColors.borderDark;

    for (var i = 0; i < slices.length; i++) {
      final start = i * sliceAngle;
      final slice = slices[i];
      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = slice.color;
      canvas.drawArc(rect, start, sliceAngle, true, fill);
      canvas.drawArc(rect, start, sliceAngle, true, borderPaint);

      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(start + sliceAngle / 2);
      final tp = TextPainter(
        text: TextSpan(
          text: slice.label,
          style: const TextStyle(
            fontSize: 9.5,
            height: 1.05,
            fontWeight: FontWeight.w900,
            color: VibeColors.bgDeep,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 66);
      tp.paint(canvas, Offset(radius * 0.43 - tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    final outerBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = VibeColors.borderDark;
    canvas.drawCircle(center, radius, outerBorder);
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) => false;
}
