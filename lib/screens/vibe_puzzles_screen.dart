import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';

/// Which glowing open end of the puzzle chain a domino tile targets.
enum PuzzleSide { left, right, either }

/// Lightweight Double-Six domino representation for tactical puzzles.
class SlamTile {
  const SlamTile(this.left, this.right, {this.isPerpendicularDouble = false});

  final int left;
  final int right;
  final bool isPerpendicularDouble;

  bool get isDouble => left == right;
  int get pipSum => left + right;
  bool matches(int value) => left == value || right == value;

  @override
  String toString() => '[$left|$right]';
}

/// A single handcrafted Double-Six tactical puzzle definition.
class SlamPuzzle {
  const SlamPuzzle({
    required this.id,
    required this.number,
    required this.title,
    required this.difficulty,
    required this.ruleTag,
    required this.ruleHint,
    required this.accentColor,
    required this.chain,
    required this.leftEnd,
    required this.rightEnd,
    required this.hand,
    required this.winningTileIndex,
    required this.winningSide,
    required this.rewardLabel,
    required this.explanation,
    this.clueText,
    this.leftEndIsDouble = false,
    this.rightEndIsDouble = false,
    this.isMugginsDouble = false,
    this.isCapicua = false,
    this.isBlockOut = false,
    this.blockedTargets = const [],
  });

  final String id;
  final int number;
  final String title;
  final String difficulty;
  final String ruleTag;
  final String ruleHint;
  final Color accentColor;
  final List<SlamTile> chain;
  final int leftEnd;
  final int rightEnd;
  final List<SlamTile> hand;
  final int winningTileIndex;
  final PuzzleSide winningSide;
  final String rewardLabel;
  final String explanation;
  final String? clueText;
  final bool leftEndIsDouble;
  final bool rightEndIsDouble;
  final bool isMugginsDouble;
  final bool isCapicua;
  final bool isBlockOut;
  final List<int> blockedTargets;

  /// Effective pip contribution of the current left open end.
  int get effectiveLeftValue =>
      (isMugginsDouble && leftEndIsDouble) ? leftEnd * 2 : leftEnd;

  /// Effective pip contribution of the current right open end.
  int get effectiveRightValue =>
      (isMugginsDouble && rightEndIsDouble) ? rightEnd * 2 : rightEnd;

  /// Evaluates a player's slam attempt and returns feedback copy.
  ({bool isWin, bool isLegal, String headline, String detail}) evaluate({
    required int tileIndex,
    required PuzzleSide side,
  }) {
    final tile = hand[tileIndex];
    final targetEnd = side == PuzzleSide.left ? leftEnd : rightEnd;
    if (!tile.matches(targetEnd)) {
      final sideName = side == PuzzleSide.left ? 'LEFT' : 'RIGHT';
      return (
        isWin: false,
        isLegal: false,
        headline: 'BLOCKED DROP!',
        detail:
            '$tile does not match the $sideName end ($targetEnd). Pick a matching pip or try the other end!',
      );
    }

    final sideMatchesWin =
        winningSide == PuzzleSide.either || winningSide == side;
    if (tileIndex == winningTileIndex && sideMatchesWin) {
      return (
        isWin: true,
        isLegal: true,
        headline: rewardLabel,
        detail: explanation,
      );
    }

    final newLeftRaw = side == PuzzleSide.left
        ? (tile.right == leftEnd ? tile.left : tile.right)
        : leftEnd;
    final newRightRaw = side == PuzzleSide.right
        ? (tile.left == rightEnd ? tile.right : tile.left)
        : rightEnd;

    final newLeftIsDouble = side == PuzzleSide.left
        ? tile.isDouble
        : leftEndIsDouble;
    final newRightIsDouble = side == PuzzleSide.right
        ? tile.isDouble
        : rightEndIsDouble;

    final leftContrib = (isMugginsDouble && newLeftIsDouble)
        ? newLeftRaw * 2
        : newLeftRaw;
    final rightContrib = (isMugginsDouble && newRightIsDouble)
        ? newRightRaw * 2
        : newRightRaw;
    final openSum = leftContrib + rightContrib;

    if (isBlockOut) {
      final matched = blockedTargets
          .where((v) => v == newLeftRaw || v == newRightRaw)
          .toList();
      final clue = matched.isEmpty
          ? 'Look for the move that closes every pip your rival needs.'
          : 'Leaves ${matched.join(" & ")} open — your rival can still slam!';
      return (
        isWin: false,
        isLegal: true,
        headline: 'RIVAL ESCAPES!',
        detail: 'Ends become $newLeftRaw & $newRightRaw. $clue',
      );
    }

    if (isCapicua && tileIndex == winningTileIndex && !sideMatchesWin) {
      return (
        isWin: false,
        isLegal: true,
        headline: 'HALF-COMBO!',
        detail:
            '$tile IS a Capicúa, but slamming that side leaves $newLeftRaw + $newRightRaw = $openSum. Try the OTHER end for the +10 All-Fives stack!',
      );
    }

    if (isCapicua) {
      return (
        isWin: false,
        isLegal: true,
        headline: 'SINGLE-END FINISH',
        detail:
            '$tile only fits one end ($targetEnd). Find the tile that matches BOTH $leftEnd and $rightEnd for Capicúa!',
      );
    }

    final scoresFive = openSum > 0 && openSum % 5 == 0;
    return (
      isWin: false,
      isLegal: true,
      headline: scoresFive
          ? 'GOOD (+$openSum), NOT BEST!'
          : 'NO SCORE ($openSum)',
      detail: scoresFive
          ? 'Open ends add to $leftContrib + $rightContrib = $openSum. A bigger slam is hiding in your hand!'
          : 'Open ends add to $leftContrib + $rightContrib = $openSum (not a multiple of 5). Try another tile or side!',
    );
  }
}

