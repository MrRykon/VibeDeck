import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/party_room.dart';
import '../models/player_profile.dart';
import '../services/ad_manager.dart';
import '../services/firebase_party_service.dart';
import '../services/profile_storage_service.dart';
import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';
import '../widgets/neon_confetti_overlay.dart';
import 'game_definition.dart';

/// Which glowing end of the domino chain a tile is being attached to.
enum ChainEndSide { left, right }

/// Reason a Dominoes round ended.
enum DominoWinReason { emptyHand, blockedBoard }

/// AI skill level for Solo vs Neon Bots matches.
enum BotDifficulty { chill, tacticalPro }

/// Canonical Double-Six domino tile (`0 <= left <= right <= 6`).
class DominoTile {
  const DominoTile(int a, int b)
    : left = a <= b ? a : b,
      right = a <= b ? b : a;

  final int left;
  final int right;

  int get pipSum => left + right;
  bool get isDouble => left == right;
  bool matches(int value) => left == value || right == value;

  factory DominoTile.parse(String encoded) {
    final parts = encoded.split('-');
    final a = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 0) : 0;
    final b = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return DominoTile(a, b);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DominoTile && left == other.left && right == other.right;

  @override
  int get hashCode => Object.hash(left, right);

  @override
  String toString() => '[$left|$right]';
}

/// A domino placed on the chain with oriented visual pip ends.
class PlacedDomino {
  const PlacedDomino({
    required this.tile,
    required this.displayLeft,
    required this.displayRight,
    required this.placedBy,
  });

  final DominoTile tile;
  final int displayLeft;
  final int displayRight;
  final String placedBy;

  factory PlacedDomino.fromBoardEntry(BoardChainEntry entry) {
    return PlacedDomino(
      tile: DominoTile(entry.tileLeft, entry.tileRight),
      displayLeft: entry.displayLeft,
      displayRight: entry.displayRight,
      placedBy: entry.placedBy,
    );
  }
}

/// Player representation inside the offline Pass & Play or Solo vs Bots engine.
class DominoPlayer {
  DominoPlayer({
    required this.id,
    required this.name,
    required this.avatarId,
    List<DominoTile>? hand,
    this.score = 0,
    this.isBot = false,
    this.botDifficulty = BotDifficulty.chill,
  }) : hand = hand ?? [];

  final String id;
  final String name;
  final String avatarId;
  final List<DominoTile> hand;
  final bool isBot;
  final BotDifficulty botDifficulty;
  int score;

  int get remainingPips => hand.fold(0, (sum, tile) => sum + tile.pipSum);
}

/// Pure Dart Double-Six (28 tiles, 2–4 players) Dominoes engine.
class DominoesEngine {
  DominoesEngine({
    required this.players,
    this.allFivesEnabled = false,
    math.Random? random,
  }) : _random = random ?? math.Random() {
    if (players.length < 2 || players.length > 4) {
      throw ArgumentError('Dominoes supports 2 to 4 players.');
    }
    startRound();
  }

  final List<DominoPlayer> players;
  final bool allFivesEnabled;
  final math.Random _random;

  final List<DominoTile> boneyard = [];
  final List<PlacedDomino> boardChain = [];

  int? leftEnd;
  int? rightEnd;
  int currentPlayerIndex = 0;
  int roundNumber = 0;
  int consecutivePasses = 0;

  bool isRoundOver = false;
  int? winnerIndex;
  DominoWinReason? winReason;
  int lastRoundPoints = 0;
  int lastAllFivesBonus = 0;

  /// Generates all 28 unique Double-Six dominoes (`0-0` through `6-6`).
  static List<DominoTile> generateDoubleSixSet() {
    final tiles = <DominoTile>[];
    for (var a = 0; a <= 6; a++) {
      for (var b = a; b <= 6; b++) {
        tiles.add(DominoTile(a, b));
      }
    }
    return tiles;
  }

  DominoPlayer get currentPlayer => players[currentPlayerIndex];

  /// Starts a new round: shuffles 28 tiles, deals hands (7 for 2p, 5 for 3–4p),
  /// leaves remaining tiles in the boneyard, and picks the starting player.
  void startRound({bool shuffle = true}) {
    roundNumber += 1;
    boardChain.clear();
    boneyard.clear();
    leftEnd = null;
    rightEnd = null;
    consecutivePasses = 0;
    isRoundOver = false;
    winnerIndex = null;
    winReason = null;
    lastRoundPoints = 0;

    final set = generateDoubleSixSet();
    if (shuffle) {
      set.shuffle(_random);
    }

    final handSize = players.length == 2 ? 7 : 5;
    var cursor = 0;
    for (final player in players) {
      player.hand
        ..clear()
        ..addAll(set.sublist(cursor, cursor + handSize));
      cursor += handSize;
    }
    boneyard.addAll(set.sublist(cursor));

    currentPlayerIndex = _findStartingPlayerIndex();
  }

  int _findStartingPlayerIndex() {
    var bestIdx = 0;
    var bestDouble = -1;
    var bestPip = -1;

    for (var i = 0; i < players.length; i++) {
      for (final tile in players[i].hand) {
        if (tile.isDouble && tile.left > bestDouble) {
          bestDouble = tile.left;
          bestIdx = i;
        } else if (bestDouble == -1 && tile.pipSum > bestPip) {
          bestPip = tile.pipSum;
          bestIdx = i;
        }
      }
    }
    return bestIdx;
  }

  /// Returns whether [tile] can be legally placed on [side] of the chain.
  bool canPlaceTile(DominoTile tile, ChainEndSide side) {
    if (isRoundOver) return false;
    if (boardChain.isEmpty || leftEnd == null || rightEnd == null) {
      return true;
    }
    final targetEnd = side == ChainEndSide.left ? leftEnd! : rightEnd!;
    return tile.matches(targetEnd);
  }

  /// Legal sides for [tile] on the current chain.
  List<ChainEndSide> legalSidesFor(DominoTile tile) {
    if (isRoundOver) return const [];
    if (boardChain.isEmpty || leftEnd == null || rightEnd == null) {
      return const [ChainEndSide.right];
    }
    final sides = <ChainEndSide>[];
    if (tile.matches(leftEnd!)) sides.add(ChainEndSide.left);
    if (tile.matches(rightEnd!) && rightEnd != leftEnd) {
      sides.add(ChainEndSide.right);
    }
    return sides;
  }

  bool playerHasPlayableTile(int playerIndex) {
    if (isRoundOver) return false;
    final hand = players[playerIndex].hand;
    if (boardChain.isEmpty) return hand.isNotEmpty;
    return hand.any(
      (tile) => tile.matches(leftEnd!) || tile.matches(rightEnd!),
    );
  }

