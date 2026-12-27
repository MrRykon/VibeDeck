import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Creative 2D neon cartoon loading screen featuring cascading toppling dominoes,
/// bouncing party equalizer bars, and a multi-stop neon charge bar.
///
/// Uses a single bounded [AnimationController] so widget tests using
/// `pumpAndSettle()` complete cleanly without hanging on infinite loops.
class VibeLoadingScreen extends StatefulWidget {
  const VibeLoadingScreen({
    super.key,
    required this.onFinished,
    this.duration = const Duration(milliseconds: 1700),
    this.statusLabel,
  });

  final VoidCallback onFinished;
  final Duration duration;
  final String? statusLabel;

  @override
  State<VibeLoadingScreen> createState() => _VibeLoadingScreenState();
}

class _VibeLoadingScreenState extends State<VibeLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _completed = false;

  static const _stageMessages = [
    'Polishing the Double-Six Boneyard...',
    'Checking Hardware Device Link...',
    'Charging Neon Table — Let\'s Vibe!',
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_completed && mounted) {
          _completed = true;
          widget.onFinished();
        }
      });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _messageForProgress(double p) {
    if (widget.statusLabel != null) return widget.statusLabel!;
    if (p < 0.36) return _stageMessages[0];
    if (p < 0.72) return _stageMessages[1];
    return _stageMessages[2];
  }

  @override
  Widget build(BuildContext context) {
    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = _controller.value;
                    final percent = (t * 100).round().clamp(0, 100);
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: NeonBadge(
                            label: 'DEVICE-LINKED • NON-TRANSFERABLE',
                            color: VibeColors.acidLime,
                            icon: Icons.lock_rounded,
                          ),
                        ),
                        const SizedBox(height: 26),
                        _CascadingDominoes(progress: t),
                        const SizedBox(height: 24),
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [
                              VibeColors.electricCyan,
                              VibeColors.hotMagenta,
                              VibeColors.warmGold,
                            ],
                          ).createShader(bounds),
                          child: const Text(
                            'VibeDeck',
                            style: TextStyle(
                              fontSize: 42,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1.0,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'NEON PARTY GAME HUB',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.2,
                            color: VibeColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 26),
                        _NeonEqualizer(progress: t),
                        const SizedBox(height: 22),
                        Container(
                          width: double.infinity,
                          height: 22,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: VibeColors.bgDeep,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: VibeColors.electricCyan,
                              width: 3,
                            ),
                            boxShadow: [
                              const BoxShadow(
                                color: VibeColors.borderDark,
                                offset: Offset(0, 4),
                                blurRadius: 0,
                              ),
                              BoxShadow(
                                color: VibeColors.electricCyan.withValues(
                                  alpha: 0.35,
                                ),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: t.clamp(0.06, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: const LinearGradient(
                                    colors: [
                                      VibeColors.electricCyan,
                                      VibeColors.hotMagenta,
                                      VibeColors.acidLime,
                                      VibeColors.warmGold,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _messageForProgress(t),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: VibeColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '$percent%',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: VibeColors.warmGold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CascadingDominoes extends StatelessWidget {
  const _CascadingDominoes({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final tiles = const [
      (top: 6, bottom: 6, glow: VibeColors.electricCyan, start: 0.05),
      (top: 5, bottom: 3, glow: VibeColors.hotMagenta, start: 0.28),
      (top: 4, bottom: 2, glow: VibeColors.acidLime, start: 0.50),
    ];

    return SizedBox(
      height: 118,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: tiles.asMap().entries.map((entry) {
          final index = entry.key;
          final tile = entry.value;
          final localT = ((progress - tile.start) / 0.34).clamp(0.0, 1.0);
          final eased = Curves.easeOutBack.transform(localT);
          final maxAngle = index == tiles.length - 1 ? 0.34 : 0.44;
          final angle = eased * maxAngle;
          final bounceY = -math.sin(localT * math.pi) * 14;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Transform.translate(
              offset: Offset(0, bounceY),
              child: Transform.rotate(
                angle: angle,
                alignment: Alignment.bottomRight,
                child: _SplashDomino(
                  topPips: tile.top,
                  bottomPips: tile.bottom,
                  accentColor: tile.glow,
                  highlighted: localT > 0.1,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SplashDomino extends StatelessWidget {
  const _SplashDomino({
    required this.topPips,
    required this.bottomPips,
    required this.accentColor,
    required this.highlighted,
  });

  final int topPips;
  final int bottomPips;
  final Color accentColor;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 94,
      decoration: BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor, width: 3),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
          if (highlighted)
            BoxShadow(
              color: accentColor.withValues(alpha: 0.45),
              blurRadius: 16,
              spreadRadius: 1,
            ),
        ],
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Text(
                '$topPips',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: accentColor,
                ),
              ),
            ),
          ),
          Container(
            height: 3,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            color: accentColor.withValues(alpha: 0.8),
          ),
          Expanded(
            child: Center(
              child: Text(
                '$bottomPips',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NeonEqualizer extends StatelessWidget {
  const _NeonEqualizer({required this.progress});

  final double progress;

  static const _colors = [
    VibeColors.electricCyan,
    VibeColors.hotMagenta,
    VibeColors.acidLime,
    VibeColors.warmGold,
    VibeColors.comingSoonViolet,
    VibeColors.electricCyan,
    VibeColors.hotMagenta,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(_colors.length, (i) {
          final wave = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(progress * 10 + i));
          return Container(
            width: 8,
            height: 26 * wave,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: _colors[i],
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: VibeColors.borderDark, width: 1.5),
            ),
          );
        }),
      ),
    );
  }
}