/// Interactive "Neon Slam Puzzles" trainer with 8 handcrafted Double-Six
/// tactical brainteasers and offline 1–3 star mastery persistence.
class VibePuzzlesScreen extends StatefulWidget {
  const VibePuzzlesScreen({super.key, this.preferences});

  /// Local `SharedPreferences` key storing `{puzzleId: bestStars}` JSON.
  static const String storageKey = 'vibedeck_slam_puzzles_v1';

  /// Optional injected preferences instance (useful for widget tests).
  final SharedPreferences? preferences;

  /// All 8 verified, disjoint Double-Six tactical puzzles.
  static const List<SlamPuzzle> catalog = [
    SlamPuzzle(
      id: 'p1_all_fives_ten',
      number: 1,
      title: 'Score +10 All-Fives in 1 Slam!',
      difficulty: 'ROOKIE',
      ruleTag: 'ALL-FIVES',
      ruleHint: 'Make the LEFT + RIGHT open ends add up to the highest multiple of 5.',
      accentColor: VibeColors.electricCyan,
      chain: [SlamTile(4, 6), SlamTile(6, 1), SlamTile(1, 3)],
      leftEnd: 4,
      rightEnd: 3,
      hand: [SlamTile(4, 2), SlamTile(3, 6), SlamTile(3, 2), SlamTile(5, 0)],
      winningTileIndex: 1,
      winningSide: PuzzleSide.right,
      rewardLabel: '+10 ALL-FIVES SLAM!',
      explanation: 'Slamming [3|6] on the RIGHT replaces 3 with 6, giving 4 + 6 = 10 — double the +5 you would get with [4|2].',
    ),
    SlamPuzzle(
      id: 'p2_big_five_match',
      number: 2,
      title: 'Double Up on Fives for +10!',
      difficulty: 'ROOKIE',
      ruleTag: 'ALL-FIVES',
      ruleHint: 'Match the 2 end to pair two open 5s together.',
      accentColor: VibeColors.acidLime,
      chain: [SlamTile(5, 1), SlamTile(1, 6), SlamTile(6, 2)],
      leftEnd: 5,
      rightEnd: 2,
      hand: [SlamTile(5, 3), SlamTile(2, 5), SlamTile(2, 0), SlamTile(5, 4)],
      winningTileIndex: 1,
      winningSide: PuzzleSide.right,
      rewardLabel: '+10 MIRROR FIVES!',
      explanation: 'Playing [2|5] on the RIGHT locks both open ends at 5 (5 + 5 = 10), beating both +5 plays!',
    ),
    SlamPuzzle(
      id: 'p3_double_five_muggins',
      number: 3,
      title: 'Score +15 Double-Five Muggins!',
      difficulty: 'PRO',
      ruleTag: 'MUGGINS DOUBLE',
      ruleHint: 'Classic Muggins: a perpendicular double counts BOTH halves (5+5 = 10)!',
      accentColor: VibeColors.warmGold,
      chain: [SlamTile(5, 1), SlamTile(1, 2), SlamTile(2, 5)],
      leftEnd: 5,
      rightEnd: 5,
      hand: [SlamTile(5, 5), SlamTile(5, 4), SlamTile(5, 0), SlamTile(3, 6)],
      winningTileIndex: 0,
      winningSide: PuzzleSide.either,
      isMugginsDouble: true,
      rewardLabel: '+15 MUGGINS BONUS!',
      explanation: 'Slamming [5|5] crossways turns one end into 10 pips. Combined with the opposite 5, you score 10 + 5 = 15!',
    ),
    SlamPuzzle(
      id: 'p4_twin_double_twenty',
      number: 4,
      title: 'Score +20 Twin-Double Muggins!',
      difficulty: 'MASTER',
      ruleTag: 'MUGGINS DOUBLE',
      ruleHint:
          '[4|4] already sits crossways on the RIGHT (worth 8). Hit 20 total!',
      accentColor: VibeColors.hotMagenta,
      chain: [
        SlamTile(6, 2),
        SlamTile(2, 4),
        SlamTile(4, 4, isPerpendicularDouble: true),
      ],
      leftEnd: 6,
      rightEnd: 4,
      rightEndIsDouble: true,
      hand: [SlamTile(6, 6), SlamTile(6, 3), SlamTile(4, 1), SlamTile(6, 1)],
      winningTileIndex: 0,
      winningSide: PuzzleSide.left,
      isMugginsDouble: true,
      rewardLabel: '+20 TWIN-DOUBLE SLAM!',
      explanation: 'Keeping [4|4] (8) untouched and slamming [6|6] (12) on the LEFT racks up a huge 12 + 8 = 20 Muggins turn!',
    ),
    SlamPuzzle(
      id: 'p5_block_out_board',
      number: 5,
      title: 'Block Out the Board!',
      difficulty: 'PRO',
      ruleTag: 'LOCKOUT',
      ruleHint:
          'Freeze the table so your rival cannot attach either remaining tile.',
      clueText: 'Rival holds [4|5] & [4|2] (needs 2, 4, or 5)',
      accentColor: VibeColors.comingSoonViolet,
      chain: [SlamTile(4, 6), SlamTile(6, 1), SlamTile(1, 3)],
      leftEnd: 4,
      rightEnd: 3,
      hand: [SlamTile(4, 0), SlamTile(3, 6), SlamTile(3, 5), SlamTile(3, 2)],
      winningTileIndex: 0,
      winningSide: PuzzleSide.left,
      isBlockOut: true,
      blockedTargets: [2, 4, 5],
      rewardLabel: 'BOARD LOCKED OUT!',
      explanation: '[4|0] on the LEFT covers the 4 and sets the ends to 0 & 3 — completely shutting down both [4|5] and [4|2]!',
    ),
    SlamPuzzle(
      id: 'p6_capicua_finish',
      number: 6,
      title: 'Both-Ends Capicúa Finish!',
      difficulty: 'MASTER',
      ruleTag: 'CAPICÚA',
      ruleHint:
          'Win with a final tile that legally fits BOTH open ends (+10 bonus)!',
      clueText: 'Your LAST tile! Pick the dual-end finisher.',
      accentColor: VibeColors.electricCyan,
      chain: [SlamTile(2, 4), SlamTile(4, 6), SlamTile(6, 5)],
      leftEnd: 2,
      rightEnd: 5,
      hand: [SlamTile(2, 5), SlamTile(2, 6), SlamTile(5, 3), SlamTile(2, 2)],
      winningTileIndex: 0,
      winningSide: PuzzleSide.either,
      isCapicua: true,
      rewardLabel: '+10 CAPICÚA FINISH!',
      explanation: '[2|5] matches the LEFT end (2) AND the RIGHT end (5), triggering a show-stopping Capicúa finish on either side!',
    ),
    SlamPuzzle(
      id: 'p7_blank_into_ten',
      number: 7,
      title: 'Turn a Blank Into +10!',
      difficulty: 'PRO',
      ruleTag: 'ALL-FIVES',
      ruleHint: 'Do not settle for +5 — swap out the blank (0) for max value!',
      accentColor: VibeColors.acidLime,
      chain: [SlamTile(0, 3), SlamTile(3, 5), SlamTile(5, 4)],
      leftEnd: 0,
      rightEnd: 4,
      hand: [SlamTile(0, 6), SlamTile(4, 1), SlamTile(0, 1), SlamTile(6, 2)],
      winningTileIndex: 0,
      winningSide: PuzzleSide.left,
      rewardLabel: '+10 BLANK FLIP!',
      explanation: 'Flipping the blank end (0) into a 6 with [0|6] pairs with the open 4 for 6 + 4 = 10 — double the [0|1] play!',
    ),
    SlamPuzzle(
      id: 'p8_capicua_side_combo',
      number: 8,
      title: 'Grand Finale: +20 Capicúa Combo!',
      difficulty: 'MASTER',
      ruleTag: 'CAPICÚA +5s',
      ruleHint:
          'Even on a Capicúa, picking the RIGHT side doubles your payday!',
      clueText: 'Your LAST tile! Stack +10 Capicúa with +10 All-Fives.',
      accentColor: VibeColors.warmGold,
      chain: [SlamTile(5, 3), SlamTile(3, 2), SlamTile(2, 0)],
      leftEnd: 5,
      rightEnd: 0,
      hand: [SlamTile(5, 0), SlamTile(5, 6), SlamTile(0, 4), SlamTile(0, 1)],
      winningTileIndex: 0,
      winningSide: PuzzleSide.right,
      isCapicua: true,
      rewardLabel: '+20 MEGA FINISH!',
      explanation: 'Both sides fit [5|0], but slamming RIGHT replaces 0 with 5 (5 + 5 = 10 All-Fives) + 10 Capicúa = +20!',
    ),
  ];