  /// Places [tile] from [playerIndex]'s hand onto [side], orienting pips cleanly.
  bool placeTile(int playerIndex, DominoTile tile, ChainEndSide side) {
    if (isRoundOver || playerIndex != currentPlayerIndex) return false;
    final player = players[playerIndex];
    if (!player.hand.contains(tile)) return false;
    if (!canPlaceTile(tile, side)) return false;

    int displayLeft;
    int displayRight;

    if (boardChain.isEmpty || leftEnd == null || rightEnd == null) {
      displayLeft = tile.left;
      displayRight = tile.right;
      leftEnd = displayLeft;
      rightEnd = displayRight;
      boardChain.add(
        PlacedDomino(
          tile: tile,
          displayLeft: displayLeft,
          displayRight: displayRight,
          placedBy: player.id,
        ),
      );
    } else if (side == ChainEndSide.left) {
      if (tile.right == leftEnd) {
        displayLeft = tile.left;
        displayRight = tile.right;
      } else {
        displayLeft = tile.right;
        displayRight = tile.left;
      }
      leftEnd = displayLeft;
      boardChain.insert(
        0,
        PlacedDomino(
          tile: tile,
          displayLeft: displayLeft,
          displayRight: displayRight,
          placedBy: player.id,
        ),
      );
    } else {
      if (tile.left == rightEnd) {
        displayLeft = tile.left;
        displayRight = tile.right;
      } else {
        displayLeft = tile.right;
        displayRight = tile.left;
      }
      rightEnd = displayRight;
      boardChain.add(
        PlacedDomino(
          tile: tile,
          displayLeft: displayLeft,
          displayRight: displayRight,
          placedBy: player.id,
        ),
      );
    }

    player.hand.remove(tile);
    consecutivePasses = 0;
    lastAllFivesBonus = 0;

    if (allFivesEnabled) {
      final fivesScore = computeAllFivesPoints();
      if (fivesScore > 0) {
        player.score += fivesScore;
        lastAllFivesBonus = fivesScore;
      }
    }

    if (player.hand.isEmpty) {
      _finishRound(playerIndex, DominoWinReason.emptyHand);
      return true;
    }

    currentPlayerIndex = (currentPlayerIndex + 1) % players.length;

    if (boneyard.isEmpty && _isBoardBlocked()) {
      _finishBlockedRound();
    }
    return true;
  }

  /// Computes the All-Fives ("Muggins") open-end sum if it is a positive multiple of 5.
  int computeAllFivesPoints() {
    if (boardChain.isEmpty || leftEnd == null || rightEnd == null) return 0;
    final total = boardChain.length == 1
        ? boardChain.first.displayLeft + boardChain.first.displayRight
        : leftEnd! + rightEnd!;
    return (total > 0 && total % 5 == 0) ? total : 0;
  }

  /// Chooses a legal move for a bot player based on [difficulty].
  ({DominoTile tile, ChainEndSide side})? pickBotMove(
    int playerIndex, {
    required BotDifficulty difficulty,
  }) {
    final hand = players[playerIndex].hand;
    final candidates = <({DominoTile tile, ChainEndSide side, int score})>[];

    for (final tile in hand) {
      for (final side in legalSidesFor(tile)) {
        var heuristic = tile.pipSum;
        if (allFivesEnabled) {
          final simulatedSum = _simulateOpenSum(tile, side);
          if (simulatedSum > 0 && simulatedSum % 5 == 0) {
            heuristic += simulatedSum * 3;
          }
        }
        if (tile.isDouble) heuristic += 2;
        candidates.add((tile: tile, side: side, score: heuristic));
      }
    }
    if (candidates.isEmpty) return null;

    if (difficulty == BotDifficulty.chill) {
      final pick = candidates[_random.nextInt(candidates.length)];
      return (tile: pick.tile, side: pick.side);
    }

    candidates.sort((a, b) => b.score.compareTo(a.score));
    final best = candidates.first;
    return (tile: best.tile, side: best.side);
  }

  int _simulateOpenSum(DominoTile tile, ChainEndSide side) {
    if (boardChain.isEmpty || leftEnd == null || rightEnd == null) {
      return tile.pipSum;
    }
    if (side == ChainEndSide.left) {
      final newLeft = tile.right == leftEnd ? tile.left : tile.right;
      return newLeft + rightEnd!;
    } else {
      final newRight = tile.left == rightEnd ? tile.right : tile.left;
      return leftEnd! + newRight;
    }
  }

  /// Draws one tile from the boneyard for [playerIndex].
  DominoTile? drawFromBoneyard(int playerIndex) {
    if (isRoundOver || playerIndex != currentPlayerIndex) return null;
    if (boneyard.isEmpty) return null;
    final tile = boneyard.removeLast();
    players[playerIndex].hand.add(tile);
    consecutivePasses = 0;
    return tile;
  }

  /// Passes the turn strictly when [playerIndex] has no matching tile AND the
  /// boneyard is empty.
  bool passTurn(int playerIndex) {
    if (isRoundOver || playerIndex != currentPlayerIndex) return false;
    if (boneyard.isNotEmpty) return false;
    if (playerHasPlayableTile(playerIndex)) return false;

    consecutivePasses += 1;
    if (consecutivePasses >= players.length) {
      _finishBlockedRound();
      return true;
    }
    currentPlayerIndex = (currentPlayerIndex + 1) % players.length;
    return true;
  }

  bool _isBoardBlocked() {
    for (var i = 0; i < players.length; i++) {
      if (playerHasPlayableTile(i)) return false;
    }
    return true;
  }

  void _finishBlockedRound() {
    var bestIdx = 0;
    var lowestPips = players.first.remainingPips;
    for (var i = 1; i < players.length; i++) {
      final pips = players[i].remainingPips;
      if (pips < lowestPips) {
        lowestPips = pips;
        bestIdx = i;
      }
    }
    _finishRound(bestIdx, DominoWinReason.blockedBoard);
  }

  void _finishRound(int winningPlayerIndex, DominoWinReason reason) {
    var opponentPips = 0;
    for (var i = 0; i < players.length; i++) {
      if (i != winningPlayerIndex) {
        opponentPips += players[i].remainingPips;
      }
    }
    final awarded = opponentPips < 5 ? 5 : opponentPips;
    players[winningPlayerIndex].score += awarded;
    isRoundOver = true;
    winnerIndex = winningPlayerIndex;
    winReason = reason;
    lastRoundPoints = awarded;
  }
}

/// Self-contained Dominoes game module (Double-Six, 2–4 Players, Active / Playable).
abstract final class DominoesGame {
  static const String gameId = 'dominoes';
  static const Color accentColor = VibeColors.electricCyan;

  static VibeGameDefinition definition({VoidCallback? onOpen}) {
    return VibeGameDefinition(
      id: gameId,
      title: 'Dominoes',
      tagline: 'Classic Double-Six • Drag or tap to slam!',
      accentColor: accentColor,
      icon: Icons.grid_view_rounded,
      isLocked: false,
      playerCountLabel: '2–4 Players',
      rulesSummary:
          '28-tile Double-Six set. Draw from the boneyard or pass. Empty your '
          'hand first (or hold the lowest pip total on a blocked board) to win '
          'the round!',
      onOpen: onOpen,
    );
  }

  /// Opens the Dominoes mode selector (Pass & Play, Solo vs Bots, or Party Room).
  static void openModeSelector(
    BuildContext context, {
    required ProfileStorageService profileService,
    required VoidCallback onSelectPartyRoom,
  }) {
    Navigator.of(context).push(
      VibePageRoute(
        builder: (_) => DominoesModeSelectorScreen(
          profileService: profileService,
          onSelectPartyRoom: onSelectPartyRoom,
        ),
      ),
    );
  }

  /// Launches an instant Solo vs Neon Bots match directly from the Welcome lounge.
  static void openQuickSoloVsBots(
    BuildContext context, {
    required ProfileStorageService profileService,
    int botCount = 1,
    BotDifficulty difficulty = BotDifficulty.tacticalPro,
    bool allFivesEnabled = true,
    bool blitzEnabled = false,
  }) {
    final profile = profileService.profile;
    final botDefs = const [
      (name: 'VoltBot', avatarId: 'vibe_bot'),
      (name: 'DiscoAI', avatarId: 'disco_skull'),
      (name: 'AlienX', avatarId: 'acid_alien'),
    ];
    final players = <DominoPlayer>[
      DominoPlayer(
        id: 'local_0',
        name: profile.displayName,
        avatarId: profile.avatarId,
      ),
      ...List.generate(botCount.clamp(1, 3), (i) {
        final b = botDefs[i % botDefs.length];
        return DominoPlayer(
          id: 'bot_$i',
          name: b.name,
          avatarId: b.avatarId,
          isBot: true,
          botDifficulty: difficulty,
        );
      }),
    ];

    Navigator.of(context).push(
      VibePageRoute(
        builder: (_) => DominoesBoardScreen.passAndPlay(
          players: players,
          profileService: profileService,
          allFivesEnabled: allFivesEnabled,
          blitzEnabled: blitzEnabled,
          initialPrivacyCurtain: false,
        ),
      ),
    );
  }
}

