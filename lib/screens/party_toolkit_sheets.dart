import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Party Host Toolkit bottom sheet: randomly picks who goes first with a
/// bounded highlight sweep animation, splits players into balanced
/// **Team Cyan** vs **Team Magenta** rosters, or tracks live tabletop
/// rivalries with the **Rivalry Scorekeeper** (`+1` / `+5` / `-1`).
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
  late final List<int> _rivalryScores;

  int _tabIndex = 0;
  int? _targetScore;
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
    _rivalryScores = List<int>.filled(_players.length, 0, growable: true);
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
      _rivalryScores.add(0);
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
      _rivalryScores.removeLast();
      _winnerIndex = null;
      _highlightedIndex = null;
      _teamCyan = const [];
      _teamMagenta = const [];
    });
  }

  void _adjustScore(int index, int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      final next = _rivalryScores[index] + delta;
      _rivalryScores[index] = next < 0 ? 0 : next;
    });
  }

  void _resetScores() {
    HapticFeedback.mediumImpact();
    setState(() {
      for (var i = 0; i < _rivalryScores.length; i++) {
        _rivalryScores[i] = 0;
      }
    });
  }

  int get _highestScore {
    if (_rivalryScores.isEmpty) return 0;
    return _rivalryScores.reduce(math.max);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 480, maxHeight: maxHeight),
          child: CartoonCard(
            borderColor: _tabIndex == 0
                ? VibeColors.electricCyan
                : VibeColors.warmGold,
            glow: true,
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _tabIndex == 0 ? '⚡' : '🏆',
                      style: const TextStyle(fontSize: 22),
                    ),
                    const Text(
                      'Party Host Toolkit',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    NeonBadge(
                      label: _tabIndex == 0 ? 'STARTER & TEAMS' : 'RIVALRY',
                      color: _tabIndex == 0
                          ? VibeColors.electricCyan
                          : VibeColors.warmGold,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildModeToggle(),
                const SizedBox(height: 12),
                _buildRosterControls(),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: _tabIndex == 0
                        ? _buildStarterAndTeamsBody()
                        : _buildRivalryScorekeeperBody(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeToggle() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 36,
            child: BouncyCartoonButton(
              key: const Key('toolkit_starter_tab'),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              borderRadius: 12,
              borderWidth: 2,
              backgroundColor: _tabIndex == 0
                  ? VibeColors.electricCyan
                  : VibeColors.surfaceLight,
              borderColor: VibeColors.electricCyan,
              enabled: !_isSpinning,
              onPressed: () => setState(() => _tabIndex = 0),
              child: Text(
                '⚡ 1ST & TEAMS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: _tabIndex == 0
                      ? VibeColors.bgDeep
                      : VibeColors.electricCyan,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 36,
            child: BouncyCartoonButton(
              key: const Key('toolkit_rivalry_tab'),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              borderRadius: 12,
              borderWidth: 2,
              backgroundColor: _tabIndex == 1
                  ? VibeColors.warmGold
                  : VibeColors.surfaceLight,
              borderColor: VibeColors.warmGold,
              enabled: !_isSpinning,
              onPressed: () => setState(() => _tabIndex = 1),
              child: Text(
                '🏆 RIVALRY',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: _tabIndex == 1
                      ? VibeColors.bgDeep
                      : VibeColors.warmGold,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRosterControls() {
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Players (${_players.length})',
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.textMuted,
                ),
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
        const SizedBox(width: 6),
        SizedBox(
          height: 32,
          child: BouncyCartoonButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            borderRadius: 10,
            borderWidth: 2,
            backgroundColor: VibeColors.surfaceLight,
            borderColor: VibeColors.acidLime,
            enabled: !_isSpinning && _players.length < 8,
            onPressed: _addPlayer,
            child: const Text(
              '+ ADD',
              maxLines: 1,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: VibeColors.acidLime,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStarterAndTeamsBody() {
    final winnerName = _winnerIndex != null && _winnerIndex! < _players.length
        ? _players[_winnerIndex!]
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isWinner
                    ? VibeColors.warmGold.withValues(alpha: 0.22)
                    : (isHighlighted
                          ? VibeColors.electricCyan.withValues(alpha: 0.22)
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
              border: Border.all(color: VibeColors.warmGold, width: 2.5),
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          backgroundColor: VibeColors.warmGold,
          enabled: !_isSpinning,
          onPressed: _pickFirstPlayer,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _isSpinning ? 'PICKING...' : '👑 PICK 1ST PLAYER',
              maxLines: 1,
              style: const TextStyle(
                color: VibeColors.bgDeep,
                fontWeight: FontWeight.w900,
                fontSize: 14,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        BouncyCartoonButton(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          backgroundColor: VibeColors.surfaceLight,
          borderColor: VibeColors.electricCyan,
          enabled: !_isSpinning,
          onPressed: _splitTeams,
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '🤝 SPLIT 2v2 / TEAMS',
              maxLines: 1,
              style: TextStyle(
                color: VibeColors.electricCyan,
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRivalryScorekeeperBody() {
    final topScore = _highestScore;
    final targetChoices = const [null, 50, 100, 150];
    final championIndex =
        (_targetScore != null && topScore >= _targetScore! && topScore > 0)
        ? _rivalryScores.indexOf(topScore)
        : -1;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const Text(
                'Goal:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              for (final goal in targetChoices)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: _targetScore == goal,
                    selectedColor: VibeColors.warmGold,
                    backgroundColor: VibeColors.bgDeep,
                    side: BorderSide(
                      color: _targetScore == goal
                          ? VibeColors.warmGold
                          : VibeColors.surfaceLight,
                      width: 2,
                    ),
                    label: Text(
                      goal == null ? 'Free' : '$goal',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: _targetScore == goal
                            ? VibeColors.bgDeep
                            : VibeColors.textMuted,
                      ),
                    ),
                    onSelected: (_) => setState(() => _targetScore = goal),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (championIndex >= 0)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: VibeColors.acidLime.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: VibeColors.acidLime, width: 2.5),
            ),
            child: Text(
              '🏆 ${_players[championIndex].toUpperCase()} WINS THE RIVALRY!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: VibeColors.acidLime,
              ),
            ),
          ),
        for (var i = 0; i < _players.length; i++) ...[
          _RivalryScoreRow(
            index: i,
            name: _players[i],
            score: _rivalryScores[i],
            targetScore: _targetScore,
            isLeader: topScore > 0 && _rivalryScores[i] == topScore,
            accentColor: i.isEven
                ? VibeColors.electricCyan
                : VibeColors.hotMagenta,
            onAdjust: (delta) => _adjustScore(i, delta),
          ),
          if (i < _players.length - 1) const SizedBox(height: 8),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Live tabletop tally • Not saved to online trophy points.',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: VibeColors.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 36,
              child: BouncyCartoonButton(
                key: const Key('rivalry_reset_button'),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                borderRadius: 10,
                borderWidth: 2,
                backgroundColor: VibeColors.surfaceLight,
                borderColor: VibeColors.danger,
                onPressed: _resetScores,
                child: const Text(
                  'RESET',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: VibeColors.danger,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RivalryScoreRow extends StatelessWidget {
  const _RivalryScoreRow({
    required this.index,
    required this.name,
    required this.score,
    required this.targetScore,
    required this.isLeader,
    required this.accentColor,
    required this.onAdjust,
  });

  final int index;
  final String name;
  final int score;
  final int? targetScore;
  final bool isLeader;
  final Color accentColor;
  final ValueChanged<int> onAdjust;

  @override
  Widget build(BuildContext context) {
    final borderColor = isLeader ? VibeColors.warmGold : accentColor;
    final progress = (targetScore != null && targetScore! > 0)
        ? (score / targetScore!).clamp(0.0, 1.0)
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isLeader
            ? VibeColors.warmGold.withValues(alpha: 0.14)
            : VibeColors.bgDeep,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: isLeader ? 2.8 : 2),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isLeader ? '👑 $name' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: isLeader
                        ? VibeColors.warmGold
                        : VibeColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '$score',
                key: Key('rivalry_score_$index'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: borderColor,
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: VibeColors.surfaceCard,
                valueColor: AlwaysStoppedAnimation(borderColor),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _DeltaChip(
                  key: Key('rivalry_minus1_$index'),
                  label: '-1',
                  color: VibeColors.danger,
                  onTap: () => onAdjust(-1),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _DeltaChip(
                  key: Key('rivalry_plus1_$index'),
                  label: '+1',
                  color: VibeColors.electricCyan,
                  onTap: () => onAdjust(1),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _DeltaChip(
                  key: Key('rivalry_plus5_$index'),
                  label: '+5',
                  color: VibeColors.acidLime,
                  onTap: () => onAdjust(5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeltaChip extends StatelessWidget {
  const _DeltaChip({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: color, width: 1.8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: color,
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