  /// Loads `{puzzleId: bestStars}` map strictly from local `SharedPreferences`.
  static Future<Map<String, int>> loadSavedStars([
    SharedPreferences? preferences,
  ]) async {
    try {
      final prefs = preferences ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final stars = <String, int>{};
      decoded.forEach((key, value) {
        if (key is String && value is num) {
          stars[key] = value.toInt().clamp(0, 3);
        }
      });
      return stars;
    } catch (_) {
      return {};
    }
  }

  /// Sums total earned mastery stars across all saved puzzle IDs.
  static int totalStars(Map<String, int> starsByPuzzle) {
    return starsByPuzzle.values.fold(0, (sum, value) => sum + value);
  }

  @override
  State<VibePuzzlesScreen> createState() => _VibePuzzlesScreenState();
}

class _VibePuzzlesScreenState extends State<VibePuzzlesScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _feedbackController;
  SharedPreferences? _prefs;
  Map<String, int> _bestStars = {};

  int _puzzleIndex = 0;
  int? _selectedTileIndex;
  int _wrongAttempts = 0;
  bool _solvedCurrent = false;
  ({bool isWin, bool isLegal, String headline, String detail})? _feedback;
  int? _earnedStarsThisRun;

  SlamPuzzle get _puzzle => VibePuzzlesScreen.catalog[_puzzleIndex];

  @override
  void initState() {
    super.initState();
    _feedbackController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _loadProgress();
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    try {
      final prefs = widget.preferences ?? await SharedPreferences.getInstance();
      final saved = await VibePuzzlesScreen.loadSavedStars(prefs);
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _bestStars = saved;
      });
    } catch (_) {
      // Safe fallback if storage plugin is unavailable in a test host.
    }
  }

  Future<void> _saveStars(String puzzleId, int stars) async {
    final prev = _bestStars[puzzleId] ?? 0;
    if (stars <= prev) return;
    final updated = Map<String, int>.from(_bestStars)..[puzzleId] = stars;
    setState(() => _bestStars = updated);
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.setString(VibePuzzlesScreen.storageKey, jsonEncode(updated));
    } catch (_) {
      // Keep updated in-memory mastery even if persistence fails.
    }
  }

  void _selectPuzzle(int index) {
    HapticFeedback.selectionClick();
    setState(() {
      _puzzleIndex = index;
      _selectedTileIndex = null;
      _wrongAttempts = 0;
      _solvedCurrent = false;
      _feedback = null;
      _earnedStarsThisRun = null;
    });
  }

  void _slamOnSide(PuzzleSide side) {
    if (_solvedCurrent) return;
    final tileIdx = _selectedTileIndex;
    if (tileIdx == null) {
      HapticFeedback.selectionClick();
      setState(() {
        _feedback = (
          isWin: false,
          isLegal: false,
          headline: 'PICK A TILE FIRST',
          detail:
              'Tap a neon tile from your hand below, then slam LEFT or RIGHT.',
        );
      });
      _playFeedbackBounce();
      return;
    }

    final result = _puzzle.evaluate(tileIndex: tileIdx, side: side);
    if (result.isWin) {
      HapticFeedback.heavyImpact();
      final stars = _wrongAttempts == 0 ? 3 : (_wrongAttempts == 1 ? 2 : 1);
      setState(() {
        _solvedCurrent = true;
        _feedback = result;
        _earnedStarsThisRun = stars;
      });
      _saveStars(_puzzle.id, stars);
    } else {
      HapticFeedback.lightImpact();
      setState(() {
        _wrongAttempts += 1;
        _feedback = result;
      });
    }
    _playFeedbackBounce();
  }

  Future<void> _playFeedbackBounce() async {
    try {
      await _feedbackController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalPuzzles = VibePuzzlesScreen.catalog.length;
    final solvedCount = _bestStars.values.where((s) => s > 0).length;
    final earnedStars = VibePuzzlesScreen.totalStars(_bestStars);
    final maxStars = totalPuzzles * 3;
    final puzzle = _puzzle;
    final savedStars = _bestStars[puzzle.id] ?? 0;

    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Neon Slam Puzzles')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                children: [
                  _buildProgressBar(
                    solvedCount: solvedCount,
                    totalPuzzles: totalPuzzles,
                    earnedStars: earnedStars,
                    maxStars: maxStars,
                  ),
                  const SizedBox(height: 12),
                  _buildPuzzleSelector(),
                  const SizedBox(height: 14),
                  _buildPuzzleArena(puzzle, savedStars),
                  if (_feedback != null) ...[
                    const SizedBox(height: 14),
                    _buildFeedbackCard(_feedback!, puzzle),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar({
    required int solvedCount,
    required int totalPuzzles,
    required int earnedStars,
    required int maxStars,
  }) {
    final ratio = maxStars == 0 ? 0.0 : earnedStars / maxStars;
    return CartoonCard(
      borderColor: VibeColors.acidLime,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🧠', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tactical Mastery',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
              NeonBadge(
                label: '$solvedCount/$totalPuzzles SOLVED',
                color: VibeColors.acidLime,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: VibeColors.bgDeep,
              valueColor: const AlwaysStoppedAnimation(VibeColors.warmGold),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '★ $earnedStars / $maxStars Stars',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.warmGold,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Offline trainer • Local only',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: VibeColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPuzzleSelector() {
    return SizedBox(
      height: 54,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: VibePuzzlesScreen.catalog.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = VibePuzzlesScreen.catalog[index];
          final selected = index == _puzzleIndex;
          final stars = _bestStars[item.id] ?? 0;
          final borderColor = selected
              ? item.accentColor
              : (stars > 0 ? VibeColors.warmGold : VibeColors.surfaceLight);

          return GestureDetector(
            key: Key('puzzle_chip_${item.number}'),
            onTap: () => _selectPuzzle(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 58,
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              decoration: BoxDecoration(
                color: selected
                    ? item.accentColor.withValues(alpha: 0.22)
                    : VibeColors.surfaceCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor, width: selected ? 3 : 2),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '#${item.number}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: selected
                          ? item.accentColor
                          : VibeColors.textPrimary,
                    ),
                  ),
                  Text(
                    stars > 0 ? '★' * stars : '···',
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: stars > 0
                          ? VibeColors.warmGold
                          : VibeColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPuzzleArena(SlamPuzzle puzzle, int savedStars) {
    final selectedTile = _selectedTileIndex != null
        ? puzzle.hand[_selectedTileIndex!]
        : null;

    return CartoonCard(
      borderColor: puzzle.accentColor,
      glow: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NeonBadge(
                label: puzzle.difficulty,
                color: puzzle.accentColor,
                filled: true,
              ),
              NeonBadge(label: puzzle.ruleTag, color: VibeColors.warmGold),
              if (savedStars > 0)
                NeonBadge(
                  label: 'BEST ${"★" * savedStars}',
                  color: VibeColors.acidLime,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            puzzle.title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            puzzle.ruleHint,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: VibeColors.textMuted,
            ),
          ),
          if (puzzle.clueText != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: VibeColors.warmGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: VibeColors.warmGold, width: 2),
              ),
              child: Text(
                '🔎 ${puzzle.clueText!}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.warmGold,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
            decoration: BoxDecoration(
              color: VibeColors.bgDeep,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: VibeColors.surfaceLight, width: 2.5),
            ),
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _OpenEndPill(
                      label: 'LEFT',
                      value: puzzle.leftEnd,
                      effectiveValue: puzzle.effectiveLeftValue,
                      color: VibeColors.electricCyan,
                    ),
                    Text(
                      'CURRENT ${puzzle.effectiveLeftValue + puzzle.effectiveRightValue}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                        color: VibeColors.textMuted,
                      ),
                    ),
                    _OpenEndPill(
                      label: 'RIGHT',
                      value: puzzle.rightEnd,
                      effectiveValue: puzzle.effectiveRightValue,
                      color: VibeColors.hotMagenta,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < puzzle.chain.length; i++) ...[
                        _MiniDominoTile(
                          tile: puzzle.chain[i],
                          vertical: puzzle.chain[i].isPerpendicularDouble,
                          borderColor: i == 0
                              ? VibeColors.electricCyan
                              : (i == puzzle.chain.length - 1
                                    ? VibeColors.hotMagenta
                                    : VibeColors.surfaceLight),
                        ),
                        if (i < puzzle.chain.length - 1)
                          const SizedBox(width: 4),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '1. Tap a tile in your hand:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: List.generate(puzzle.hand.length, (i) {
              final tile = puzzle.hand[i];
              final isSelected = _selectedTileIndex == i;
              return GestureDetector(
                key: Key('puzzle_tile_$i'),
                onTap: _solvedCurrent
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _selectedTileIndex = i;
                        });
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? VibeColors.warmGold.withValues(alpha: 0.22)
                        : VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? VibeColors.warmGold
                          : VibeColors.surfaceLight,
                      width: isSelected ? 3 : 2,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: VibeColors.warmGold.withValues(
                                alpha: 0.45,
                              ),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MiniDominoTile(
                        tile: tile,
                        vertical: true,
                        borderColor: isSelected
                            ? VibeColors.warmGold
                            : VibeColors.electricCyan,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${tile.left}|${tile.right}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: isSelected
                              ? VibeColors.warmGold
                              : VibeColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),
          Text(
            selectedTile == null
                ? '2. Choose which end to slam:'
                : '2. Slam $selectedTile onto:',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: BouncyCartoonButton(
                  key: const Key('puzzle_side_left'),
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  backgroundColor: VibeColors.electricCyan,
                  enabled: !_solvedCurrent,
                  onPressed: () => _slamOnSide(PuzzleSide.left),
                  child: Text(
                    '⬅ LEFT (${puzzle.leftEnd})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: VibeColors.bgDeep,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BouncyCartoonButton(
                  key: const Key('puzzle_side_right'),
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  backgroundColor: VibeColors.hotMagenta,
                  enabled: !_solvedCurrent,
                  onPressed: () => _slamOnSide(PuzzleSide.right),
                  child: Text(
                    'RIGHT (${puzzle.rightEnd}) ➡',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: VibeColors.textPrimary,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackCard(
    ({bool isWin, bool isLegal, String headline, String detail}) feedback,
    SlamPuzzle puzzle,
  ) {
    final color = feedback.isWin ? VibeColors.acidLime : VibeColors.danger;
    final hasNext = _puzzleIndex < VibePuzzlesScreen.catalog.length - 1;

    return AnimatedBuilder(
      animation: _feedbackController,
      builder: (context, child) {
        final t = _feedbackController.value;
        final pulse = math.sin(t * math.pi) * 0.035;
        return Transform.scale(scale: 1.0 + pulse, child: child);
      },
      child: CartoonCard(
        borderColor: color,
        glow: feedback.isWin,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  feedback.isWin ? '🏆' : '⚡',
                  style: const TextStyle(fontSize: 22),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    feedback.headline,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                ),
                if (feedback.isWin && _earnedStarsThisRun != null)
                  Text(
                    '★' * _earnedStarsThisRun!,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: VibeColors.warmGold,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              feedback.detail,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: VibeColors.textPrimary,
              ),
            ),
            if (feedback.isWin) ...[
              const SizedBox(height: 12),
              BouncyCartoonButton(
                height: 44,
                backgroundColor: VibeColors.acidLime,
                onPressed: () {
                  if (hasNext) {
                    _selectPuzzle(_puzzleIndex + 1);
                  } else {
                    _selectPuzzle(0);
                  }
                },
                child: Text(
                  hasNext ? 'NEXT PUZZLE ➡' : 'PLAY AGAIN FROM #1',
                  style: const TextStyle(
                    color: VibeColors.bgDeep,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OpenEndPill extends StatelessWidget {
  const _OpenEndPill({
    required this.label,
    required this.value,
    required this.effectiveValue,
    required this.color,
  });

  final String label;
  final int value;
  final int effectiveValue;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = effectiveValue != value
        ? '$label: $value (×2=$effectiveValue)'
        : '$label: $value';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color, width: 2),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }
}

class _MiniDominoTile extends StatelessWidget {
  const _MiniDominoTile({
    required this.tile,
    required this.vertical,
    required this.borderColor,
  });

  final SlamTile tile;
  final bool vertical;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final width = vertical ? 36.0 : 64.0;
    final height = vertical ? 64.0 : 36.0;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: CustomPaint(
        painter: _MiniDominoPainter(
          left: tile.left,
          right: tile.right,
          vertical: vertical,
        ),
      ),
    );
  }
}

class _MiniDominoPainter extends CustomPainter {
  const _MiniDominoPainter({
    required this.left,
    required this.right,
    required this.vertical,
  });

  final int left;
  final int right;
  final bool vertical;

  static const Map<int, List<Offset>> _pipLayouts = {
    0: [],
    1: [Offset(0.5, 0.5)],
    2: [Offset(0.26, 0.26), Offset(0.74, 0.74)],
    3: [Offset(0.25, 0.25), Offset(0.5, 0.5), Offset(0.75, 0.75)],
    4: [
      Offset(0.26, 0.26),
      Offset(0.74, 0.26),
      Offset(0.26, 0.74),
      Offset(0.74, 0.74),
    ],
    5: [
      Offset(0.26, 0.26),
      Offset(0.74, 0.26),
      Offset(0.5, 0.5),
      Offset(0.26, 0.74),
      Offset(0.74, 0.74),
    ],
    6: [
      Offset(0.26, 0.22),
      Offset(0.74, 0.22),
      Offset(0.26, 0.5),
      Offset(0.74, 0.5),
      Offset(0.26, 0.78),
      Offset(0.74, 0.78),
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final dividerPaint = Paint()
      ..color = VibeColors.bgElevated
      ..strokeWidth = 2;

    final pipPaint = Paint()..style = PaintingStyle.fill;

    if (vertical) {
      final midY = size.height / 2;
      canvas.drawLine(
        Offset(5, midY),
        Offset(size.width - 5, midY),
        dividerPaint,
      );
      _drawHalf(
        canvas,
        Rect.fromLTWH(2, 2, size.width - 4, midY - 3),
        left,
        pipPaint,
      );
      _drawHalf(
        canvas,
        Rect.fromLTWH(2, midY + 1, size.width - 4, midY - 3),
        right,
        pipPaint,
      );
    } else {
      final midX = size.width / 2;
      canvas.drawLine(
        Offset(midX, 5),
        Offset(midX, size.height - 5),
        dividerPaint,
      );
      _drawHalf(
        canvas,
        Rect.fromLTWH(2, 2, midX - 3, size.height - 4),
        left,
        pipPaint,
      );
      _drawHalf(
        canvas,
        Rect.fromLTWH(midX + 1, 2, midX - 3, size.height - 4),
        right,
        pipPaint,
      );
    }
  }

  void _drawHalf(Canvas canvas, Rect rect, int count, Paint paint) {
    final pips = _pipLayouts[count] ?? const [];
    paint.color = _pipColor(count);
    final radius = math.min(rect.width, rect.height) * 0.11;
    for (final offset in pips) {
      canvas.drawCircle(
        Offset(
          rect.left + rect.width * offset.dx,
          rect.top + rect.height * offset.dy,
        ),
        radius,
        paint,
      );
    }
  }

  Color _pipColor(int count) {
    return switch (count) {
      5 => const Color(0xFFFF2E93),
      6 => const Color(0xFF007EA7),
      4 => const Color(0xFF2E7D32),
      _ => VibeColors.bgDeep,
    };
  }

  @override
  bool shouldRepaint(covariant _MiniDominoPainter oldDelegate) =>
      oldDelegate.left != left ||
      oldDelegate.right != right ||
      oldDelegate.vertical != vertical;
}