/// Mode selector screen letting players pick offline Pass & Play, Solo vs Neon
/// Bots, or online Party Room with optional All-Fives & Blitz house rules.
class DominoesModeSelectorScreen extends StatefulWidget {
  const DominoesModeSelectorScreen({
    super.key,
    required this.profileService,
    required this.onSelectPartyRoom,
  });

  final ProfileStorageService profileService;
  final VoidCallback onSelectPartyRoom;

  @override
  State<DominoesModeSelectorScreen> createState() =>
      _DominoesModeSelectorScreenState();
}

class _DominoesModeSelectorScreenState
    extends State<DominoesModeSelectorScreen> {
  int _playerCount = 2;
  int _botCount = 1;
  BotDifficulty _botDifficulty = BotDifficulty.tacticalPro;
  bool _allFivesEnabled = false;
  bool _blitzEnabled = false;
  late final List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    final localName = widget.profileService.profile.displayName;
    _controllers = [
      TextEditingController(text: localName),
      TextEditingController(text: 'Player 2'),
      TextEditingController(text: 'Player 3'),
      TextEditingController(text: 'Player 4'),
    ];
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _startPassAndPlay() {
    final avatarIds = PresetAvatars.all.map((a) => a.id).toList();
    final players = List.generate(_playerCount, (i) {
      final raw = _controllers[i].text.trim();
      final name = raw.isEmpty ? 'Player ${i + 1}' : raw;
      final avatarId = i == 0
          ? widget.profileService.profile.avatarId
          : avatarIds[i % avatarIds.length];
      return DominoPlayer(id: 'local_$i', name: name, avatarId: avatarId);
    });

    Navigator.of(context).push(
      VibePageRoute(
        builder: (_) => DominoesBoardScreen.passAndPlay(
          players: players,
          profileService: widget.profileService,
          allFivesEnabled: _allFivesEnabled,
          blitzEnabled: _blitzEnabled,
        ),
      ),
    );
  }

  void _startSoloVsBots() {
    DominoesGame.openQuickSoloVsBots(
      context,
      profileService: widget.profileService,
      botCount: _botCount,
      difficulty: _botDifficulty,
      allFivesEnabled: _allFivesEnabled,
      blitzEnabled: _blitzEnabled,
    );
  }

  @override
  Widget build(BuildContext context) {
    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Dominoes Mode')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  CartoonCard(
                    borderColor: VibeColors.warmGold,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              color: VibeColors.warmGold,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'House Rules (Optional)',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            NeonBadge(
                              label: 'SPICE IT UP',
                              color: VibeColors.warmGold,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Material(
                          type: MaterialType.transparency,
                          child: Column(
                            children: [
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                activeThumbColor: VibeColors.warmGold,
                                title: const Text(
                                  '🔥 All-Fives Bonus ("Muggins")',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                subtitle: const Text(
                                  'Open ends summing to a multiple of 5 score instantly!',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: VibeColors.textMuted,
                                  ),
                                ),
                                value: _allFivesEnabled,
                                onChanged: (v) =>
                                    setState(() => _allFivesEnabled = v),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                activeThumbColor: VibeColors.hotMagenta,
                                title: const Text(
                                  '⚡ 15s Blitz Turn Timer',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                subtitle: const Text(
                                  'Fast-paced countdown bar on every turn.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: VibeColors.textMuted,
                                  ),
                                ),
                                value: _blitzEnabled,
                                onChanged: (v) =>
                                    setState(() => _blitzEnabled = v),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CartoonCard(
                    borderColor: VibeColors.comingSoonViolet,
                    glow: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.smart_toy_rounded,
                              color: VibeColors.comingSoonViolet,
                              size: 26,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Solo vs Neon Bots',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            NeonBadge(
                              label: 'AI PRACTICE',
                              color: VibeColors.comingSoonViolet,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Warm up solo against Chill or Tactical Pro AI bots '
                          'offline (does not affect online Party Room stats).',
                          style: TextStyle(
                            color: VibeColors.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [1, 2, 3].map((count) {
                            final selected = _botCount == count;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: count == 3 ? 0 : 8,
                                ),
                                child: BouncyCartoonButton(
                                  height: 38,
                                  padding: EdgeInsets.zero,
                                  backgroundColor: selected
                                      ? VibeColors.comingSoonViolet
                                      : VibeColors.bgDeep,
                                  borderColor: selected
                                      ? VibeColors.borderDark
                                      : VibeColors.surfaceLight,
                                  onPressed: () =>
                                      setState(() => _botCount = count),
                                  child: Text(
                                    '$count Bot${count > 1 ? 's' : ''}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: selected
                                          ? VibeColors.bgDeep
                                          : VibeColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: BouncyCartoonButton(
                                height: 38,
                                padding: EdgeInsets.zero,
                                backgroundColor:
                                    _botDifficulty == BotDifficulty.chill
                                    ? VibeColors.electricCyan
                                    : VibeColors.bgDeep,
                                borderColor:
                                    _botDifficulty == BotDifficulty.chill
                                    ? VibeColors.borderDark
                                    : VibeColors.surfaceLight,
                                onPressed: () => setState(
                                  () => _botDifficulty = BotDifficulty.chill,
                                ),
                                child: Text(
                                  'CHILL AI',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: _botDifficulty == BotDifficulty.chill
                                        ? VibeColors.bgDeep
                                        : VibeColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: BouncyCartoonButton(
                                height: 38,
                                padding: EdgeInsets.zero,
                                backgroundColor:
                                    _botDifficulty == BotDifficulty.tacticalPro
                                    ? VibeColors.hotMagenta
                                    : VibeColors.bgDeep,
                                borderColor:
                                    _botDifficulty == BotDifficulty.tacticalPro
                                    ? VibeColors.borderDark
                                    : VibeColors.surfaceLight,
                                onPressed: () => setState(
                                  () => _botDifficulty =
                                      BotDifficulty.tacticalPro,
                                ),
                                child: Text(
                                  'TACTICAL PRO',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color:
                                        _botDifficulty ==
                                            BotDifficulty.tacticalPro
                                        ? VibeColors.textPrimary
                                        : VibeColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        BouncyCartoonButton(
                          backgroundColor: VibeColors.comingSoonViolet,
                          onPressed: _startSoloVsBots,
                          child: const Text(
                            'PLAY SOLO vs BOTS',
                            style: TextStyle(
                              color: VibeColors.bgDeep,
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CartoonCard(
                    borderColor: VibeColors.electricCyan,
                    glow: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.phone_android_rounded,
                              color: VibeColors.electricCyan,
                              size: 26,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Pass & Play (1 Phone)',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const NeonBadge(
                              label: 'OFFLINE',
                              color: VibeColors.electricCyan,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Play completely offline with up to 4 friends on one '
                          'phone. Scores are NOT saved to your local profile.',
                          style: TextStyle(
                            color: VibeColors.textMuted,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Players',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: VibeColors.electricCyan,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [2, 3, 4].map((count) {
                            final selected = _playerCount == count;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: count == 4 ? 0 : 8,
                                ),
                                child: BouncyCartoonButton(
                                  height: 44,
                                  padding: EdgeInsets.zero,
                                  backgroundColor: selected
                                      ? VibeColors.electricCyan
                                      : VibeColors.bgDeep,
                                  borderColor: selected
                                      ? VibeColors.borderDark
                                      : VibeColors.surfaceLight,
                                  glowColor: selected
                                      ? VibeColors.electricCyan
                                      : null,
                                  onPressed: () {
                                    setState(() => _playerCount = count);
                                  },
                                  child: Text(
                                    '$count Players',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: selected
                                          ? VibeColors.bgDeep
                                          : VibeColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        ...List.generate(_playerCount, (i) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TextField(
                              controller: _controllers[i],
                              maxLength: 18,
                              decoration: InputDecoration(
                                counterText: '',
                                labelText: 'Player ${i + 1} Name',
                                labelStyle: const TextStyle(
                                  color: VibeColors.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                                prefixIcon: const Icon(
                                  Icons.person_rounded,
                                  color: VibeColors.electricCyan,
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 8),
                        BouncyCartoonButton(
                          backgroundColor: VibeColors.electricCyan,
                          onPressed: _startPassAndPlay,
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.play_arrow_rounded,
                                color: VibeColors.bgDeep,
                                size: 22,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'START PASS & PLAY',
                                style: TextStyle(
                                  color: VibeColors.bgDeep,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  CartoonCard(
                    borderColor: VibeColors.acidLime,
                    glow: true,
                    onTap: widget.onSelectPartyRoom,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.wifi_tethering_rounded,
                              color: VibeColors.acidLime,
                              size: 26,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Party Room (Online)',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const NeonBadge(
                              label: 'SAVES STATS',
                              color: VibeColors.acidLime,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Host or join a 4-character room code over Wi-Fi or '
                          'Cellular via Firebase Realtime Database. Wins and '
                          'points save locally to your VibeDeck profile!',
                          style: TextStyle(
                            color: VibeColors.textMuted,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        BouncyCartoonButton(
                          backgroundColor: VibeColors.acidLime,
                          onPressed: widget.onSelectPartyRoom,
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.groups_rounded,
                                color: VibeColors.bgDeep,
                                size: 22,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'OPEN PARTY ROOM',
                                style: TextStyle(
                                  color: VibeColors.bgDeep,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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

/// Interactive Dominoes board screen supporting both offline Pass & Play and
/// live Firebase Realtime Database Party Rooms (zero banner ads on board).
class DominoesBoardScreen extends StatefulWidget {
  const DominoesBoardScreen.passAndPlay({
    super.key,
    required this.players,
    required this.profileService,
    this.initialEngine,
    this.initialPrivacyCurtain = true,
    this.allFivesEnabled = false,
    this.blitzEnabled = false,
  }) : mode = GameSessionMode.passAndPlay,
       roomCode = null,
       partyRoom = null,
       localUid = null,
       partyService = null;

  const DominoesBoardScreen.partyRoom({
    super.key,
    required this.roomCode,
    required this.partyRoom,
    required this.localUid,
    required this.partyService,
    required this.profileService,
  }) : mode = GameSessionMode.partyRoom,
       players = const [],
       initialEngine = null,
       initialPrivacyCurtain = false,
       allFivesEnabled = false,
       blitzEnabled = false;

  final GameSessionMode mode;
  final List<DominoPlayer> players;
  final ProfileStorageService profileService;
  final DominoesEngine? initialEngine;
  final bool initialPrivacyCurtain;
  final bool allFivesEnabled;
  final bool blitzEnabled;

  final String? roomCode;
  final PartyRoomState? partyRoom;
  final String? localUid;
  final FirebasePartyService? partyService;

  @override
  State<DominoesBoardScreen> createState() => _DominoesBoardScreenState();
}

class _DominoesBoardScreenState extends State<DominoesBoardScreen>
    with SingleTickerProviderStateMixin {
  DominoesEngine? _engine;
  final ScrollController _chainScrollController = ScrollController();
  late final AnimationController _shakeController;
  Timer? _botTimer;
  Timer? _blitzTimer;
  Timer? _tauntTimer;

  static const int _blitzTurnSeconds = 15;
  static const List<String> _taunts = [
    '🔥 SLAM!',
    '🧱 BLOCKED!',
    '👀 SWEATING?',
    '👑 TOO EASY',
    '🎲 LUCKY!',
  ];

  bool _privacyCurtainEnabled = true;
  bool _isHandHidden = false;
  DominoTile? _selectedTileForChoice;
  String? _statusBanner;
  String? _activeTaunt;
  int _blitzRemaining = _blitzTurnSeconds;
  bool _confettiActive = false;
  int _confettiKey = 0;
  int _lastRecordedOnlineRound = -1;
  bool _onlineRoundModalShown = false;

  @override
  void initState() {
    super.initState();
    _privacyCurtainEnabled = widget.initialPrivacyCurtain;
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    if (widget.mode == GameSessionMode.passAndPlay) {
      _engine =
          widget.initialEngine ??
          DominoesEngine(
            players: widget.players,
            allFivesEnabled: widget.allFivesEnabled,
          );
      _scheduleBotTurnIfNeeded();
      _restartBlitzTimer();
    } else {
      _maybeRecordOnlineRoundEnd();
    }
  }

  @override
  void didUpdateWidget(covariant DominoesBoardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode == GameSessionMode.partyRoom) {
      final oldRound = oldWidget.partyRoom?.roundNumber;
      final newRound = widget.partyRoom?.roundNumber;
      if (newRound != oldRound) {
        _onlineRoundModalShown = false;
        _selectedTileForChoice = null;
      }
      _maybeRecordOnlineRoundEnd();
    }
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _blitzTimer?.cancel();
    _tauntTimer?.cancel();
    _chainScrollController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  bool get _isOnline => widget.mode == GameSessionMode.partyRoom;

  bool get _isCurrentPlayerBot =>
      !_isOnline && (_engine?.currentPlayer.isBot ?? false);

  void _triggerImpactFeedback() {
    HapticFeedback.mediumImpact();
    _shakeController.forward(from: 0);
  }

  void _showTaunt(String taunt) {
    HapticFeedback.selectionClick();
    _tauntTimer?.cancel();
    setState(() => _activeTaunt = taunt);
    _tauntTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _activeTaunt = null);
    });
  }

  void _restartBlitzTimer() {
    _blitzTimer?.cancel();
    if (_isOnline || !widget.blitzEnabled || _isRoundOver) return;
    _blitzRemaining = _blitzTurnSeconds;
    _blitzTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isRoundOver) {
        timer.cancel();
        return;
      }
      if (_blitzRemaining <= 1) {
        timer.cancel();
        setState(() {
          _blitzRemaining = 0;
          _statusBanner = '⚡ Blitz time up — make your move!';
        });
      } else {
        setState(() => _blitzRemaining -= 1);
      }
    });
  }

  void _scheduleBotTurnIfNeeded() {
    _botTimer?.cancel();
    if (_isOnline || _engine == null || _engine!.isRoundOver) return;
    final current = _engine!.currentPlayer;
    if (!current.isBot) return;

    _botTimer = Timer(const Duration(milliseconds: 600), () async {
      if (!mounted || _engine == null || _engine!.isRoundOver) return;
      final idx = _engine!.currentPlayerIndex;
      if (!_engine!.players[idx].isBot) return;

      final move = _engine!.pickBotMove(
        idx,
        difficulty: _engine!.players[idx].botDifficulty,
      );
      if (move != null) {
        await _attemptPlaceTile(move.tile, move.side);
      } else if (_engine!.boneyard.isNotEmpty) {
        await _handleDrawTile();
        _scheduleBotTurnIfNeeded();
      } else {
        await _handlePassTurn();
      }
    });
  }

  void _scrollChainToEnd(ChainEndSide side) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chainScrollController.hasClients) return;
      final target = side == ChainEndSide.left
          ? 0.0
          : _chainScrollController.position.maxScrollExtent;
      _chainScrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _maybeRecordOnlineRoundEnd() {
    final room = widget.partyRoom;
    final myUid = widget.localUid;
    if (room == null || myUid == null) return;
    if (room.status != PartyRoomStatus.finished) return;
    if (room.roundNumber == _lastRecordedOnlineRound) return;

    _lastRecordedOnlineRound = room.roundNumber;
    final won = room.winnerUid == myUid;
    final earned = won ? room.lastRoundPoints : 0;

    widget.profileService.recordGameResult(
      mode: GameSessionMode.partyRoom,
      gameId: DominoesGame.gameId,
      won: won,
      pointsEarned: earned,
    );

    if (!_onlineRoundModalShown) {
      _onlineRoundModalShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        setState(() {
          _confettiActive = true;
          _confettiKey += 1;
        });
        _showRoundEndModal();
      });
    }
  }

  Future<void> _handleTileTap(DominoTile tile) async {
    final sides = _legalSidesFor(tile);
    if (sides.isEmpty) {
      HapticFeedback.selectionClick();
      setState(() {
        _statusBanner = 'Tile $tile does not match either glowing end.';
      });
      return;
    }

    if (sides.length == 1) {
      await _attemptPlaceTile(tile, sides.first);
    } else {
      setState(() {
        _selectedTileForChoice = tile;
        _statusBanner = 'Tap LEFT or RIGHT glowing end to snap $tile!';
      });
    }
  }

  Future<void> _attemptPlaceTile(DominoTile tile, ChainEndSide side) async {
    if (_isOnline) {
      final service = widget.partyService;
      final code = widget.roomCode;
      if (service == null || code == null) return;
      try {
        await service.submitDominoMove(
          roomCode: code,
          tileLeft: tile.left,
          tileRight: tile.right,
          placeOnLeft: side == ChainEndSide.left,
        );
        _triggerImpactFeedback();
        setState(() {
          _selectedTileForChoice = null;
          _statusBanner = null;
        });
        _scrollChainToEnd(side);
      } catch (error) {
        setState(() => _statusBanner = 'Move rejected: $error');
      }
      return;
    }

    final engine = _engine!;
    final activeIdx = engine.currentPlayerIndex;
    final prevTurn = activeIdx;
    final ok = engine.placeTile(activeIdx, tile, side);
    if (!ok) {
      setState(() => _statusBanner = 'That tile does not match that end.');
      return;
    }

    _triggerImpactFeedback();
    _scrollChainToEnd(side);

    final fivesBonus = engine.lastAllFivesBonus;
    setState(() {
      _selectedTileForChoice = null;
      _statusBanner = fivesBonus > 0
          ? '🔥 +$fivesBonus ALL-FIVES BONUS!'
          : null;
      if (!engine.isRoundOver &&
          _privacyCurtainEnabled &&
          engine.currentPlayerIndex != prevTurn &&
          !engine.currentPlayer.isBot) {
        _isHandHidden = true;
      }
    });

    if (engine.isRoundOver) {
      _blitzTimer?.cancel();
      _botTimer?.cancel();
      HapticFeedback.heavyImpact();
      setState(() {
        _confettiActive = true;
        _confettiKey += 1;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showRoundEndModal();
      });
    } else {
      _restartBlitzTimer();
      _scheduleBotTurnIfNeeded();
    }
  }

  Future<void> _handleDrawTile() async {
    if (_isOnline) {
      final service = widget.partyService;
      final code = widget.roomCode;
      if (service == null || code == null) return;
      await service.drawDominoTile(code);
      HapticFeedback.lightImpact();
      setState(() => _statusBanner = 'Drew a tile from the boneyard.');
      return;
    }

    final engine = _engine!;
    final drawn = engine.drawFromBoneyard(engine.currentPlayerIndex);
    if (drawn != null) {
      HapticFeedback.lightImpact();
      setState(() {
        _statusBanner = 'Drew $drawn from the boneyard!';
      });
    }
  }

  Future<void> _handlePassTurn() async {
    if (_isOnline) {
      final service = widget.partyService;
      final code = widget.roomCode;
      if (service == null || code == null) return;
      await service.passDominoTurn(code);
      HapticFeedback.selectionClick();
      setState(() => _statusBanner = 'Passed turn.');
      return;
    }

    final engine = _engine!;
    final ok = engine.passTurn(engine.currentPlayerIndex);
    if (!ok) return;

    HapticFeedback.selectionClick();
    setState(() {
      _selectedTileForChoice = null;
      _statusBanner = 'Turn passed.';
      if (!engine.isRoundOver &&
          _privacyCurtainEnabled &&
          !engine.currentPlayer.isBot) {
        _isHandHidden = true;
      }
    });

    if (engine.isRoundOver) {
      _blitzTimer?.cancel();
      _botTimer?.cancel();
      HapticFeedback.heavyImpact();
      setState(() {
        _confettiActive = true;
        _confettiKey += 1;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showRoundEndModal();
      });
    } else {
      _restartBlitzTimer();
      _scheduleBotTurnIfNeeded();
    }
  }

  List<PlacedDomino> get _chain {
    if (_isOnline) {
      return (widget.partyRoom?.boardChain ?? const [])
          .map(PlacedDomino.fromBoardEntry)
          .toList();
    }
    return _engine!.boardChain;
  }

  int? get _leftEnd => _isOnline ? widget.partyRoom?.leftEnd : _engine!.leftEnd;
  int? get _rightEnd =>
      _isOnline ? widget.partyRoom?.rightEnd : _engine!.rightEnd;

  int get _boneyardCount => _isOnline
      ? (widget.partyRoom?.boneyardCount ?? 0)
      : _engine!.boneyard.length;

  bool get _isMyTurn {
    if (!_isOnline) return !_isCurrentPlayerBot;
    return widget.partyRoom?.currentTurn == widget.localUid &&
        widget.partyRoom?.status == PartyRoomStatus.playing;
  }

  List<DominoTile> get _activeHand {
    if (_isOnline) {
      final encoded =
          widget.partyRoom?.playerHands[widget.localUid] ?? const [];
      return encoded.map(DominoTile.parse).toList();
    }
    return _engine!.currentPlayer.hand;
  }

  List<ChainEndSide> _legalSidesFor(DominoTile tile) {
    if (!_isMyTurn) return const [];
    final isOver = _isOnline
        ? widget.partyRoom?.status == PartyRoomStatus.finished
        : _engine!.isRoundOver;
    if (isOver) return const [];

    if (_chain.isEmpty || _leftEnd == null || _rightEnd == null) {
      return const [ChainEndSide.right];
    }
    final sides = <ChainEndSide>[];
    if (tile.matches(_leftEnd!)) sides.add(ChainEndSide.left);
    if (tile.matches(_rightEnd!) && _rightEnd != _leftEnd) {
      sides.add(ChainEndSide.right);
    }
    return sides;
  }

  bool get _canPlayAnyTile {
    return _activeHand.any((tile) => _legalSidesFor(tile).isNotEmpty);
  }

  bool get _isRoundOver => _isOnline
      ? widget.partyRoom?.status == PartyRoomStatus.finished
      : _engine!.isRoundOver;

  void _showRoundEndModal() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final isOnline = _isOnline;
        String winnerName = 'Winner';
        PresetAvatar winnerAvatar = PresetAvatars.all.first;
        String reasonLabel = 'DOMINO!';
        int pointsAwarded = 0;
        List<({String name, String avatarId, int score, int? pipsLeft})> rows =
            [];

        if (isOnline && widget.partyRoom != null) {
          final room = widget.partyRoom!;
          final winner = room.players[room.winnerUid];
          winnerName = winner?.name ?? 'Winner';
          winnerAvatar = PresetAvatars.byId(winner?.avatar ?? 'cyber_fox');
          reasonLabel = room.winReason == 'blocked'
              ? 'BLOCKED BOARD!'
              : 'DOMINO!';
          pointsAwarded = room.lastRoundPoints;
          rows = room.orderedPlayers
              .map(
                (p) => (
                  name: p.name,
                  avatarId: p.avatar,
                  score: p.score,
                  pipsLeft: null,
                ),
              )
              .toList();
        } else {
          final engine = _engine!;
          final winner = engine.players[engine.winnerIndex ?? 0];
          winnerName = winner.name;
          winnerAvatar = PresetAvatars.byId(winner.avatarId);
          reasonLabel = engine.winReason == DominoWinReason.blockedBoard
              ? 'BLOCKED BOARD!'
              : 'DOMINO!';
          pointsAwarded = engine.lastRoundPoints;
          rows = engine.players
              .map(
                (p) => (
                  name: p.name,
                  avatarId: p.avatarId,
                  score: p.score,
                  pipsLeft: p.remainingPips,
                ),
              )
              .toList();
        }

        final isHost = !isOnline || widget.partyRoom?.hostId == widget.localUid;

        return Dialog(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NeonBadge(
                  label: reasonLabel,
                  color: VibeColors.warmGold,
                  icon: Icons.emoji_events_rounded,
                  filled: true,
                ),
                const SizedBox(height: 14),
                NeonAvatarBadge(
                  avatar: winnerAvatar,
                  size: 66,
                  isActiveTurn: true,
                  showTurnTag: false,
                ),
                const SizedBox(height: 10),
                Text(
                  '$winnerName Wins!',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: VibeColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '+$pointsAwarded pts this round',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: VibeColors.acidLime,
                  ),
                ),
                const SizedBox(height: 10),
                NeonBadge(
                  label: isOnline
                      ? 'SAVED TO LOCAL PROFILE'
                      : 'PASS & PLAY • STATS NOT SAVED',
                  color: isOnline ? VibeColors.acidLime : VibeColors.hotMagenta,
                ),
                const SizedBox(height: 14),
                ...rows.map((r) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: VibeColors.bgDeep,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: VibeColors.surfaceLight,
                          width: 2.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          NeonAvatarBadge(
                            avatar: PresetAvatars.byId(r.avatarId),
                            size: 32,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              r.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (r.pipsLeft != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Text(
                                '${r.pipsLeft} pips',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: VibeColors.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          Text(
                            '${r.score} pts',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: VibeColors.warmGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: BouncyCartoonButton(
                        height: 46,
                        padding: EdgeInsets.zero,
                        backgroundColor: VibeColors.surfaceLight,
                        borderColor: VibeColors.electricCyan,
                        onPressed: () async {
                          Navigator.of(dialogContext).pop();
                          await AdManager.instance
                              .showInterstitialOnMatchBreak();
                          if (mounted) Navigator.of(context).pop();
                        },
                        child: const Text(
                          'FINISH',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: VibeColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BouncyCartoonButton(
                        height: 46,
                        padding: EdgeInsets.zero,
                        backgroundColor: VibeColors.acidLime,
                        enabled: isHost,
                        onPressed: isHost
                            ? () async {
                                Navigator.of(dialogContext).pop();
                                if (isOnline) {
                                  await widget.partyService?.startDominoesRound(
                                    widget.roomCode!,
                                  );
                                } else {
                                  setState(() {
                                    _engine!.startRound();
                                    _confettiActive = false;
                                    _selectedTileForChoice = null;
                                    _isHandHidden = _privacyCurtainEnabled;
                                    _statusBanner = null;
                                  });
                                  _restartBlitzTimer();
                                  _scheduleBotTurnIfNeeded();
                                }
                              }
                            : null,
                        child: Text(
                          isHost ? 'NEXT ROUND' : 'WAITING...',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: VibeColors.bgDeep,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chain = _chain;
    final leftEnd = _leftEnd;
    final rightEnd = _rightEnd;
    final activeHand = _activeHand;
    final canPlayAny = _canPlayAnyTile;

    return VibeScaffoldBackground(
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              title: Row(
                children: [
                  Text(_isOnline ? 'Room ${widget.roomCode}' : 'Dominoes'),
                  const SizedBox(width: 8),
                  NeonBadge(
                    label: _isOnline ? 'PARTY ROOM' : 'OFFLINE',
                    color: _isOnline
                        ? VibeColors.acidLime
                        : VibeColors.hotMagenta,
                  ),
                ],
              ),
              actions: [
                if (!_isOnline)
                  IconButton(
                    tooltip: 'Toggle pass-phone curtain',
                    onPressed: () {
                      setState(() {
                        _privacyCurtainEnabled = !_privacyCurtainEnabled;
                        if (!_privacyCurtainEnabled) _isHandHidden = false;
                      });
                    },
                    icon: Icon(
                      _privacyCurtainEnabled
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      color: VibeColors.electricCyan,
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              child: AnimatedBuilder(
                animation: _shakeController,
                builder: (context, child) {
                  final t = _shakeController.value;
                  final offset = (t == 0 || t == 1)
                      ? 0.0
                      : math.sin(t * math.pi * 6) * 6.0 * (1.0 - t);
                  return Transform.translate(
                    offset: Offset(offset, 0),
                    child: child,
                  );
                },
                child: Column(
                  children: [
                    _buildPlayersStrip(),
                    if ((!_isOnline &&
                            (widget.allFivesEnabled || widget.blitzEnabled)) ||
                        _isCurrentPlayerBot)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (!_isOnline && widget.allFivesEnabled)
                              const NeonBadge(
                                label: '🔥 ALL-FIVES',
                                color: VibeColors.hotMagenta,
                              ),
                            if (!_isOnline && widget.blitzEnabled)
                              NeonBadge(
                                label: '⚡ ${_blitzRemaining}s',
                                color: _blitzRemaining <= 5
                                    ? VibeColors.hotMagenta
                                    : VibeColors.warmGold,
                              ),
                            if (_isCurrentPlayerBot)
                              NeonBadge(
                                label:
                                    '🤖 ${_engine!.currentPlayer.name} thinking...',
                                color: VibeColors.electricCyan,
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: _buildBoardArea(chain, leftEnd, rightEnd),
                      ),
                    ),
                    if (_selectedTileForChoice != null)
                      _buildEndChoiceBar(
                        _selectedTileForChoice!,
                        leftEnd,
                        rightEnd,
                      ),
                    if (_statusBanner != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                        child: Text(
                          _statusBanner!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: VibeColors.warmGold,
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    _buildTauntsBar(),
                    const SizedBox(height: 6),
                    _buildHandDock(activeHand, canPlayAny),
                  ],
                ),
              ),
            ),
          ),
          if (_activeTaunt != null)
            Positioned(
              left: 24,
              right: 24,
              bottom: 220,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      key: ValueKey(_activeTaunt),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: VibeColors.surfaceCard,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: VibeColors.warmGold,
                          width: 3,
                        ),
                        boxShadow: [
                          const BoxShadow(
                            color: VibeColors.borderDark,
                            offset: Offset(0, 5),
                            blurRadius: 0,
                          ),
                          BoxShadow(
                            color: VibeColors.warmGold.withValues(alpha: 0.45),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                      child: Text(
                        _activeTaunt!,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                          color: VibeColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (!_isOnline && _isHandHidden && !_isRoundOver)
            _buildPrivacyCurtain(),
          NeonConfettiOverlay(
            isPlaying: _confettiActive,
            triggerKey: _confettiKey,
          ),
        ],
      ),
    );
  }

  Widget _buildTauntsBar() {
    return SizedBox(
      height: 32,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        scrollDirection: Axis.horizontal,
        itemCount: _taunts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final taunt = _taunts[index];
          return GestureDetector(
            onTap: () => _showTaunt(taunt),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: VibeColors.surfaceCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: VibeColors.hotMagenta.withValues(alpha: 0.7),
                  width: 2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: VibeColors.borderDark,
                    offset: Offset(0, 2),
                    blurRadius: 0,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                taunt,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.textPrimary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlayersStrip() {
    final entries = _isOnline
        ? (widget.partyRoom?.orderedPlayers ?? const [])
              .map(
                (p) => (
                  name: p.name,
                  avatarId: p.avatar,
                  handCount: p.handCount,
                  score: p.score,
                  isActive: p.uid == widget.partyRoom?.currentTurn,
                ),
              )
              .toList()
        : List.generate(_engine!.players.length, (i) {
            final p = _engine!.players[i];
            return (
              name: p.name,
              avatarId: p.avatarId,
              handCount: p.hand.length,
              score: p.score,
              isActive: i == _engine!.currentPlayerIndex,
            );
          });

    return SizedBox(
      height: 94,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final entry = entries[index];
          return Container(
            width: 162,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: VibeColors.surfaceCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: entry.isActive
                    ? VibeColors.electricCyan
                    : VibeColors.surfaceLight,
                width: entry.isActive ? 3.0 : 2.5,
              ),
              boxShadow: [
                const BoxShadow(
                  color: VibeColors.borderDark,
                  offset: Offset(0, 4),
                  blurRadius: 0,
                ),
                if (entry.isActive)
                  BoxShadow(
                    color: VibeColors.electricCyan.withValues(alpha: 0.42),
                    blurRadius: 14,
                  ),
              ],
            ),
            child: Row(
              children: [
                NeonAvatarBadge(
                  avatar: PresetAvatars.byId(entry.avatarId),
                  size: 40,
                  isActiveTurn: entry.isActive,
                  showTurnTag: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${entry.handCount} tiles',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          color: VibeColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${entry.score} pts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.15,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.warmGold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBoardArea(
    List<PlacedDomino> chain,
    int? leftEnd,
    int? rightEnd,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: VibeColors.bgDeep.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: VibeColors.electricCyan.withValues(alpha: 0.55),
          width: VibeTheme.cartoonBorderWidth,
        ),
        boxShadow: const [
          BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(
              children: [
                Text(
                  chain.isEmpty
                      ? 'PLAY FIRST TILE'
                      : 'LEFT: $leftEnd   •   RIGHT: $rightEnd',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                    color: VibeColors.electricCyan,
                  ),
                ),
                const Spacer(),
                NeonBadge(
                  label: 'BONEYARD: $_boneyardCount',
                  color: VibeColors.warmGold,
                ),
              ],
            ),
          ),
          Expanded(
            child: chain.isEmpty
                ? _buildEmptyBoardDropTarget()
                : Center(
                    child: SingleChildScrollView(
                      controller: _chainScrollController,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          _buildChainEndDropZone(ChainEndSide.left, leftEnd!),
                          const SizedBox(width: 8),
                          ...chain.map(
                            (placed) => Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: _DominoTileWidget(
                                left: placed.displayLeft,
                                right: placed.displayRight,
                                horizontal: true,
                                scale: 0.92,
                                skin: widget.profileService.profile.tileSkin,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildChainEndDropZone(ChainEndSide.right, rightEnd!),
                        ],
                      ),
                    ),
                  ),
          ),
          if (chain.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: _buildCompactDropTarget(ChainEndSide.left, leftEnd!),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildCompactDropTarget(
                      ChainEndSide.right,
                      rightEnd!,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyBoardDropTarget() {
    return Center(
      child: DragTarget<DominoTile>(
        onWillAcceptWithDetails: (details) => _isMyTurn && !_isRoundOver,
        onAcceptWithDetails: (details) =>
            _attemptPlaceTile(details.data, ChainEndSide.right),
        builder: (context, candidateData, _) {
          final isHovering = candidateData.isNotEmpty;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 190,
            height: 92,
            decoration: BoxDecoration(
              color: isHovering
                  ? VibeColors.electricCyan.withValues(alpha: 0.22)
                  : VibeColors.surfaceCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isHovering
                    ? VibeColors.acidLime
                    : VibeColors.electricCyan,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color:
                      (isHovering
                              ? VibeColors.acidLime
                              : VibeColors.electricCyan)
                          .withValues(alpha: 0.35),
                  blurRadius: 16,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: const Text(
              'DROP OR TAP\nFIRST TILE',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
                color: VibeColors.electricCyan,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildChainEndDropZone(ChainEndSide side, int endValue) {
    final label = side == ChainEndSide.left ? 'L' : 'R';
    return DragTarget<DominoTile>(
      onWillAcceptWithDetails: (details) =>
          _isMyTurn && !_isRoundOver && details.data.matches(endValue),
      onAcceptWithDetails: (details) => _attemptPlaceTile(details.data, side),
      builder: (context, candidateData, _) {
        final hovering = candidateData.isNotEmpty;
        return Container(
          width: 48,
          height: 54,
          decoration: BoxDecoration(
            color: hovering
                ? VibeColors.acidLime.withValues(alpha: 0.25)
                : VibeColors.electricCyan.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (hovering ? VibeColors.acidLime : VibeColors.electricCyan)
                        .withValues(alpha: 0.35),
                blurRadius: 10,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            '$label:$endValue',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompactDropTarget(ChainEndSide side, int endValue) {
    final isLeft = side == ChainEndSide.left;
    return DragTarget<DominoTile>(
      onWillAcceptWithDetails: (details) =>
          _isMyTurn && !_isRoundOver && details.data.matches(endValue),
      onAcceptWithDetails: (details) => _attemptPlaceTile(details.data, side),
      builder: (context, candidateData, _) {
        final hovering = candidateData.isNotEmpty;
        return Container(
          height: 36,
          decoration: BoxDecoration(
            color: hovering
                ? VibeColors.acidLime.withValues(alpha: 0.26)
                : VibeColors.surfaceCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
              width: 2.5,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            isLeft ? '◀ DROP LEFT ($endValue)' : 'DROP RIGHT ($endValue) ▶',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
            ),
          ),
        );
      },
    );
  }

  Widget _buildEndChoiceBar(DominoTile tile, int? leftEnd, int? rightEnd) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: BouncyCartoonButton(
              height: 40,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.electricCyan,
              onPressed: () => _attemptPlaceTile(tile, ChainEndSide.left),
              child: Text(
                'SNAP LEFT (${leftEnd ?? '-'})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.bgDeep,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: BouncyCartoonButton(
              height: 40,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.acidLime,
              onPressed: () => _attemptPlaceTile(tile, ChainEndSide.right),
              child: Text(
                'SNAP RIGHT (${rightEnd ?? '-'})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.bgDeep,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHandDock(List<DominoTile> hand, bool canPlayAny) {
    final showDraw =
        _isMyTurn && !_isRoundOver && !canPlayAny && _boneyardCount > 0;
    final showPass =
        _isMyTurn && !_isRoundOver && !canPlayAny && _boneyardCount == 0;
    final activeLabel = _isOnline
        ? (_isMyTurn ? 'YOUR TURN' : 'OPPONENT TURN')
        : "${_engine!.currentPlayer.name.toUpperCase()}'S HAND";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: const BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(
            color: VibeColors.electricCyan,
            width: VibeTheme.cartoonBorderWidth,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                activeLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.7,
                  color: VibeColors.electricCyan,
                ),
              ),
              const Spacer(),
              if (showDraw)
                SizedBox(
                  height: 36,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    backgroundColor: VibeColors.warmGold,
                    onPressed: _handleDrawTile,
                    child: Text(
                      'DRAW TILE ($_boneyardCount)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.bgDeep,
                      ),
                    ),
                  ),
                ),
              if (showPass)
                SizedBox(
                  height: 36,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    backgroundColor: VibeColors.hotMagenta,
                    onPressed: _handlePassTurn,
                    child: const Text(
                      'PASS TURN',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 106,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: hand.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final tile = hand[index];
                final isPlayable = _legalSidesFor(tile).isNotEmpty;
                final isSelected = _selectedTileForChoice == tile;

                final tileWidget = GestureDetector(
                  onTap: _isMyTurn && !_isRoundOver
                      ? () => _handleTileTap(tile)
                      : null,
                  child: _DominoTileWidget(
                    left: tile.left,
                    right: tile.right,
                    horizontal: false,
                    highlightColor: isSelected
                        ? VibeColors.warmGold
                        : (isPlayable ? VibeColors.acidLime : null),
                    dimmed: _isMyTurn && !isPlayable,
                    skin: widget.profileService.profile.tileSkin,
                  ),
                );

                if (!_isMyTurn || !isPlayable || _isRoundOver) {
                  return tileWidget;
                }

                return Draggable<DominoTile>(
                  data: tile,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Transform.scale(
                      scale: 1.1,
                      child: _DominoTileWidget(
                        left: tile.left,
                        right: tile.right,
                        horizontal: false,
                        highlightColor: VibeColors.electricCyan,
                        skin: widget.profileService.profile.tileSkin,
                      ),
                    ),
                  ),
                  childWhenDragging: Opacity(opacity: 0.35, child: tileWidget),
                  child: tileWidget,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyCurtain() {
    final nextPlayer = _engine!.currentPlayer;
    return Positioned.fill(
      child: Container(
        color: VibeColors.bgDeep.withValues(alpha: 0.96),
        padding: const EdgeInsets.all(28),
        child: Center(
          child: CartoonCard(
            borderColor: VibeColors.hotMagenta,
            glow: true,
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NeonAvatarBadge(
                  avatar: PresetAvatars.byId(nextPlayer.avatarId),
                  size: 72,
                  isActiveTurn: true,
                ),
                const SizedBox(height: 16),
                Text(
                  'Pass the phone to',
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: VibeColors.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  nextPlayer.name,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 20),
                BouncyCartoonButton(
                  backgroundColor: VibeColors.electricCyan,
                  onPressed: () {
                    setState(() => _isHandHidden = false);
                  },
                  child: Text(
                    "REVEAL ${nextPlayer.name.toUpperCase()}'S HAND",
                    style: const TextStyle(
                      color: VibeColors.bgDeep,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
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

/// 2D neon-cartoon Domino tile painter supporting vertical (hand) and horizontal
/// (chain) orientations with glowing borders for legal plays.
class _DominoTileWidget extends StatelessWidget {
  const _DominoTileWidget({
    required this.left,
    required this.right,
    required this.horizontal,
    this.scale = 1.0,
    this.highlightColor,
    this.dimmed = false,
    this.skin,
  });

  final int left;
  final int right;
  final bool horizontal;
  final double scale;
  final Color? highlightColor;
  final bool dimmed;
  final DominoTileSkin? skin;

  @override
  Widget build(BuildContext context) {
    final activeSkin = skin ?? DominoTileSkins.all.first;
    final width = (horizontal ? 96.0 : 56.0) * scale;
    final height = (horizontal ? 52.0 : 98.0) * scale;
    final borderColor = highlightColor ?? activeSkin.borderColor;
    final isDarkFace = activeSkin.faceColor.computeLuminance() < 0.3;

    return Opacity(
      opacity: dimmed ? 0.56 : 1.0,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: activeSkin.faceColor,
          borderRadius: BorderRadius.circular(13 * scale),
          border: Border.all(color: borderColor, width: 3.0),
          boxShadow: [
            const BoxShadow(
              color: VibeColors.borderDark,
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
            if (highlightColor != null)
              BoxShadow(
                color: highlightColor!.withValues(alpha: 0.55),
                blurRadius: 12,
                spreadRadius: 1,
              ),
          ],
        ),
        child: horizontal
            ? Row(
                children: [
                  Expanded(
                    child: _PipFace(
                      value: left,
                      scale: scale,
                      darkFace: isDarkFace,
                    ),
                  ),
                  Container(
                    width: 2.5,
                    margin: EdgeInsets.symmetric(vertical: 7 * scale),
                    color: activeSkin.dividerColor,
                  ),
                  Expanded(
                    child: _PipFace(
                      value: right,
                      scale: scale,
                      darkFace: isDarkFace,
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(
                    child: _PipFace(
                      value: left,
                      scale: scale,
                      darkFace: isDarkFace,
                    ),
                  ),
                  Container(
                    height: 2.5,
                    margin: EdgeInsets.symmetric(horizontal: 7 * scale),
                    color: activeSkin.dividerColor,
                  ),
                  Expanded(
                    child: _PipFace(
                      value: right,
                      scale: scale,
                      darkFace: isDarkFace,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PipFace extends StatelessWidget {
  const _PipFace({
    required this.value,
    required this.scale,
    this.darkFace = false,
  });

  final int value;
  final double scale;
  final bool darkFace;

  static const Map<int, List<int>> _pipSlots = {
    0: [],
    1: [4],
    2: [0, 8],
    3: [0, 4, 8],
    4: [0, 2, 6, 8],
    5: [0, 2, 4, 6, 8],
    6: [0, 2, 3, 5, 6, 8],
  };

  static Color _pipColor(int v, {required bool darkFace}) {
    if (darkFace) {
      return switch (v) {
        1 => VibeColors.electricCyan,
        2 => VibeColors.hotMagenta,
        3 => VibeColors.acidLime,
        4 => VibeColors.warmGold,
        5 => const Color(0xFFB59CFF),
        6 => VibeColors.textPrimary,
        _ => VibeColors.textPrimary,
      };
    }
    return switch (v) {
      1 => const Color(0xFF00A8B5),
      2 => const Color(0xFFE01F7B),
      3 => const Color(0xFF28B414),
      4 => const Color(0xFFC48B00),
      5 => const Color(0xFF5A48D6),
      6 => const Color(0xFF15192B),
      _ => const Color(0xFF15192B),
    };
  }

  @override
  Widget build(BuildContext context) {
    final active = _pipSlots[value] ?? const [];
    final color = _pipColor(value, darkFace: darkFace);
    final dotSize = 7.4 * scale;

    return Padding(
      padding: EdgeInsets.all(6 * scale),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(3, (row) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (col) {
              final slot = row * 3 + col;
              return Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active.contains(slot) ? color : Colors.transparent,
                ),
              );
            }),
          );
        }),
      ),
    );
  }
}
