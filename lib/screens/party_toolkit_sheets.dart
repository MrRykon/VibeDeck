import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Party Host Toolkit bottom sheet: randomly picks who goes first with a
/// bounded highlight sweep animation, or splits players into balanced
/// **Team Cyan** vs **Team Magenta** rosters.
class WhoGoesFirstSheet extends StatefulWidget {
  const WhoGoesFirstSheet({super.key, required this.hostName});

  final String hostName;

  static Future<void> show(BuildContext context, {required String hostName}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WhoGoesFirstSheet(hostName: hostName),
    );
  }

  @override
  State<WhoGoesFirstSheet> createState() => _WhoGoesFirstSheetState();
}

class _WhoGoesFirstSheetState extends State<WhoGoesFirstSheet>
    with SingleTickerProviderStateMixin {
  final math.Random _rng = math.Random();
  late final AnimationController _sweepController;
  late final List<String> _players;

  int? _highlightedIndex;
  int? _winnerIndex;
  List<String> _teamCyan = const [];
  List<String> _teamMagenta = const [];
  bool _isSpinning = false;
  int _totalHops = 10;

  @override
  void initState() {
    super.initState();
    final safeHost = widget.hostName.trim().isEmpty
        ? 'Player 1'
        : widget.hostName.trim();
    _players = [safeHost, 'Player 2', 'Player 3', 'Player 4'];
    _sweepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..addListener(_onSweepTick);
  }

  @override
  void dispose() {
    _sweepController.removeListener(_onSweepTick);
    _sweepController.dispose();
    super.dispose();
  }

  void _onSweepTick() {
    if (!_isSpinning || _players.isEmpty) return;
    final eased = Curves.easeOutCubic.transform(_sweepController.value);
    final step = (eased * _totalHops).floor();
    final idx = step % _players.length;
    if (idx != _highlightedIndex) {
      setState(() => _highlightedIndex = idx);
    }
  }

  Future<void> _pickFirstPlayer() async {
    if (_isSpinning || _players.isEmpty) return;
    HapticFeedback.mediumImpact();
    final target = _rng.nextInt(_players.length);
    setState(() {
      _isSpinning = true;
      _winnerIndex = null;
      _teamCyan = const [];
      _teamMagenta = const [];
      _totalHops = (_players.length * 3) + target;
    });

    try {
      await _sweepController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _isSpinning = false;
      _highlightedIndex = target;
      _winnerIndex = target;
    });
  }

  void _splitTeams() {
    if (_isSpinning || _players.length < 2) return;
    HapticFeedback.lightImpact();
    final shuffled = List<String>.from(_players)..shuffle(_rng);
    final cyan = <String>[];
    final magenta = <String>[];
    for (var i = 0; i < shuffled.length; i++) {
      if (i.isEven) {
        cyan.add(shuffled[i]);
      } else {
        magenta.add(shuffled[i]);
      }
    }
    setState(() {
      _winnerIndex = null;
      _highlightedIndex = null;
      _teamCyan = cyan;
      _teamMagenta = magenta;
    });
  }

  void _addPlayer() {
    if (_isSpinning || _players.length >= 8) return;
    HapticFeedback.selectionClick();
    setState(() {
      _players.add('Player ${_players.length + 1}');
      _winnerIndex = null;
      _highlightedIndex = null;
      _teamCyan = const [];
      _teamMagenta = const [];
    });
  }

  void _removePlayer() {
    if (_isSpinning || _players.length <= 2) return;
    HapticFeedback.selectionClick();
    setState(() {
      _players.removeLast();
      _winnerIndex = null;
      _highlightedIndex = null;
      _teamCyan = const [];
      _teamMagenta = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final winnerName = _winnerIndex != null && _winnerIndex! < _players.length
        ? _players[_winnerIndex!]
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: CartoonCard(
            borderColor: VibeColors.electricCyan,
            glow: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text('⚡', style: TextStyle(fontSize: 22)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Party Host Toolkit',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const NeonBadge(
                      label: 'STARTER & TEAMS',
                      color: VibeColors.electricCyan,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Players (${_players.length})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.textMuted,
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      height: 32,
                      child: BouncyCartoonButton(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        borderRadius: 10,
                        borderWidth: 2,
                        backgroundColor: VibeColors.surfaceLight,
                        borderColor: VibeColors.hotMagenta,
                        enabled: !_isSpinning && _players.length > 2,
                        onPressed: _removePlayer,
                        child: const Text(
                          '-',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: VibeColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 32,
                      child: BouncyCartoonButton(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        borderRadius: 10,
                        borderWidth: 2,
                        backgroundColor: VibeColors.surfaceLight,
                        borderColor: VibeColors.acidLime,
                        enabled: !_isSpinning && _players.length < 8,
                        onPressed: _addPlayer,
                        child: const Text(
                          '+ ADD',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: VibeColors.acidLime,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_players.length, (i) {
                    final isHighlighted = _highlightedIndex == i;
                    final isWinner = _winnerIndex == i;
                    final borderColor = isWinner
                        ? VibeColors.warmGold
                        : (isHighlighted
                              ? VibeColors.electricCyan
                              : VibeColors.surfaceLight);
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 90),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isWinner
                            ? VibeColors.warmGold.withValues(alpha: 0.22)
                            : (isHighlighted
                                  ? VibeColors.electricCyan.withValues(
                                      alpha: 0.22,
                                    )
                                  : VibeColors.bgDeep),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: borderColor,
                          width: (isWinner || isHighlighted) ? 3 : 2,
                        ),
                        boxShadow: (isWinner || isHighlighted)
                            ? [
                                BoxShadow(
                                  color: borderColor.withValues(alpha: 0.45),
                                  blurRadius: 12,
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        isWinner ? '👑 ${_players[i]}' : _players[i],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: isWinner
                              ? VibeColors.warmGold
                              : VibeColors.textPrimary,
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 14),
                if (winnerName != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: VibeColors.warmGold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: VibeColors.warmGold,
                        width: 2.5,
                      ),
                    ),
                    child: Text(
                      '👑 ${winnerName.toUpperCase()} GOES FIRST!',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.warmGold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                if (_teamCyan.isNotEmpty || _teamMagenta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TeamRosterCard(
                            title: 'TEAM CYAN',
                            color: VibeColors.electricCyan,
                            members: _teamCyan,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _TeamRosterCard(
                            title: 'TEAM MAGENTA',
                            color: VibeColors.hotMagenta,
                            members: _teamMagenta,
                          ),
                        ),
                      ],
                    ),
                  ),
                BouncyCartoonButton(
                  backgroundColor: VibeColors.warmGold,
                  enabled: !_isSpinning,
                  onPressed: _pickFirstPlayer,
                  child: Text(
                    _isSpinning ? 'PICKING...' : '👑 PICK 1ST PLAYER',
                    style: const TextStyle(
                      color: VibeColors.bgDeep,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                BouncyCartoonButton(
                  height: 44,
                  backgroundColor: VibeColors.surfaceLight,
                  borderColor: VibeColors.electricCyan,
                  enabled: !_isSpinning,
                  onPressed: _splitTeams,
                  child: const Text(
                    '🤝 SPLIT 2v2 / TEAMS',
                    style: TextStyle(
                      color: VibeColors.electricCyan,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                      letterSpacing: 0.4,
                    ),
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

class _TeamRosterCard extends StatelessWidget {
  const _TeamRosterCard({
    required this.title,
    required this.color,
    required this.members,
  });

  final String title;
  final Color color;
  final List<String> members;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 2.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: color,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          ...members.map(
            (m) => Text(
              '• $m',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: VibeColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
