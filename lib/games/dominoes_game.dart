import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/party_room.dart';
import '../models/player_profile.dart';
import '../screens/party_bounties_and_forfeits_sheet.dart';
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

/// Physical side of the neon tabletop occupied by a player.
enum TableSeat { bottom, left, top, right }

/// Maps player count (2–4) onto tabletop seats so 4 players sit 1 per side.
List<TableSeat> seatsForPlayerCount(int count) {
  if (count <= 2) return const [TableSeat.bottom, TableSeat.top];
  if (count == 3) {
    return const [TableSeat.bottom, TableSeat.left, TableSeat.right];
  }
  return const [
    TableSeat.bottom,
    TableSeat.left,
    TableSeat.top,
    TableSeat.right,
  ];
}

/// Playback speed for realistic Dominoes placement and draw animations.
enum DominoAnimationSpeed { normal, fast }

/// Scale preset for dominoes placed on the tabletop arena.
enum TableZoomMode { auto, compact, cozy }

/// Display ordering mode for the active player's hand dock.
enum HandSortMode { dealOrder, playableFirst, highPips }

/// Stage definition inside the offline 3-boss Neon Boss Gauntlet.
class BossGauntletStage {
  const BossGauntletStage({
    required this.stageIndex,
    required this.name,
    required this.avatarId,
    required this.difficulty,
    required this.tableThemeId,
    required this.allFives,
    required this.capicua,
    required this.title,
    required this.taunt,
  });

  final int stageIndex;
  final String name;
  final String avatarId;
  final BotDifficulty difficulty;
  final String tableThemeId;
  final bool allFives;
  final bool capicua;
  final String title;
  final String taunt;
}

/// Strictly local offline progress store for the 3-stage Neon Boss Gauntlet.
abstract final class DominoBossGauntlet {
  static const String storageKey = 'vibedeck_boss_gauntlet_v1';

  static const List<BossGauntletStage> stages = [
    BossGauntletStage(
      stageIndex: 0,
      name: 'VoltBot',
      avatarId: 'vibe_bot',
      difficulty: BotDifficulty.chill,
      tableThemeId: 'midnight_slate',
      allFives: false,
      capicua: false,
      title: 'Stage 1/3 • Rookie Volt',
      taunt: '⚡ VOLTBOT CHALLENGES YOU!',
    ),
    BossGauntletStage(
      stageIndex: 1,
      name: 'DiscoAI',
      avatarId: 'disco_skull',
      difficulty: BotDifficulty.tacticalPro,
      tableThemeId: 'sunset_arcade',
      allFives: true,
      capicua: false,
      title: 'Stage 2/3 • Muggins Diva',
      taunt: '🔥 DISCOAI: COUNT YOUR FIVES!',
    ),
    BossGauntletStage(
      stageIndex: 2,
      name: 'KingNova',
      avatarId: 'party_king',
      difficulty: BotDifficulty.tacticalPro,
      tableThemeId: 'cyber_violet',
      allFives: true,
      capicua: true,
      title: 'Stage 3/3 • Capicúa Emperor',
      taunt: '👑 KINGNOVA: GUARD BOTH ENDS!',
    ),
  ];

  static Future<({int crowns, int bestStage})> loadProgress([
    SharedPreferences? preferences,
  ]) async {
    try {
      final prefs = preferences ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return (crowns: 0, bestStage: 0);
      final map = jsonDecode(raw);
      if (map is! Map) return (crowns: 0, bestStage: 0);
      return (
        crowns: (map['crowns'] as num?)?.toInt() ?? 0,
        bestStage: (map['bestStage'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return (crowns: 0, bestStage: 0);
    }
  }

  static Future<({int crowns, int bestStage})> recordStageWin(
    int stageIndex, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    final current = await loadProgress(prefs);
    final nextBest = math.max(current.bestStage, stageIndex + 1);
    final nextCrowns =
        current.crowns + (stageIndex == stages.length - 1 ? 1 : 0);
    await prefs.setString(
      storageKey,
      jsonEncode({'crowns': nextCrowns, 'bestStage': nextBest}),
    );
    return (crowns: nextCrowns, bestStage: nextBest);
  }
}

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
    this.capicuaEnabled = false,
    this.targetScore,
    this.teamModeEnabled = false,
    math.Random? random,
  }) : _random = random ?? math.Random() {
    if (players.length < 2 || players.length > 4) {
      throw ArgumentError('Dominoes supports 2 to 4 players.');
    }
    startRound();
  }

  final List<DominoPlayer> players;
  final bool allFivesEnabled;
  final bool capicuaEnabled;
  final int? targetScore;
  final bool teamModeEnabled;
  final math.Random _random;

  final List<DominoTile> boneyard = [];
  final List<PlacedDomino> boardChain = [];
  final List<int> teamScores = [0, 0];
  final List<String> moveLog = [];
  final Map<String, int> playStreaks = {};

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
  bool lastWinWasCapicua = false;
  int lastCapicuaBonus = 0;
  int lastActorStreak = 0;
  DominoTile? spinnerTile;

  /// Index inside [boardChain] of the first double placed this round ("The Spinner").
  int? get spinnerIndex {
    final target = spinnerTile;
    if (target == null) return null;
    final idx = boardChain.indexWhere((p) => p.tile == target);
    return idx >= 0 ? idx : null;
  }

  /// True when 2v2 Team Partners mode is active on a 4-player table
  /// (Team 0 / Cyan: seats 0 & 2, Team 1 / Magenta: seats 1 & 3).
  bool get isTeamMatch => teamModeEnabled && players.length == 4;

  /// Returns `0` (Team Cyan) or `1` (Team Magenta) for [playerIndex].
  int teamForPlayer(int playerIndex) => playerIndex % 2;

  /// Whether the full match (single round or Race-to-Target) has finished.
  bool get isMatchOver {
    if (!isRoundOver) return false;
    final goal = targetScore;
    if (goal == null) return true;
    if (isTeamMatch) {
      return teamScores[0] >= goal || teamScores[1] >= goal;
    }
    return players.any((p) => p.score >= goal);
  }

  /// Winning team index (`0` or `1`) once a 2v2 match finishes.
  int? get matchWinnerTeamIndex {
    if (!isMatchOver || !isTeamMatch) return null;
    return teamScores[0] >= teamScores[1] ? 0 : 1;
  }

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

  /// Computes how a [tile] will be oriented when attached to [side].
  static ({int displayLeft, int displayRight}) orientTileForChain({
    required DominoTile tile,
    required ChainEndSide side,
    required bool chainIsEmpty,
    required int? leftEnd,
    required int? rightEnd,
  }) {
    if (chainIsEmpty || leftEnd == null || rightEnd == null) {
      return (displayLeft: tile.left, displayRight: tile.right);
    }
    if (side == ChainEndSide.left) {
      if (tile.right == leftEnd) {
        return (displayLeft: tile.left, displayRight: tile.right);
      }
      return (displayLeft: tile.right, displayRight: tile.left);
    }
    if (tile.left == rightEnd) {
      return (displayLeft: tile.left, displayRight: tile.right);
    }
    return (displayLeft: tile.right, displayRight: tile.left);
  }

  /// Counts how many tiles in [chain] contain each pip value `0..6` (max 7 each).
  static Map<int, int> playedSuitCounts(List<PlacedDomino> chain) {
    final counts = {for (var i = 0; i <= 6; i++) i: 0};
    for (final placed in chain) {
      counts[placed.tile.left] = (counts[placed.tile.left] ?? 0) + 1;
      if (!placed.tile.isDouble) {
        counts[placed.tile.right] = (counts[placed.tile.right] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Previews the visual pip orientation of [tile] before mutating the board.
  ({int displayLeft, int displayRight}) previewOrientedTile(
    DominoTile tile,
    ChainEndSide side,
  ) {
    return orientTileForChain(
      tile: tile,
      side: side,
      chainIsEmpty: boardChain.isEmpty,
      leftEnd: leftEnd,
      rightEnd: rightEnd,
    );
  }

  DominoPlayer get currentPlayer => players[currentPlayerIndex];

  /// Resets all round/team/player scores and starts a fresh match from Round 1.
  void resetMatch({bool shuffle = true}) {
    roundNumber = 0;
    teamScores[0] = 0;
    teamScores[1] = 0;
    for (final p in players) {
      p.score = 0;
    }
    startRound(shuffle: shuffle);
  }

  /// Starts a new round: shuffles 28 tiles, deals hands (7 for 2p, 5 for 3–4p),
  /// leaves remaining tiles in the boneyard, and picks the starting player.
  void startRound({bool shuffle = true}) {
    roundNumber += 1;
    boardChain.clear();
    boneyard.clear();
    moveLog.clear();
    playStreaks.clear();
    leftEnd = null;
    rightEnd = null;
    consecutivePasses = 0;
    isRoundOver = false;
    winnerIndex = null;
    winReason = null;
    lastRoundPoints = 0;
    lastAllFivesBonus = 0;
    lastWinWasCapicua = false;
    lastCapicuaBonus = 0;
    lastActorStreak = 0;
    spinnerTile = null;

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

    final chainWasEmpty =
        boardChain.isEmpty || leftEnd == null || rightEnd == null;
    final prevLeft = leftEnd;
    final prevRight = rightEnd;

    final oriented = previewOrientedTile(tile, side);
    if (chainWasEmpty) {
      leftEnd = oriented.displayLeft;
      rightEnd = oriented.displayRight;
      boardChain.add(
        PlacedDomino(
          tile: tile,
          displayLeft: oriented.displayLeft,
          displayRight: oriented.displayRight,
          placedBy: player.id,
        ),
      );
    } else if (side == ChainEndSide.left) {
      leftEnd = oriented.displayLeft;
      boardChain.insert(
        0,
        PlacedDomino(
          tile: tile,
          displayLeft: oriented.displayLeft,
          displayRight: oriented.displayRight,
          placedBy: player.id,
        ),
      );
    } else {
      rightEnd = oriented.displayRight;
      boardChain.add(
        PlacedDomino(
          tile: tile,
          displayLeft: oriented.displayLeft,
          displayRight: oriented.displayRight,
          placedBy: player.id,
        ),
      );
    }

    if (spinnerTile == null && tile.isDouble) {
      spinnerTile = tile;
    }

    player.hand.remove(tile);
    consecutivePasses = 0;
    lastAllFivesBonus = 0;
    lastWinWasCapicua = false;
    lastCapicuaBonus = 0;
    final nextStreak = (playStreaks[player.id] ?? 0) + 1;
    playStreaks[player.id] = nextStreak;
    lastActorStreak = nextStreak;

    moveLog.add(
      'Round $roundNumber: ${player.name} slammed [${oriented.displayLeft}|${oriented.displayRight}]',
    );

    if (allFivesEnabled) {
      final fivesScore = computeAllFivesPoints();
      if (fivesScore > 0) {
        player.score += fivesScore;
        if (isTeamMatch) {
          teamScores[teamForPlayer(playerIndex)] += fivesScore;
        }
        lastAllFivesBonus = fivesScore;
        moveLog.add('${player.name} scored +$fivesScore All-Fives');
      }
    }

    if (player.hand.isEmpty) {
      final isCapicua =
          capicuaEnabled &&
          !chainWasEmpty &&
          prevLeft != null &&
          prevRight != null &&
          tile.matches(prevLeft) &&
          tile.matches(prevRight);
      _finishRound(
        playerIndex,
        DominoWinReason.emptyHand,
        isCapicua: isCapicua,
      );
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

  /// Suggests the highest-value legal move with a short human-readable reason.
  ({DominoTile tile, ChainEndSide side, String reason})? recommendMove(
    int playerIndex,
  ) {
    final hand = players[playerIndex].hand;
    ({DominoTile tile, ChainEndSide side, int score, String reason})? best;

    for (final tile in hand) {
      for (final side in legalSidesFor(tile)) {
        var heuristic = tile.pipSum;
        var reason = 'High ${tile.pipSum}-pip drop';
        if (capicuaEnabled &&
            hand.length == 1 &&
            boardChain.isNotEmpty &&
            leftEnd != null &&
            rightEnd != null &&
            tile.matches(leftEnd!) &&
            tile.matches(rightEnd!)) {
          heuristic += 30;
          reason = '⚡ CAPICÚA! +10 finish';
        } else if (allFivesEnabled) {
          final simulatedSum = _simulateOpenSum(tile, side);
          if (simulatedSum > 0 && simulatedSum % 5 == 0) {
            heuristic += simulatedSum * 3;
            reason = '🔥 Scores +$simulatedSum All-Fives!';
          }
        }
        if (tile.isDouble) {
          heuristic += 2;
          if (!reason.startsWith('🔥') && !reason.startsWith('⚡')) {
            reason = '👑 Drops double $tile';
          }
        }
        if (best == null || heuristic > best.score) {
          best = (tile: tile, side: side, score: heuristic, reason: reason);
        }
      }
    }
    if (best == null) return null;
    return (tile: best.tile, side: best.side, reason: best.reason);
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
        if (capicuaEnabled &&
            hand.length == 1 &&
            boardChain.isNotEmpty &&
            leftEnd != null &&
            rightEnd != null &&
            tile.matches(leftEnd!) &&
            tile.matches(rightEnd!)) {
          heuristic += 30;
        }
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
    playStreaks[players[playerIndex].id] = 0;
    lastActorStreak = 0;
    moveLog.add('${players[playerIndex].name} drew from boneyard');
    return tile;
  }

  /// Passes the turn strictly when [playerIndex] has no matching tile AND the
  /// boneyard is empty.
  bool passTurn(int playerIndex) {
    if (isRoundOver || playerIndex != currentPlayerIndex) return false;
    if (boneyard.isNotEmpty) return false;
    if (playerHasPlayableTile(playerIndex)) return false;

    consecutivePasses += 1;
    playStreaks[players[playerIndex].id] = 0;
    lastActorStreak = 0;
    moveLog.add('${players[playerIndex].name} passed (blocked)');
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

  void _finishRound(
    int winningPlayerIndex,
    DominoWinReason reason, {
    bool isCapicua = false,
  }) {
    final winningTeam = teamForPlayer(winningPlayerIndex);
    var opponentPips = 0;
    for (var i = 0; i < players.length; i++) {
      if (isTeamMatch) {
        if (teamForPlayer(i) != winningTeam) {
          opponentPips += players[i].remainingPips;
        }
      } else if (i != winningPlayerIndex) {
        opponentPips += players[i].remainingPips;
      }
    }
    final awarded = opponentPips < 5 ? 5 : opponentPips;
    players[winningPlayerIndex].score += awarded;
    if (isTeamMatch) {
      teamScores[winningTeam] += awarded;
    }

    if (isCapicua && reason == DominoWinReason.emptyHand) {
      lastWinWasCapicua = true;
      lastCapicuaBonus = 10;
      players[winningPlayerIndex].score += 10;
      if (isTeamMatch) {
        teamScores[winningTeam] += 10;
      }
      moveLog.add('${players[winningPlayerIndex].name} hit CAPICÚA! +10');
    }

    isRoundOver = true;
    winnerIndex = winningPlayerIndex;
    winReason = reason;
    lastRoundPoints = awarded;

    final winnerName = players[winningPlayerIndex].name;
    if (reason == DominoWinReason.blockedBoard) {
      moveLog.add(
        'Round $roundNumber: Board blocked! $winnerName won (+$awarded pts)',
      );
    } else {
      moveLog.add('Round $roundNumber: $winnerName won (+$awarded pts)');
    }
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
    bool capicuaEnabled = true,
    bool blitzEnabled = false,
    int? targetScore,
    bool teamModeEnabled = false,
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
          capicuaEnabled: capicuaEnabled,
          blitzEnabled: blitzEnabled,
          targetScore: targetScore,
          teamModeEnabled: teamModeEnabled,
          initialPrivacyCurtain: false,
        ),
      ),
    );
  }

  /// Launches a stage of the offline 3-boss Neon Boss Gauntlet.
  static Future<void> openBossGauntletStage(
    BuildContext context, {
    required ProfileStorageService profileService,
    required int stageIndex,
    DominoesEngine? initialEngine,
    bool replace = false,
  }) {
    final safeIdx = stageIndex.clamp(0, DominoBossGauntlet.stages.length - 1);
    final stage = DominoBossGauntlet.stages[safeIdx];
    final profile = profileService.profile;
    final players = [
      DominoPlayer(
        id: 'local_0',
        name: profile.displayName,
        avatarId: profile.avatarId,
      ),
      DominoPlayer(
        id: 'boss_$safeIdx',
        name: stage.name,
        avatarId: stage.avatarId,
        isBot: true,
        botDifficulty: stage.difficulty,
      ),
    ];
    final route = VibePageRoute<void>(
      builder: (_) => DominoesBoardScreen.passAndPlay(
        players: players,
        profileService: profileService,
        initialEngine: initialEngine,
        allFivesEnabled: stage.allFives,
        capicuaEnabled: stage.capicua,
        initialPrivacyCurtain: false,
        gauntletStageIndex: safeIdx,
      ),
    );
    if (replace) {
      return Navigator.of(context).pushReplacement<void, void>(route);
    }
    return Navigator.of(context).push<void>(route);
  }
}

/// Mode selector screen letting players pick offline Pass & Play, Solo vs Neon
/// Bots, or online Party Room with optional All-Fives, Capicúa, Blitz, Target
/// Score, 2v2 Team Partners, and live Tabletop Felt themes.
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
  bool _capicuaEnabled = false;
  bool _blitzEnabled = false;
  int? _targetScore;
  bool _teamModeEnabled = false;
  int _gauntletCrowns = 0;
  int _gauntletBestStage = 0;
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
    DominoBossGauntlet.loadProgress().then((progress) {
      if (!mounted) return;
      setState(() {
        _gauntletCrowns = progress.crowns;
        _gauntletBestStage = progress.bestStage;
      });
    });
  }

  Future<void> _startBossGauntlet() async {
    await DominoesGame.openBossGauntletStage(
      context,
      profileService: widget.profileService,
      stageIndex: 0,
    );
    final updated = await DominoBossGauntlet.loadProgress();
    if (!mounted) return;
    setState(() {
      _gauntletCrowns = updated.crowns;
      _gauntletBestStage = updated.bestStage;
    });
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
          capicuaEnabled: _capicuaEnabled,
          blitzEnabled: _blitzEnabled,
          targetScore: _targetScore,
          teamModeEnabled: _teamModeEnabled,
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
      capicuaEnabled: _capicuaEnabled,
      blitzEnabled: _blitzEnabled,
      targetScore: _targetScore,
      teamModeEnabled: _teamModeEnabled,
    );
  }

  @override
  Widget build(BuildContext context) {
    final targetChoices = <({int? score, String label})>[
      (score: null, label: '1 Round'),
      (score: 50, label: '50 Pts'),
      (score: 100, label: '100 Pts'),
      (score: 150, label: '150 Pts'),
    ];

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
                                activeThumbColor: VibeColors.electricCyan,
                                title: const Text(
                                  '⚡ Capicúa (+10 Both-Ends Finish)',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                subtitle: const Text(
                                  'Go out with a tile matching BOTH open ends for +10 bonus!',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: VibeColors.textMuted,
                                  ),
                                ),
                                value: _capicuaEnabled,
                                onChanged: (v) =>
                                    setState(() => _capicuaEnabled = v),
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
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                activeThumbColor: VibeColors.electricCyan,
                                title: const Text(
                                  '🤝 2v2 Team Partners (4 Seats)',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                subtitle: const Text(
                                  'Bottom + Top (Cyan) vs Left + Right (Magenta) in 4-player games',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: VibeColors.textMuted,
                                  ),
                                ),
                                value: _teamModeEnabled,
                                onChanged: (v) =>
                                    setState(() => _teamModeEnabled = v),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Match Target',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: VibeColors.warmGold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: targetChoices.map((choice) {
                            final selected = _targetScore == choice.score;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: choice.score == 150 ? 0 : 6,
                                ),
                                child: BouncyCartoonButton(
                                  height: 36,
                                  padding: EdgeInsets.zero,
                                  borderRadius: 11,
                                  borderWidth: 2,
                                  backgroundColor: selected
                                      ? VibeColors.warmGold
                                      : VibeColors.bgDeep,
                                  borderColor: selected
                                      ? VibeColors.borderDark
                                      : VibeColors.surfaceLight,
                                  onPressed: () => setState(
                                    () => _targetScore = choice.score,
                                  ),
                                  child: Text(
                                    choice.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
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
                        const SizedBox(height: 12),
                        const Text(
                          'Tabletop Felt',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: VibeColors.electricCyan,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ListenableBuilder(
                          listenable: widget.profileService,
                          builder: (context, _) {
                            final activeId = widget
                                .profileService
                                .profile
                                .selectedTableThemeId;
                            return SizedBox(
                              height: 36,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: DominoTableThemes.all.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final theme = DominoTableThemes.all[index];
                                  final selected = activeId == theme.id;
                                  return GestureDetector(
                                    onTap: () => widget.profileService
                                        .updateTableTheme(theme.id),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            theme.feltStart,
                                            theme.feltEnd,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: selected
                                              ? theme.rimColor
                                              : VibeColors.surfaceLight,
                                          width: selected ? 2.5 : 1.5,
                                        ),
                                      ),
                                      child: Text(
                                        theme.name,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: selected
                                              ? theme.rimColor
                                              : VibeColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CartoonCard(
                    key: const ValueKey('boss_gauntlet_card'),
                    borderColor: VibeColors.hotMagenta,
                    glow: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.workspace_premium_rounded,
                              color: VibeColors.hotMagenta,
                              size: 26,
                            ),
                            Text(
                              'Neon Boss Gauntlet',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            NeonBadge(
                              label: '3-BOSS RUN',
                              color: VibeColors.hotMagenta,
                              glow: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Conquer VoltBot → DiscoAI (All-Fives) → KingNova '
                          '(All-Fives + Capicúa) to earn local Gauntlet Crowns '
                          '(offline, never changes online Party Room stats).',
                          style: TextStyle(
                            color: VibeColors.textMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            NeonBadge(
                              label: '👑 CROWNS: $_gauntletCrowns',
                              color: VibeColors.warmGold,
                            ),
                            NeonBadge(
                              label: 'BEST STAGE: $_gauntletBestStage/3',
                              color: VibeColors.electricCyan,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        BouncyCartoonButton(
                          key: const ValueKey('start_boss_gauntlet_button'),
                          backgroundColor: VibeColors.hotMagenta,
                          onPressed: _startBossGauntlet,
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '⚔️ START BOSS GAUNTLET',
                              style: TextStyle(
                                color: VibeColors.textPrimary,
                                fontWeight: FontWeight.w900,
                                fontSize: 14.5,
                                letterSpacing: 0.5,
                              ),
                            ),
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

/// Metadata for a player seated along one physical edge of the neon tabletop.
class _SeatedPlayer {
  const _SeatedPlayer({
    required this.id,
    required this.name,
    required this.avatarId,
    required this.handCount,
    required this.score,
    required this.isActive,
    required this.isBot,
    required this.seat,
    this.teamIndex,
    this.streak = 0,
  });

  final String id;
  final String name;
  final String avatarId;
  final int handCount;
  final int score;
  final bool isActive;
  final bool isBot;
  final TableSeat seat;
  final int? teamIndex;
  final int streak;
}

/// Active flying tile animation payload from a player's seat/hand to the chain.
class _FlightData {
  const _FlightData({
    required this.tile,
    required this.displayLeft,
    required this.displayRight,
    required this.start,
    required this.end,
    required this.sourceSeat,
    required this.targetSide,
    required this.landsVertical,
    required this.isBoneyardBack,
    required this.accentColor,
    this.isDoubleSlam = false,
  });

  final DominoTile tile;
  final int displayLeft;
  final int displayRight;
  final Offset start;
  final Offset end;
  final TableSeat sourceSeat;
  final ChainEndSide? targetSide;
  final bool landsVertical;
  final bool isBoneyardBack;
  final Color accentColor;
  final bool isDoubleSlam;
}

/// Expanding neon slam ripple centered on the landing domino.
class _RippleData {
  const _RippleData({
    required this.center,
    required this.color,
    this.isDouble = false,
  });

  final Offset center;
  final Color color;
  final bool isDouble;
}

/// Bounded floating arcade callout banner rising from a key gameplay moment.
class _CalloutData {
  const _CalloutData({
    required this.id,
    required this.text,
    required this.color,
    required this.origin,
  });

  final int id;
  final String text;
  final Color color;
  final Offset origin;
}

/// Short-lived reaction chip anchored beside a tabletop seat.
class _SeatReaction {
  const _SeatReaction({required this.text, required this.color});

  final String text;
  final Color color;
}

/// Interactive 4-sided Dominoes tabletop supporting offline Pass & Play, Solo vs
/// Neon Bots, and live Firebase Realtime Database Party Rooms (zero board ads).
class DominoesBoardScreen extends StatefulWidget {
  const DominoesBoardScreen.passAndPlay({
    super.key,
    required this.players,
    required this.profileService,
    this.initialEngine,
    this.initialPrivacyCurtain = true,
    this.allFivesEnabled = false,
    this.capicuaEnabled = false,
    this.blitzEnabled = false,
    this.targetScore,
    this.teamModeEnabled = false,
    this.gauntletStageIndex,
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
       capicuaEnabled = false,
       blitzEnabled = false,
       targetScore = null,
       teamModeEnabled = false,
       gauntletStageIndex = null;

  final GameSessionMode mode;
  final List<DominoPlayer> players;
  final ProfileStorageService profileService;
  final DominoesEngine? initialEngine;
  final bool initialPrivacyCurtain;
  final bool allFivesEnabled;
  final bool capicuaEnabled;
  final bool blitzEnabled;
  final int? targetScore;
  final bool teamModeEnabled;
  final int? gauntletStageIndex;

  final String? roomCode;
  final PartyRoomState? partyRoom;
  final String? localUid;
  final FirebasePartyService? partyService;

  @override
  State<DominoesBoardScreen> createState() => _DominoesBoardScreenState();
}

class _DominoesBoardScreenState extends State<DominoesBoardScreen>
    with TickerProviderStateMixin {
  DominoesEngine? _engine;
  final ScrollController _chainScrollController = ScrollController();
  late final AnimationController _shakeController;
  late final AnimationController _flightController;
  late final AnimationController _rippleController;
  late final AnimationController _dealController;
  late final AnimationController _calloutController;
  late final AnimationController _reactionController;
  late final AnimationController _handTrayController;
  late final AnimationController _turnPopController;
  late final AnimationController _settleController;
  late final AnimationController _knockController;

  final GlobalKey _arenaStackKey = GlobalKey();
  final GlobalKey _boardBoxKey = GlobalKey();
  final GlobalKey _boneyardBadgeKey = GlobalKey();
  final GlobalKey _emptyDropKey = GlobalKey();
  final GlobalKey _leftDropKey = GlobalKey();
  final GlobalKey _rightDropKey = GlobalKey();
  final Map<TableSeat, GlobalKey> _seatAnchorKeys = {
    for (final seat in TableSeat.values) seat: GlobalKey(),
  };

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
  bool _useSnakeView = true;
  bool _showTauntStrip = false;
  bool _manualTrayCollapsed = false;
  TableZoomMode _tableZoomMode = TableZoomMode.auto;
  HandSortMode _handSortMode = HandSortMode.dealOrder;
  String? _lastObservedTurnKey;
  DominoTile? _selectedTileForChoice;
  DominoTile? _hintedTile;
  DominoTile? _flyingHandTile;
  DominoTile? _settlingPlacedTile;
  Offset? _knockOrigin;
  _FlightData? _activeFlight;
  _RippleData? _activeRipple;
  _CalloutData? _activeCallout;
  final Map<TableSeat, _SeatReaction> _seatReactions = {};
  int _calloutSeq = 0;
  bool _isAnimatingMove = false;
  int? _hiddenOnlineChainIndex;
  DominoAnimationSpeed _animSpeed = DominoAnimationSpeed.normal;

  String? _statusBanner;
  String? _activeTaunt;
  int _blitzRemaining = _blitzTurnSeconds;
  bool _confettiActive = false;
  int _confettiKey = 0;
  int _lastRecordedOnlineRound = -1;
  bool _onlineRoundModalShown = false;

  bool get _isTurnHandVisible =>
      _isMyTurn && !_isHandHidden && !_isRoundOver && !_manualTrayCollapsed;

  String get _currentTurnKey {
    if (_isOnline) {
      return widget.partyRoom?.currentTurn ?? '';
    }
    return _engine?.currentPlayer.id ?? '';
  }

  void _syncTurnHandVisibility({bool popActiveRack = false}) {
    final turnKey = _currentTurnKey;
    final turnChanged = turnKey != _lastObservedTurnKey;
    if (turnChanged) {
      _lastObservedTurnKey = turnKey;
      _manualTrayCollapsed = false;
    }
    if (_isTurnHandVisible) {
      if (_handTrayController.status != AnimationStatus.completed &&
          _handTrayController.status != AnimationStatus.forward) {
        _handTrayController.forward();
      }
      if (turnChanged || popActiveRack) {
        _turnPopController.forward(from: 0);
      }
    } else {
      if (_handTrayController.status != AnimationStatus.dismissed &&
          _handTrayController.status != AnimationStatus.reverse) {
        _handTrayController.reverse();
      }
      if (turnChanged || popActiveRack) {
        _turnPopController.forward(from: 0);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _privacyCurtainEnabled = widget.initialPrivacyCurtain;
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _flightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _rippleController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 360),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _activeRipple = null);
          }
        });
    _dealController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _calloutController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 900),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _activeCallout = null);
          }
        });
    _reactionController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1100),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _seatReactions.clear());
          }
        });
    _handTrayController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 260),
        )..addStatusListener((status) {
          if ((status == AnimationStatus.dismissed ||
                  status == AnimationStatus.completed) &&
              mounted) {
            setState(() {});
          }
        });
    _turnPopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _settleController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 260),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _settlingPlacedTile = null);
          }
        });
    _knockController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 380),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _knockOrigin = null);
          }
        });

    if (widget.mode == GameSessionMode.passAndPlay) {
      _engine =
          widget.initialEngine ??
          DominoesEngine(
            players: widget.players,
            allFivesEnabled: widget.allFivesEnabled,
            capicuaEnabled: widget.capicuaEnabled,
            targetScore: widget.targetScore,
            teamModeEnabled: widget.teamModeEnabled,
          );
      if (widget.gauntletStageIndex != null) {
        final stage =
            DominoBossGauntlet.stages[widget.gauntletStageIndex!.clamp(
              0,
              DominoBossGauntlet.stages.length - 1,
            )];
        _statusBanner = stage.taunt;
      }
      _scheduleBotTurnIfNeeded();
      _restartBlitzTimer();
    } else {
      _maybeRecordOnlineRoundEnd();
    }
    _lastObservedTurnKey = _currentTurnKey;
    _handTrayController.value = _isTurnHandVisible ? 1.0 : 0.0;
    _turnPopController.value = 1.0;
    _dealController.forward(from: 0);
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
        _hintedTile = null;
        _hiddenOnlineChainIndex = null;
        _activeCallout = null;
        _seatReactions.clear();
        _settlingPlacedTile = null;
        _knockOrigin = null;
        _dealController.forward(from: 0);
      } else {
        _maybeAnimateOnlineOpponentMove(oldWidget.partyRoom, widget.partyRoom);
      }
      _syncTurnHandVisibility();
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
    _flightController.dispose();
    _rippleController.dispose();
    _dealController.dispose();
    _calloutController.dispose();
    _reactionController.dispose();
    _handTrayController.dispose();
    _turnPopController.dispose();
    _settleController.dispose();
    _knockController.dispose();
    super.dispose();
  }

  bool get _isOnline => widget.mode == GameSessionMode.partyRoom;

  bool get _isCurrentPlayerBot =>
      !_isOnline && (_engine?.currentPlayer.isBot ?? false);

  Duration get _placeDuration => _animSpeed == DominoAnimationSpeed.fast
      ? const Duration(milliseconds: 260)
      : const Duration(milliseconds: 520);

  Duration get _drawDuration => _animSpeed == DominoAnimationSpeed.fast
      ? const Duration(milliseconds: 180)
      : const Duration(milliseconds: 320);

  Duration get _botThinkDuration => _animSpeed == DominoAnimationSpeed.fast
      ? const Duration(milliseconds: 260)
      : const Duration(milliseconds: 520);

  List<_SeatedPlayer> _buildSeatedPlayers() {
    if (_isOnline) {
      final ordered = widget.partyRoom?.orderedPlayers ?? const [];
      if (ordered.isEmpty) return const [];
      final myIdx = ordered.indexWhere((p) => p.uid == widget.localUid);
      final anchor = myIdx >= 0 ? myIdx : 0;
      final seats = seatsForPlayerCount(ordered.length);
      return List.generate(ordered.length, (rel) {
        final p = ordered[(anchor + rel) % ordered.length];
        return _SeatedPlayer(
          id: p.uid,
          name: p.name,
          avatarId: p.avatar,
          handCount: p.handCount,
          score: p.score,
          isActive: p.uid == widget.partyRoom?.currentTurn,
          isBot: false,
          seat: seats[rel],
        );
      });
    }

    final engine = _engine!;
    final seats = seatsForPlayerCount(engine.players.length);
    return List.generate(engine.players.length, (i) {
      final p = engine.players[i];
      return _SeatedPlayer(
        id: p.id,
        name: p.name,
        avatarId: p.avatarId,
        handCount: p.hand.length,
        score: p.score,
        isActive: i == engine.currentPlayerIndex,
        isBot: p.isBot,
        seat: seats[i],
        teamIndex: engine.isTeamMatch ? engine.teamForPlayer(i) : null,
        streak: engine.playStreaks[p.id] ?? 0,
      );
    });
  }

  TableSeat _seatForPlayerId(String playerId) {
    for (final s in _buildSeatedPlayers()) {
      if (s.id == playerId) return s.seat;
    }
    return TableSeat.top;
  }

  Offset _fallbackSeatOffset(TableSeat seat, Size arenaSize) {
    return switch (seat) {
      TableSeat.bottom => Offset(
        arenaSize.width * 0.5,
        arenaSize.height * 0.84,
      ),
      TableSeat.top => Offset(arenaSize.width * 0.5, arenaSize.height * 0.08),
      TableSeat.left => Offset(arenaSize.width * 0.08, arenaSize.height * 0.42),
      TableSeat.right => Offset(
        arenaSize.width * 0.92,
        arenaSize.height * 0.42,
      ),
    };
  }

  Offset? _centerOfKey(GlobalKey key) {
    final stackCtx = _arenaStackKey.currentContext;
    final targetCtx = key.currentContext;
    if (stackCtx == null || targetCtx == null) return null;
    final stackBox = stackCtx.findRenderObject() as RenderBox?;
    final targetBox = targetCtx.findRenderObject() as RenderBox?;
    if (stackBox == null ||
        targetBox == null ||
        !stackBox.hasSize ||
        !targetBox.hasSize) {
      return null;
    }
    return stackBox.globalToLocal(
      targetBox.localToGlobal(targetBox.size.center(Offset.zero)),
    );
  }

  Offset? _centerOfContext(BuildContext? ctx) {
    final stackCtx = _arenaStackKey.currentContext;
    if (stackCtx == null || ctx == null || !ctx.mounted) return null;
    final stackBox = stackCtx.findRenderObject() as RenderBox?;
    final targetBox = ctx.findRenderObject() as RenderBox?;
    if (stackBox == null ||
        targetBox == null ||
        !stackBox.hasSize ||
        !targetBox.hasSize) {
      return null;
    }
    return stackBox.globalToLocal(
      targetBox.localToGlobal(targetBox.size.center(Offset.zero)),
    );
  }

  Offset _resolveTargetOffset(ChainEndSide side, bool chainIsEmpty) {
    final stackCtx = _arenaStackKey.currentContext;
    final stackBox = stackCtx?.findRenderObject() as RenderBox?;
    final arenaSize = (stackBox != null && stackBox.hasSize)
        ? stackBox.size
        : const Size(360, 600);

    final raw = chainIsEmpty
        ? _centerOfKey(_emptyDropKey)
        : _centerOfKey(
            side == ChainEndSide.left ? _leftDropKey : _rightDropKey,
          );
    final boardFallback =
        _centerOfKey(_boardBoxKey) ??
        Offset(arenaSize.width * 0.5, arenaSize.height * 0.42);
    final candidate = raw ?? boardFallback;

    final boardCtx = _boardBoxKey.currentContext;
    final boardBox = boardCtx?.findRenderObject() as RenderBox?;
    if (stackBox != null &&
        boardBox != null &&
        stackBox.hasSize &&
        boardBox.hasSize) {
      final topLeft = stackBox.globalToLocal(
        boardBox.localToGlobal(Offset.zero),
      );
      final rect = topLeft & boardBox.size;
      final minX = rect.left + 32;
      final maxX = math.max(minX, rect.right - 32);
      final minY = rect.top + 36;
      final maxY = math.max(minY, rect.bottom - 36);
      return Offset(
        candidate.dx.clamp(minX, maxX),
        candidate.dy.clamp(minY, maxY),
      );
    }
    return candidate;
  }

  Offset _resolveSeatStartOffset(TableSeat seat) {
    final stackCtx = _arenaStackKey.currentContext;
    final stackBox = stackCtx?.findRenderObject() as RenderBox?;
    final arenaSize = (stackBox != null && stackBox.hasSize)
        ? stackBox.size
        : const Size(360, 600);
    return _centerOfKey(_seatAnchorKeys[seat]!) ??
        _fallbackSeatOffset(seat, arenaSize);
  }

  void _triggerImpactFeedback() {
    HapticFeedback.mediumImpact();
    _shakeController.forward(from: 0);
  }

  void _spawnImpactRipple(Offset center, Color color, {bool isDouble = false}) {
    if (!mounted) return;
    _rippleController.duration = isDouble
        ? const Duration(milliseconds: 420)
        : const Duration(milliseconds: 360);
    setState(
      () => _activeRipple = _RippleData(
        center: center,
        color: color,
        isDouble: isDouble,
      ),
    );
    _rippleController.forward(from: 0);
  }

  void _spawnCallout(String text, Color color, {Offset? origin}) {
    if (!mounted) return;
    final stackCtx = _arenaStackKey.currentContext;
    final stackBox = stackCtx?.findRenderObject() as RenderBox?;
    final arenaSize = (stackBox != null && stackBox.hasSize)
        ? stackBox.size
        : const Size(360, 600);
    final resolvedOrigin =
        origin ??
        _centerOfKey(_boardBoxKey) ??
        Offset(arenaSize.width * 0.5, arenaSize.height * 0.42);
    _calloutSeq += 1;
    setState(() {
      _activeCallout = _CalloutData(
        id: _calloutSeq,
        text: text,
        color: color,
        origin: resolvedOrigin,
      );
    });
    _calloutController.forward(from: 0);
  }

  void _triggerSeatReaction(TableSeat seat, String text, Color color) {
    if (!mounted) return;
    setState(() {
      _seatReactions[seat] = _SeatReaction(text: text, color: color);
    });
    _reactionController.forward(from: 0);
  }

  void _showTaunt(String taunt) {
    HapticFeedback.selectionClick();
    _tauntTimer?.cancel();
    setState(() => _activeTaunt = taunt);
    _tauntTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _activeTaunt = null);
    });
  }

  void _cycleTableTheme() {
    HapticFeedback.selectionClick();
    final themes = DominoTableThemes.all;
    final currentId = widget.profileService.profile.selectedTableThemeId;
    final idx = themes.indexWhere((t) => t.id == currentId);
    final next = themes[(idx + 1) % themes.length];
    widget.profileService.updateTableTheme(next.id);
    setState(() => _statusBanner = '🎨 Felt switched to ${next.name}');
  }

  void _toggleAnimSpeed() {
    HapticFeedback.selectionClick();
    setState(() {
      _animSpeed = _animSpeed == DominoAnimationSpeed.normal
          ? DominoAnimationSpeed.fast
          : DominoAnimationSpeed.normal;
      _statusBanner = _animSpeed == DominoAnimationSpeed.fast
          ? '⏩ Fast animations ON'
          : '🎬 Normal realistic animations ON';
    });
  }

  void _spawnKnock(Offset origin) {
    if (!mounted) return;
    setState(() => _knockOrigin = origin);
    _knockController.forward(from: 0);
  }

  double get _tableZoomMultiplier => switch (_tableZoomMode) {
    TableZoomMode.auto => 1.0,
    TableZoomMode.compact => 0.86,
    TableZoomMode.cozy => 1.12,
  };

  String get _tableZoomLabel => switch (_tableZoomMode) {
    TableZoomMode.auto => '🔍 AUTO',
    TableZoomMode.compact => '🔍 MINI',
    TableZoomMode.cozy => '🔍 COZY',
  };

  void _cycleTableZoom() {
    HapticFeedback.selectionClick();
    setState(() {
      _tableZoomMode = switch (_tableZoomMode) {
        TableZoomMode.auto => TableZoomMode.compact,
        TableZoomMode.compact => TableZoomMode.cozy,
        TableZoomMode.cozy => TableZoomMode.auto,
      };
    });
  }

  String get _handSortLabel => switch (_handSortMode) {
    HandSortMode.dealOrder => '🔀 ORDER',
    HandSortMode.playableFirst => '🔀 PLAYABLE',
    HandSortMode.highPips => '🔀 PIPS',
  };

  void _cycleHandSort() {
    HapticFeedback.selectionClick();
    setState(() {
      _handSortMode = switch (_handSortMode) {
        HandSortMode.dealOrder => HandSortMode.playableFirst,
        HandSortMode.playableFirst => HandSortMode.highPips,
        HandSortMode.highPips => HandSortMode.dealOrder,
      };
    });
    _turnPopController.forward(from: 0);
  }

  List<DominoTile> _sortedHand(List<DominoTile> hand) {
    if (_handSortMode == HandSortMode.dealOrder) return hand;
    final copy = List<DominoTile>.from(hand);
    if (_handSortMode == HandSortMode.highPips) {
      copy.sort((a, b) {
        final pipCmp = b.pipSum.compareTo(a.pipSum);
        if (pipCmp != 0) return pipCmp;
        if (a.isDouble != b.isDouble) return a.isDouble ? -1 : 1;
        return b.right.compareTo(a.right);
      });
      return copy;
    }
    copy.sort((a, b) {
      final aPlayable = _legalSidesFor(a).isNotEmpty;
      final bPlayable = _legalSidesFor(b).isNotEmpty;
      if (aPlayable != bPlayable) return aPlayable ? -1 : 1;
      final pipCmp = b.pipSum.compareTo(a.pipSum);
      if (pipCmp != 0) return pipCmp;
      return b.right.compareTo(a.right);
    });
    return copy;
  }

  void _showHint() {
    if (_isOnline || _engine == null || !_isMyTurn || _isRoundOver) return;
    final rec = _engine!.recommendMove(_engine!.currentPlayerIndex);
    if (rec == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _hintedTile = rec.tile;
      _statusBanner =
          '💡 Hint: Play ${rec.tile} on ${rec.side.name.toUpperCase()} (${rec.reason})';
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

    _botTimer = Timer(_botThinkDuration, () async {
      if (!mounted || _engine == null || _engine!.isRoundOver) return;
      if (_isAnimatingMove) return;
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
        if (mounted) _scheduleBotTurnIfNeeded();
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
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _maybeAnimateOnlineOpponentMove(
    PartyRoomState? oldRoom,
    PartyRoomState? newRoom,
  ) async {
    if (oldRoom == null || newRoom == null || _isAnimatingMove) return;
    final oldChain = oldRoom.boardChain;
    final newChain = newRoom.boardChain;
    if (newChain.length != oldChain.length + 1) return;

    final addedLeft =
        oldChain.isNotEmpty &&
        (newChain.first.tileLeft != oldChain.first.tileLeft ||
            newChain.first.tileRight != oldChain.first.tileRight ||
            newChain.first.placedBy != oldChain.first.placedBy);
    final placedIndex = addedLeft ? 0 : newChain.length - 1;
    final entry = newChain[placedIndex];
    if (entry.placedBy == widget.localUid) return;

    final side = addedLeft ? ChainEndSide.left : ChainEndSide.right;
    final tile = DominoTile(entry.tileLeft, entry.tileRight);
    final sourceSeat = _seatForPlayerId(entry.placedBy);
    final start = _resolveSeatStartOffset(sourceSeat);
    final end = _resolveTargetOffset(side, oldChain.isEmpty);

    _isAnimatingMove = true;
    _hiddenOnlineChainIndex = placedIndex;
    setState(() {
      _activeFlight = _FlightData(
        tile: tile,
        displayLeft: entry.displayLeft,
        displayRight: entry.displayRight,
        start: start,
        end: end,
        sourceSeat: sourceSeat,
        targetSide: side,
        landsVertical: tile.isDouble,
        isBoneyardBack: false,
        accentColor: VibeColors.electricCyan,
        isDoubleSlam: tile.isDouble,
      );
    });

    _flightController.duration = const Duration(milliseconds: 420);
    try {
      await _flightController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    setState(() {
      _activeFlight = null;
      _hiddenOnlineChainIndex = null;
      _isAnimatingMove = false;
      _settlingPlacedTile = tile;
    });
    _settleController.forward(from: 0);
    _triggerImpactFeedback();
    _spawnImpactRipple(
      end,
      tile.isDouble ? VibeColors.warmGold : VibeColors.electricCyan,
      isDouble: tile.isDouble,
    );
    if (tile.isDouble) {
      _spawnCallout('💥 DOUBLE SLAM!', VibeColors.hotMagenta, origin: end);
    }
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

  Future<void> _handleTileTap(
    DominoTile tile, {
    BuildContext? sourceTileContext,
  }) async {
    if (_isAnimatingMove) return;
    final sides = _legalSidesFor(tile);
    if (sides.isEmpty) {
      HapticFeedback.selectionClick();
      setState(() {
        _statusBanner = 'Tile $tile does not match either glowing end.';
      });
      return;
    }

    if (sides.length == 1) {
      await _attemptPlaceTile(
        tile,
        sides.first,
        sourceTileContext: sourceTileContext,
      );
    } else {
      setState(() {
        _selectedTileForChoice = tile;
        _statusBanner = 'Tap LEFT or RIGHT glowing end to snap $tile!';
      });
    }
  }

  Future<void> _attemptPlaceTile(
    DominoTile tile,
    ChainEndSide side, {
    BuildContext? sourceTileContext,
    bool fromDragDrop = false,
  }) async {
    if (_isAnimatingMove) return;

    final chainIsEmpty = _chain.isEmpty;
    if (!_isOnline) {
      final engine = _engine!;
      if (!engine.canPlaceTile(tile, side)) {
        setState(() => _statusBanner = 'That tile does not match that end.');
        return;
      }
    }

    final oriented = DominoesEngine.orientTileForChain(
      tile: tile,
      side: side,
      chainIsEmpty: chainIsEmpty,
      leftEnd: _leftEnd,
      rightEnd: _rightEnd,
    );

    final actorSeat = _isOnline
        ? TableSeat.bottom
        : _seatForPlayerId(_engine!.currentPlayer.id);
    final actorName = _isOnline
        ? widget.profileService.profile.displayName
        : _engine!.currentPlayer.name;
    final accentColor = _isOnline
        ? VibeColors.acidLime
        : (_engine!.currentPlayer.isBot
              ? VibeColors.comingSoonViolet
              : VibeColors.electricCyan);
    final isDoubleSlam = tile.isDouble;
    final wasSpinnerBefore =
        !_isOnline && _engine!.spinnerTile == null && tile.isDouble;

    _scrollChainToEnd(side);
    final endOffset = _resolveTargetOffset(side, chainIsEmpty);
    final startOffset = fromDragDrop
        ? endOffset + const Offset(0, -28)
        : (actorSeat == TableSeat.bottom && sourceTileContext != null)
        ? (_centerOfContext(sourceTileContext) ??
              _resolveSeatStartOffset(actorSeat))
        : _resolveSeatStartOffset(actorSeat);

    _blitzTimer?.cancel();
    _isAnimatingMove = true;
    setState(() {
      _selectedTileForChoice = null;
      _hintedTile = null;
      _flyingHandTile = (actorSeat == TableSeat.bottom) ? tile : null;
      _activeFlight = _FlightData(
        tile: tile,
        displayLeft: oriented.displayLeft,
        displayRight: oriented.displayRight,
        start: startOffset,
        end: endOffset,
        sourceSeat: actorSeat,
        targetSide: side,
        landsVertical: tile.isDouble,
        isBoneyardBack: false,
        accentColor: accentColor,
        isDoubleSlam: isDoubleSlam,
      );
      if (!_isOnline && _engine!.currentPlayer.isBot) {
        _statusBanner = '🤖 $actorName placing $tile...';
      }
    });

    _flightController.duration = fromDragDrop
        ? const Duration(milliseconds: 220)
        : _placeDuration;
    try {
      await _flightController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;

    setState(() {
      _activeFlight = null;
      _flyingHandTile = null;
    });

    if (_isOnline) {
      final service = widget.partyService;
      final code = widget.roomCode;
      _isAnimatingMove = false;
      if (service == null || code == null) return;
      try {
        await service.submitDominoMove(
          roomCode: code,
          tileLeft: tile.left,
          tileRight: tile.right,
          placeOnLeft: side == ChainEndSide.left,
        );
        _triggerImpactFeedback();
        _spawnImpactRipple(
          endOffset,
          isDoubleSlam ? VibeColors.warmGold : accentColor,
          isDouble: isDoubleSlam,
        );
        if (isDoubleSlam) {
          _spawnCallout(
            '💥 DOUBLE SLAM!',
            VibeColors.hotMagenta,
            origin: endOffset,
          );
        }
        if (mounted) {
          setState(() {
            _statusBanner = null;
            _settlingPlacedTile = tile;
          });
          _settleController.forward(from: 0);
        }
      } catch (error) {
        if (mounted) setState(() => _statusBanner = 'Move rejected: $error');
      }
      return;
    }

    final engine = _engine!;
    final activeIdx = engine.currentPlayerIndex;
    final prevTurn = activeIdx;
    final ok = engine.placeTile(activeIdx, tile, side);
    _isAnimatingMove = false;
    if (!ok) {
      setState(() => _statusBanner = 'That tile does not match that end.');
      return;
    }

    _triggerImpactFeedback();
    _spawnImpactRipple(
      endOffset,
      isDoubleSlam ? VibeColors.warmGold : accentColor,
      isDouble: isDoubleSlam,
    );
    _scrollChainToEnd(side);

    final fivesBonus = engine.lastAllFivesBonus;
    final hitCapicua = engine.lastWinWasCapicua;
    final actorHandCount = engine.players[activeIdx].hand.length;
    final actorStreak = engine.lastActorStreak;

    if (hitCapicua) {
      _spawnCallout(
        '⚡ CAPICÚA! +${engine.lastCapicuaBonus}',
        VibeColors.electricCyan,
        origin: endOffset,
      );
    } else if (engine.isRoundOver &&
        engine.winReason == DominoWinReason.blockedBoard) {
      _spawnCallout('🔒 BLOCKED!', VibeColors.hotMagenta, origin: endOffset);
    } else if (fivesBonus > 0) {
      _spawnCallout(
        isDoubleSlam ? '💥 DOUBLE +$fivesBonus!' : '🔥 +$fivesBonus ALL-FIVES!',
        VibeColors.warmGold,
        origin: endOffset,
      );
    } else if (wasSpinnerBefore) {
      _spawnCallout('👑 SPINNER SLAM!', VibeColors.warmGold, origin: endOffset);
    } else if (isDoubleSlam) {
      _spawnCallout(
        '💥 DOUBLE SLAM!',
        VibeColors.hotMagenta,
        origin: endOffset,
      );
    } else if (actorStreak >= 3 && !engine.isRoundOver) {
      _spawnCallout(
        '🔥 HOT STREAK x$actorStreak!',
        VibeColors.acidLime,
        origin: endOffset,
      );
    }

    if (fivesBonus > 0) {
      _triggerSeatReaction(actorSeat, '+$fivesBonus 🔥', VibeColors.warmGold);
    } else if (actorHandCount == 1 && !engine.isRoundOver) {
      _triggerSeatReaction(actorSeat, '⚠️ 1 LEFT!', VibeColors.danger);
    } else if (isDoubleSlam) {
      _triggerSeatReaction(actorSeat, '💥 BOOM!', VibeColors.hotMagenta);
    } else if (actorStreak >= 3 && !engine.isRoundOver) {
      _triggerSeatReaction(actorSeat, '🔥 x$actorStreak!', VibeColors.acidLime);
    }

    setState(() {
      _settlingPlacedTile = tile;
      _statusBanner = hitCapicua
          ? '⚡ $actorName hit CAPICÚA! (+${engine.lastCapicuaBonus} bonus)'
          : (fivesBonus > 0
                ? '🔥 $actorName scored +$fivesBonus ALL-FIVES!'
                : '$actorName placed [${oriented.displayLeft}|${oriented.displayRight}]');
      if (!engine.isRoundOver &&
          _privacyCurtainEnabled &&
          engine.currentPlayerIndex != prevTurn &&
          !engine.currentPlayer.isBot) {
        _isHandHidden = true;
      }
    });
    _settleController.forward(from: 0);
    _syncTurnHandVisibility();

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
    if (_isAnimatingMove) return;

    final actorSeat = _isOnline
        ? TableSeat.bottom
        : _seatForPlayerId(_engine!.currentPlayer.id);
    final stackCtx = _arenaStackKey.currentContext;
    final stackBox = stackCtx?.findRenderObject() as RenderBox?;
    final arenaSize = (stackBox != null && stackBox.hasSize)
        ? stackBox.size
        : const Size(360, 600);
    final startOffset =
        _centerOfKey(_boneyardBadgeKey) ??
        Offset(arenaSize.width * 0.72, arenaSize.height * 0.18);
    final endOffset = _resolveSeatStartOffset(actorSeat);

    _isAnimatingMove = true;
    setState(() {
      _activeFlight = _FlightData(
        tile: const DominoTile(0, 0),
        displayLeft: 0,
        displayRight: 0,
        start: startOffset,
        end: endOffset,
        sourceSeat: TableSeat.top,
        targetSide: null,
        landsVertical: true,
        isBoneyardBack: true,
        accentColor: VibeColors.warmGold,
      );
    });

    _flightController.duration = _drawDuration;
    try {
      await _flightController.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;

    setState(() => _activeFlight = null);

    if (_isOnline) {
      final service = widget.partyService;
      final code = widget.roomCode;
      _isAnimatingMove = false;
      if (service == null || code == null) return;
      await service.drawDominoTile(code);
      HapticFeedback.lightImpact();
      if (mounted) {
        setState(() => _statusBanner = 'Drew a tile from the boneyard.');
      }
      return;
    }

    final engine = _engine!;
    final actorName = engine.currentPlayer.name;
    final isBotActor = engine.currentPlayer.isBot;
    final drawn = engine.drawFromBoneyard(engine.currentPlayerIndex);
    _isAnimatingMove = false;
    if (drawn != null) {
      HapticFeedback.lightImpact();
      if (isBotActor) {
        _triggerSeatReaction(actorSeat, '😤 HMMM...', VibeColors.warmGold);
      }
      setState(() {
        _statusBanner = isBotActor
            ? '🤖 $actorName drew a tile!'
            : 'Drew $drawn from the boneyard!';
      });
    }
  }

  Future<void> _handlePassTurn() async {
    if (_isAnimatingMove) return;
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
    final actorName = engine.currentPlayer.name;
    final actorSeat = _seatForPlayerId(engine.currentPlayer.id);
    final ok = engine.passTurn(engine.currentPlayerIndex);
    if (!ok) return;

    final knockPos = _resolveSeatStartOffset(actorSeat);
    HapticFeedback.mediumImpact();
    _spawnKnock(knockPos);
    _triggerSeatReaction(actorSeat, '🧱 BLOCKED!', VibeColors.hotMagenta);
    if (engine.isRoundOver &&
        engine.winReason == DominoWinReason.blockedBoard) {
      _spawnCallout('🔒 BLOCKED!', VibeColors.hotMagenta);
    } else {
      _spawnCallout('✊ KNOCK! PASS', VibeColors.warmGold, origin: knockPos);
    }
    setState(() {
      _selectedTileForChoice = null;
      _hintedTile = null;
      _statusBanner = '$actorName knocked & passed.';
      if (!engine.isRoundOver &&
          _privacyCurtainEnabled &&
          !engine.currentPlayer.isBot) {
        _isHandHidden = true;
      }
    });
    _syncTurnHandVisibility();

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

  void _showSuitTrackerSheet() {
    final counts = DominoesEngine.playedSuitCounts(_chain);
    final moveEntries = _isOnline
        ? _chain.reversed
              .take(8)
              .map((p) => 'Placed [${p.displayLeft}|${p.displayRight}]')
              .toList()
        : _engine!.moveLog.reversed.take(8).toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: CartoonCard(
              borderColor: VibeColors.electricCyan,
              glow: true,
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.analytics_rounded,
                        color: VibeColors.electricCyan,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Suit & Pip Tracker (0–6)',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      NeonBadge(
                        label: 'BONE: $_boneyardCount',
                        color: VibeColors.warmGold,
                      ),
                    ],
                  ),
                  if (!_isOnline && _engine!.isTeamMatch) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Team Cyan: ${_engine!.teamScores[0]}  •  Team Magenta: ${_engine!.teamScores[1]}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.electricCyan,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ...List.generate(7, (suit) {
                    final played = counts[suit] ?? 0;
                    final ratio = (played / 7.0).clamp(0.0, 1.0);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '[$suit]',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: VibeColors.warmGold,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 10,
                                backgroundColor: VibeColors.bgDeep,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  played >= 7
                                      ? VibeColors.hotMagenta
                                      : VibeColors.electricCyan,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 36,
                            child: Text(
                              '$played/7',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: VibeColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  const Divider(color: VibeColors.surfaceLight, height: 1),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        size: 16,
                        color: VibeColors.warmGold,
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Recent Plays',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: VibeColors.warmGold,
                          ),
                        ),
                      ),
                      Text(
                        '${moveEntries.length} shown',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: VibeColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (moveEntries.isEmpty)
                    const Text(
                      'No plays yet — drop the first tile!',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: VibeColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    ...moveEntries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: VibeColors.bgDeep,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: VibeColors.surfaceLight,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            entry,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: VibeColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showRoundEndModal() {
    final gauntletIdx = !_isOnline ? widget.gauntletStageIndex : null;
    final humanBeatBoss =
        gauntletIdx != null && _engine != null && _engine!.winnerIndex == 0;
    final gauntletConquered =
        humanBeatBoss && gauntletIdx == DominoBossGauntlet.stages.length - 1;
    if (humanBeatBoss) {
      DominoBossGauntlet.recordStageWin(gauntletIdx);
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final isOnline = _isOnline;
        String winnerName = 'Winner';
        PresetAvatar winnerAvatar = PresetAvatars.all.first;
        String reasonLabel = 'DOMINO!';
        int pointsAwarded = 0;
        int capicuaBonus = 0;
        bool wasCapicua = false;
        bool isMatchChampion = false;
        bool isTeamMatch = false;
        List<int> teamScores = const [0, 0];
        int? targetScore;
        List<({String name, String avatarId, int score, int? pipsLeft})> rows =
            [];
        List<String> recentLog = const [];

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
          recentLog = _chain.reversed
              .take(5)
              .map((p) => 'Placed [${p.displayLeft}|${p.displayRight}]')
              .toList();
        } else {
          final engine = _engine!;
          isTeamMatch = engine.isTeamMatch;
          teamScores = List<int>.from(engine.teamScores);
          targetScore = engine.targetScore;
          isMatchChampion = targetScore != null && engine.isMatchOver;
          wasCapicua = engine.lastWinWasCapicua;
          capicuaBonus = engine.lastCapicuaBonus;
          final winner = engine.players[engine.winnerIndex ?? 0];
          winnerName = isMatchChampion && isTeamMatch
              ? (engine.matchWinnerTeamIndex == 0
                    ? 'TEAM CYAN'
                    : 'TEAM MAGENTA')
              : winner.name;
          winnerAvatar = PresetAvatars.byId(winner.avatarId);
          reasonLabel = gauntletConquered
              ? '👑 GAUNTLET CONQUERED!'
              : (humanBeatBoss
                    ? '⚔️ BOSS DEFEATED!'
                    : (isMatchChampion
                          ? '🏆 MATCH CHAMPION!'
                          : (wasCapicua
                                ? '⚡ CAPICÚA!'
                                : (engine.winReason ==
                                          DominoWinReason.blockedBoard
                                      ? 'BLOCKED BOARD!'
                                      : 'DOMINO!'))));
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
          recentLog = engine.moveLog.reversed.take(5).toList();
        }

        final isHost = !isOnline || widget.partyRoom?.hostId == widget.localUid;
        final hasNextBoss =
            humanBeatBoss && gauntletIdx < DominoBossGauntlet.stages.length - 1;
        final nextLabel = !isHost
            ? 'WAITING...'
            : (hasNextBoss
                  ? 'NEXT BOSS ➡'
                  : (gauntletIdx != null && !humanBeatBoss
                        ? 'RETRY BOSS'
                        : (isMatchChampion ? 'NEW MATCH' : 'NEXT ROUND')));

        return Dialog(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NeonBadge(
                  label: reasonLabel,
                  color: wasCapicua
                      ? VibeColors.electricCyan
                      : VibeColors.warmGold,
                  icon: Icons.emoji_events_rounded,
                  filled: true,
                  glow: wasCapicua,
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
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: VibeColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '+$pointsAwarded pts this round',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: VibeColors.acidLime,
                  ),
                ),
                if (wasCapicua && capicuaBonus > 0) ...[
                  const SizedBox(height: 6),
                  NeonBadge(
                    label: '⚡ CAPICÚA! +$capicuaBonus BONUS',
                    color: VibeColors.electricCyan,
                    glow: true,
                  ),
                ],
                if (isTeamMatch) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: VibeColors.electricCyan.withValues(
                              alpha: 0.16,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: VibeColors.electricCyan,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            'CYAN: ${teamScores[0]}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: VibeColors.electricCyan,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: VibeColors.hotMagenta.withValues(
                              alpha: 0.16,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: VibeColors.hotMagenta,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            'MAGENTA: ${teamScores[1]}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: VibeColors.hotMagenta,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                NeonBadge(
                  label: isOnline
                      ? 'SAVED TO LOCAL PROFILE'
                      : 'PASS & PLAY • STATS NOT SAVED',
                  color: isOnline ? VibeColors.acidLime : VibeColors.hotMagenta,
                ),
                const SizedBox(height: 14),
                ...rows.map((r) {
                  final scoreText = targetScore != null
                      ? '${r.score}/$targetScore'
                      : '${r.score} pts';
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
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                            scoreText,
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
                if (recentLog.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: VibeColors.bgDeep,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: VibeColors.surfaceLight,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'MOVE HISTORY',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: VibeColors.warmGold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...recentLog.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              '• $entry',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: VibeColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!isOnline) ...[
                  const SizedBox(height: 10),
                  BouncyCartoonButton(
                    key: const ValueKey('round_end_forfeit_button'),
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    borderRadius: 12,
                    borderWidth: 2,
                    backgroundColor: VibeColors.surfaceLight,
                    borderColor: VibeColors.hotMagenta,
                    onPressed: () =>
                        PartyBountiesSheet.show(dialogContext, initialTab: 1),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "🔥 DRAW LOSER'S FORFEIT",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.hotMagenta,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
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
                        key: hasNextBoss
                            ? const ValueKey('next_boss_button')
                            : null,
                        height: 46,
                        padding: EdgeInsets.zero,
                        backgroundColor: hasNextBoss
                            ? VibeColors.hotMagenta
                            : VibeColors.acidLime,
                        enabled: isHost,
                        onPressed: isHost
                            ? () async {
                                Navigator.of(dialogContext).pop();
                                if (isOnline) {
                                  await widget.partyService?.startDominoesRound(
                                    widget.roomCode!,
                                  );
                                } else if (hasNextBoss) {
                                  DominoesGame.openBossGauntletStage(
                                    context,
                                    profileService: widget.profileService,
                                    stageIndex: gauntletIdx + 1,
                                    replace: true,
                                  );
                                } else {
                                  setState(() {
                                    if (isMatchChampion) {
                                      _engine!.resetMatch();
                                    } else {
                                      _engine!.startRound();
                                    }
                                    _confettiActive = false;
                                    _activeCallout = null;
                                    _seatReactions.clear();
                                    _selectedTileForChoice = null;
                                    _hintedTile = null;
                                    _settlingPlacedTile = null;
                                    _knockOrigin = null;
                                    _manualTrayCollapsed = false;
                                    _isHandHidden = _privacyCurtainEnabled;
                                    _statusBanner = null;
                                  });
                                  _syncTurnHandVisibility(popActiveRack: true);
                                  _dealController.forward(from: 0);
                                  _restartBlitzTimer();
                                  _scheduleBotTurnIfNeeded();
                                }
                              }
                            : null,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            nextLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: hasNextBoss
                                  ? VibeColors.textPrimary
                                  : VibeColors.bgDeep,
                            ),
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

    return ListenableBuilder(
      listenable: widget.profileService,
      builder: (context, _) {
        final tableTheme = widget.gauntletStageIndex != null
            ? DominoTableThemes.byId(
                DominoBossGauntlet
                    .stages[widget.gauntletStageIndex!.clamp(
                      0,
                      DominoBossGauntlet.stages.length - 1,
                    )]
                    .tableThemeId,
              )
            : widget.profileService.profile.tableTheme;
        final seated = _buildSeatedPlayers();
        _SeatedPlayer? seatFor(TableSeat seat) {
          for (final s in seated) {
            if (s.seat == seat) return s;
          }
          return null;
        }

        final bottomPlayer = seatFor(TableSeat.bottom);
        final topPlayer = seatFor(TableSeat.top);
        final leftPlayer = seatFor(TableSeat.left);
        final rightPlayer = seatFor(TableSeat.right);

        return VibeScaffoldBackground(
          child: Stack(
            children: [
              Scaffold(
                backgroundColor: Colors.transparent,
                appBar: AppBar(
                  titleSpacing: 8,
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          _isOnline ? 'Room ${widget.roomCode}' : 'Dominoes',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      NeonBadge(
                        label: _isOnline ? 'LIVE' : 'OFFLINE',
                        color: _isOnline
                            ? VibeColors.acidLime
                            : VibeColors.hotMagenta,
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Switch tabletop felt',
                      onPressed: _cycleTableTheme,
                      icon: Icon(
                        Icons.palette_outlined,
                        color: tableTheme.rimColor,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Suit & pip tracker',
                      onPressed: _showSuitTrackerSheet,
                      icon: const Icon(
                        Icons.analytics_outlined,
                        color: VibeColors.warmGold,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Toggle animation speed',
                      onPressed: _toggleAnimSpeed,
                      icon: Icon(
                        Icons.speed_rounded,
                        color: _animSpeed == DominoAnimationSpeed.fast
                            ? VibeColors.acidLime
                            : VibeColors.textMuted,
                      ),
                    ),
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
                    child: Stack(
                      key: _arenaStackKey,
                      children: [
                        Column(
                          children: [
                            if ((!_isOnline &&
                                    (widget.allFivesEnabled ||
                                        widget.capicuaEnabled ||
                                        widget.blitzEnabled ||
                                        widget.targetScore != null ||
                                        widget.gauntletStageIndex != null ||
                                        _engine!.isTeamMatch)) ||
                                _isCurrentPlayerBot)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 1, 8, 3),
                                child: Wrap(
                                  spacing: 5,
                                  runSpacing: 3,
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (!_isOnline &&
                                        widget.gauntletStageIndex != null)
                                      NeonBadge(
                                        label:
                                            '⚔️ BOSS ${widget.gauntletStageIndex! + 1}/3',
                                        color: VibeColors.hotMagenta,
                                        glow: true,
                                      ),
                                    if (!_isOnline && widget.allFivesEnabled)
                                      const NeonBadge(
                                        label: '🔥 ALL-FIVES',
                                        color: VibeColors.hotMagenta,
                                      ),
                                    if (!_isOnline && widget.capicuaEnabled)
                                      const NeonBadge(
                                        label: '⚡ CAPICÚA',
                                        color: VibeColors.electricCyan,
                                      ),
                                    if (!_isOnline && _engine!.isTeamMatch)
                                      NeonBadge(
                                        label:
                                            '2v2 C:${_engine!.teamScores[0]} M:${_engine!.teamScores[1]}',
                                        color: VibeColors.electricCyan,
                                      ),
                                    if (!_isOnline &&
                                        widget.targetScore != null)
                                      NeonBadge(
                                        label: 'GOAL ${widget.targetScore}',
                                        color: VibeColors.acidLime,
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
                                            '🤖 ${_engine!.currentPlayer.name} aiming...',
                                        color: VibeColors.comingSoonViolet,
                                      ),
                                  ],
                                ),
                              ),
                            if (topPlayer != null) _buildTopSeatBar(topPlayer),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (leftPlayer != null)
                                      _buildSideSeatRail(
                                        leftPlayer,
                                        TableSeat.left,
                                      ),
                                    Expanded(
                                      child: _buildBoardArea(
                                        chain,
                                        leftEnd,
                                        rightEnd,
                                        tableTheme,
                                      ),
                                    ),
                                    if (rightPlayer != null)
                                      _buildSideSeatRail(
                                        rightPlayer,
                                        TableSeat.right,
                                      ),
                                  ],
                                ),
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
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  3,
                                  10,
                                  0,
                                ),
                                child: Text(
                                  _statusBanner!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: VibeColors.warmGold,
                                  ),
                                ),
                              ),
                            if (_showTauntStrip) ...[
                              const SizedBox(height: 4),
                              _buildTauntsBar(),
                            ],
                            const SizedBox(height: 4),
                            _buildHandDock(
                              activeHand,
                              canPlayAny,
                              bottomPlayer,
                            ),
                          ],
                        ),
                        if (_activeFlight != null)
                          _buildFlyingDominoOverlay(_activeFlight!),
                        if (_activeRipple != null)
                          _buildImpactRippleOverlay(_activeRipple!),
                        if (_knockOrigin != null)
                          _buildKnockOverlay(_knockOrigin!),
                        if (_activeCallout != null)
                          _buildFloatingCalloutOverlay(_activeCallout!),
                      ],
                    ),
                  ),
                ),
              ),
              if (_activeTaunt != null)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 210,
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
                                color: VibeColors.warmGold.withValues(
                                  alpha: 0.45,
                                ),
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
                accentColor:
                    (!_isOnline && (_engine?.lastWinWasCapicua ?? false))
                    ? VibeColors.electricCyan
                    : VibeColors.warmGold,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFlyingDominoOverlay(_FlightData flight) {
    final skin = widget.profileService.profile.tileSkin;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _flightController,
          builder: (context, _) {
            final rawT = _flightController.value;
            final t = Curves.easeInOutCubic.transform(rawT);
            final lift = math.sin(rawT * math.pi);
            final arcHeight = flight.isDoubleSlam ? -48.0 : -36.0;
            final control =
                Offset.lerp(flight.start, flight.end, 0.5)! +
                Offset(0, arcHeight);
            final inv = 1.0 - t;
            final pos = Offset(
              inv * inv * flight.start.dx +
                  2 * inv * t * control.dx +
                  t * t * flight.end.dx,
              inv * inv * flight.start.dy +
                  2 * inv * t * control.dy +
                  t * t * flight.end.dy,
            );
            final scalePeak = flight.isDoubleSlam ? 1.22 : 1.14;
            final scale = t < 0.42
                ? (0.88 + ((scalePeak - 0.88) * (t / 0.42)))
                : (scalePeak - ((scalePeak - 0.72) * ((t - 0.42) / 0.58)));
            final startAngle = switch (flight.sourceSeat) {
              TableSeat.left => flight.landsVertical ? -math.pi / 2 : 0.0,
              TableSeat.right => flight.landsVertical ? math.pi / 2 : 0.0,
              _ => flight.landsVertical ? 0.0 : math.pi / 2,
            };
            // Dynamic velocity-tilt banks the tile along its horizontal arc.
            final vxBank = ((flight.end.dx - flight.start.dx) * 0.00095).clamp(
              -0.22,
              0.22,
            );
            final angle = flight.isBoneyardBack
                ? vxBank * lift
                : startAngle * (1.0 - t) + vxBank * lift;
            final width = flight.isBoneyardBack
                ? 22.0
                : (flight.landsVertical ? 56.0 : 96.0);
            final height = flight.isBoneyardBack
                ? 34.0
                : (flight.landsVertical ? 98.0 : 52.0);
            final shadowDrop = 2.0 + (18.0 * lift);
            final shadowSpread = (1.0 - (0.35 * lift));

            return Stack(
              children: [
                // Compressing airborne drop shadow underneath the flying tile.
                Positioned(
                  left: pos.dx - (width * 0.42 * shadowSpread),
                  top: pos.dy - (height * 0.34 * shadowSpread) + shadowDrop,
                  child: Container(
                    width: width * 0.84 * shadowSpread,
                    height: height * 0.68 * shadowSpread,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: VibeColors.borderDark.withValues(
                            alpha: 0.42 + (0.28 * (1.0 - lift)),
                          ),
                          blurRadius: 6.0 + (16.0 * lift),
                          spreadRadius: 1.0 + (2.0 * lift),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: pos.dx - (width / 2),
                  top: pos.dy - (height / 2),
                  child: Transform.rotate(
                    angle: angle,
                    child: Transform.scale(
                      scale: scale,
                      child: flight.isBoneyardBack
                          ? const _MiniDominoBackTile(
                              key: ValueKey('flying_boneyard_tile'),
                              horizontal: false,
                              width: 22,
                              height: 34,
                            )
                          : _DominoTileWidget(
                              key: const ValueKey('flying_domino_tile'),
                              left: flight.displayLeft,
                              right: flight.displayRight,
                              horizontal: !flight.landsVertical,
                              scale: flight.landsVertical ? 0.84 : 0.92,
                              highlightColor: flight.isDoubleSlam
                                  ? VibeColors.warmGold
                                  : flight.accentColor,
                              skin: skin,
                            ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildKnockOverlay(Offset origin) {
    return Positioned.fill(
      key: const ValueKey('table_knock_overlay'),
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _knockController,
          builder: (context, _) {
            final raw = _knockController.value;
            if (raw <= 0 || raw >= 1) return const SizedBox.shrink();
            final t1 = Curves.easeOutCubic.transform(raw);
            final r1 = 16.0 + (46.0 * t1);
            final a1 = (1.0 - t1).clamp(0.0, 1.0) * 0.85;
            final delayed = ((raw - 0.22) / 0.78).clamp(0.0, 1.0);
            final t2 = Curves.easeOutCubic.transform(delayed);
            final r2 = 14.0 + (58.0 * t2);
            final a2 = (1.0 - t2).clamp(0.0, 1.0) * 0.70;

            return Stack(
              children: [
                Positioned(
                  left: origin.dx - r1,
                  top: origin.dy - r1,
                  child: Container(
                    width: r1 * 2,
                    height: r1 * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: VibeColors.warmGold.withValues(alpha: a1),
                        width: 3.4 * (1.0 - t1 * 0.45),
                      ),
                    ),
                  ),
                ),
                if (delayed > 0)
                  Positioned(
                    left: origin.dx - r2,
                    top: origin.dy - r2,
                    child: Container(
                      width: r2 * 2,
                      height: r2 * 2,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: VibeColors.hotMagenta.withValues(alpha: a2),
                          width: 2.6 * (1.0 - t2 * 0.45),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildImpactRippleOverlay(_RippleData ripple) {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _rippleController,
          builder: (context, _) {
            final rawT = _rippleController.value;
            final t = Curves.easeOutCubic.transform(rawT);
            final radius = 24.0 + ((ripple.isDouble ? 68.0 : 54.0) * t);
            final alpha = (1.0 - t).clamp(0.0, 1.0) * 0.80;

            final delayedRaw = ((rawT - 0.16) / 0.84).clamp(0.0, 1.0);
            final delayedT = Curves.easeOutCubic.transform(delayedRaw);
            final outerRadius = 18.0 + (82.0 * delayedT);
            final outerAlpha = (1.0 - delayedT).clamp(0.0, 1.0) * 0.72;

            return Stack(
              children: [
                Positioned(
                  left: ripple.center.dx - radius,
                  top: ripple.center.dy - radius,
                  child: Container(
                    width: radius * 2,
                    height: radius * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ripple.color.withValues(alpha: alpha),
                        width: (ripple.isDouble ? 4.4 : 3.5) * (1.0 - t * 0.5),
                      ),
                    ),
                  ),
                ),
                if (ripple.isDouble && delayedRaw > 0)
                  Positioned(
                    left: ripple.center.dx - outerRadius,
                    top: ripple.center.dy - outerRadius,
                    child: Container(
                      width: outerRadius * 2,
                      height: outerRadius * 2,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: VibeColors.warmGold.withValues(
                            alpha: outerAlpha,
                          ),
                          width: 3.0 * (1.0 - delayedT * 0.5),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFloatingCalloutOverlay(_CalloutData callout) {
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return AnimatedBuilder(
              animation: _calloutController,
              builder: (context, _) {
                final raw = _calloutController.value;
                if (raw <= 0 || raw >= 1) return const SizedBox.shrink();
                final popT = (raw / 0.24).clamp(0.0, 1.0);
                final scale = Curves.easeOutBack.transform(popT);
                final rise = Curves.easeOutCubic.transform(raw) * 58.0;
                final fade = raw > 0.65
                    ? (1.0 - ((raw - 0.65) / 0.35)).clamp(0.0, 1.0)
                    : 1.0;

                final boxW = math.min(
                  220.0,
                  math.max(120.0, constraints.maxWidth - 16.0),
                );
                final halfW = boxW / 2.0;
                final clampedCenterX = callout.origin.dx
                    .clamp(halfW, math.max(halfW, constraints.maxWidth - halfW))
                    .toDouble();
                final clampedTop = (callout.origin.dy - 26.0 - rise)
                    .clamp(14.0, math.max(14.0, constraints.maxHeight - 54.0))
                    .toDouble();

                return Stack(
                  children: [
                    Positioned(
                      left: clampedCenterX - halfW,
                      width: boxW,
                      top: clampedTop,
                      child: Opacity(
                        opacity: fade,
                        child: Center(
                          child: Transform.scale(
                            scale: 0.65 + (0.35 * scale),
                            child: CartoonCalloutChip(
                              key: const ValueKey('floating_callout'),
                              label: callout.text,
                              accentColor: callout.color,
                              fontSize: 12.5,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildOneLeftPill({bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 4 : 6,
        vertical: compact ? 1.5 : 2,
      ),
      decoration: BoxDecoration(
        color: VibeColors.danger,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: VibeColors.borderDark, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: VibeColors.danger.withValues(alpha: 0.65),
            blurRadius: 10,
            spreadRadius: 0.5,
          ),
        ],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '1 LEFT!',
          style: TextStyle(
            fontSize: compact ? 7.5 : 8.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.3,
            color: VibeColors.textPrimary,
            height: 1.0,
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedReactionChip(_SeatReaction reaction) {
    return AnimatedBuilder(
      animation: _reactionController,
      builder: (context, _) {
        final raw = _reactionController.value;
        if (raw >= 1.0) return const SizedBox.shrink();
        final pop = Curves.easeOutBack.transform((raw / 0.22).clamp(0.0, 1.0));
        final fade = raw > 0.72
            ? (1.0 - ((raw - 0.72) / 0.28)).clamp(0.0, 1.0)
            : 1.0;
        return Opacity(
          opacity: fade,
          child: Transform.scale(
            scale: 0.65 + (0.35 * pop),
            child: CartoonCalloutChip(
              label: reaction.text,
              accentColor: reaction.color,
              fontSize: 9.5,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            ),
          ),
        );
      },
    );
  }

  Color _teamColor(int? teamIndex) {
    if (teamIndex == 0) return VibeColors.electricCyan;
    if (teamIndex == 1) return VibeColors.hotMagenta;
    return VibeColors.surfaceLight;
  }

  Widget _buildAnimatedSeatRack({
    required TableSeat seat,
    required Widget child,
  }) {
    return KeyedSubtree(
      key: ValueKey('active_seat_rack_${seat.name}'),
      child: AnimatedBuilder(
        animation: _turnPopController,
        child: child,
        builder: (context, inner) {
          final raw = _turnPopController.value;
          final eased = Curves.easeOutBack.transform(raw.clamp(0.0, 1.0));
          final dx = seat == TableSeat.left
              ? -10.0 * (1.0 - eased)
              : (seat == TableSeat.right ? 10.0 * (1.0 - eased) : 0.0);
          final dy = seat == TableSeat.top ? -10.0 * (1.0 - eased) : 0.0;
          return Opacity(
            opacity: raw.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(dx, dy),
              child: Transform.scale(
                scale: 0.72 + (0.28 * eased),
                child: inner,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopSeatBar(_SeatedPlayer player) {
    final borderColor = player.isActive
        ? VibeColors.electricCyan
        : (player.teamIndex != null
              ? _teamColor(player.teamIndex).withValues(alpha: 0.7)
              : VibeColors.surfaceLight);
    final visibleBacks = player.handCount.clamp(0, 7);
    final showOneLeft = !_isRoundOver && player.handCount == 1;
    final showStreak = player.streak >= 3;
    final reaction = _seatReactions[TableSeat.top];

    final seat = AnimatedContainer(
      key: const ValueKey('table_seat_top'),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      height: player.isActive ? 50 : 42,
      margin: const EdgeInsets.fromLTRB(6, 0, 6, 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor, width: player.isActive ? 3 : 2),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
          if (player.isActive)
            BoxShadow(
              color: VibeColors.electricCyan.withValues(alpha: 0.42),
              blurRadius: 12,
            ),
        ],
      ),
      child: Row(
        children: [
          KeyedSubtree(
            key: _seatAnchorKeys[TableSeat.top],
            child: NeonAvatarBadge(
              avatar: PresetAvatars.byId(player.avatarId),
              size: player.isActive ? 32 : 28,
              isActiveTurn: player.isActive,
              showTurnTag: true,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        player.isBot ? '🤖 ${player.name}' : player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          height: 1.08,
                        ),
                      ),
                    ),
                    if (showOneLeft) ...[
                      const SizedBox(width: 4),
                      _buildOneLeftPill(compact: true),
                    ],
                    if (showStreak) ...[
                      const SizedBox(width: 4),
                      Text(
                        '🔥x${player.streak}',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.acidLime,
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${player.score} pts • ${player.handCount} left',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: VibeColors.warmGold,
                    height: 1.08,
                  ),
                ),
              ],
            ),
          ),
          if (player.isActive && visibleBacks > 0) ...[
            const SizedBox(width: 6),
            Flexible(
              child: _buildAnimatedSeatRack(
                seat: TableSeat.top,
                child: Wrap(
                  spacing: 2,
                  children: List.generate(
                    visibleBacks,
                    (_) => const _MiniDominoBackTile(
                      horizontal: false,
                      width: 10,
                      height: 18,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        seat,
        if (reaction != null)
          Positioned(
            bottom: -10,
            right: 18,
            child: IgnorePointer(child: _buildAnimatedReactionChip(reaction)),
          ),
      ],
    );
  }

  Widget _buildSideSeatRail(_SeatedPlayer player, TableSeat seat) {
    final borderColor = player.isActive
        ? VibeColors.electricCyan
        : (player.teamIndex != null
              ? _teamColor(player.teamIndex).withValues(alpha: 0.7)
              : VibeColors.surfaceLight);
    final visibleBacks = player.handCount.clamp(0, 4);
    final showOneLeft = !_isRoundOver && player.handCount == 1;
    final showStreak = player.streak >= 3;
    final reaction = _seatReactions[seat];

    final rail = AnimatedContainer(
      key: ValueKey('table_seat_${seat.name}'),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: player.isActive ? 54 : 42,
      margin: EdgeInsets.only(
        right: seat == TableSeat.left ? 4 : 0,
        left: seat == TableSeat.right ? 4 : 0,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: player.isActive ? 4 : 2,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: player.isActive ? 3 : 2),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
          if (player.isActive)
            BoxShadow(
              color: VibeColors.electricCyan.withValues(alpha: 0.4),
              blurRadius: 12,
            ),
        ],
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KeyedSubtree(
                key: _seatAnchorKeys[seat],
                child: NeonAvatarBadge(
                  avatar: PresetAvatars.byId(player.avatarId),
                  size: player.isActive ? 32 : 26,
                  isActiveTurn: player.isActive,
                  showTurnTag: true,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                player.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 8.8,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                '${player.score}p',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.warmGold,
                ),
              ),
              if (showStreak)
                Text(
                  '🔥x${player.streak}',
                  style: const TextStyle(
                    fontSize: 7.5,
                    fontWeight: FontWeight.w900,
                    color: VibeColors.acidLime,
                  ),
                ),
              if (showOneLeft) ...[
                const SizedBox(height: 3),
                _buildOneLeftPill(compact: true),
              ] else
                Text(
                  '${player.handCount}t',
                  style: const TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: VibeColors.textMuted,
                  ),
                ),
              if (player.isActive && visibleBacks > 0) ...[
                const SizedBox(height: 5),
                _buildAnimatedSeatRack(
                  seat: seat,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(
                      visibleBacks,
                      (_) => const Padding(
                        padding: EdgeInsets.only(bottom: 3),
                        child: _MiniDominoBackTile(
                          horizontal: true,
                          width: 24,
                          height: 10,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        rail,
        if (reaction != null)
          Positioned(
            top: 8,
            left: seat == TableSeat.left ? 4 : null,
            right: seat == TableSeat.right ? 4 : null,
            child: IgnorePointer(child: _buildAnimatedReactionChip(reaction)),
          ),
      ],
    );
  }

  Widget _buildTauntsBar() {
    return SizedBox(
      height: 30,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        scrollDirection: Axis.horizontal,
        itemCount: _taunts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final taunt = _taunts[index];
          return GestureDetector(
            onTap: () => _showTaunt(taunt),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: VibeColors.surfaceCard,
                borderRadius: BorderRadius.circular(12),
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
                  fontSize: 10.5,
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

  int? _resolveSpinnerIndex(List<PlacedDomino> chain) {
    if (chain.isEmpty) return null;
    if (!_isOnline && _engine != null) {
      return _engine!.spinnerIndex;
    }
    final firstDoubleIdx = chain.indexWhere((p) => p.tile.isDouble);
    return firstDoubleIdx >= 0 ? firstDoubleIdx : null;
  }

  Widget _wrapSettlingTile(PlacedDomino placed, Widget child) {
    if (_settlingPlacedTile != placed.tile) return child;
    return AnimatedBuilder(
      animation: _settleController,
      child: child,
      builder: (context, inner) {
        final raw = _settleController.value;
        if (raw >= 1.0) return inner!;
        final eased = Curves.easeOutBack.transform(raw);
        final scale = 1.24 - (0.24 * eased);
        return Transform.scale(scale: scale, child: inner);
      },
    );
  }

  Widget _buildBoardArea(
    List<PlacedDomino> chain,
    int? leftEnd,
    int? rightEnd,
    DominoTableTheme tableTheme,
  ) {
    final spinnerIdx = _resolveSpinnerIndex(chain);
    final openSum = chain.isEmpty || leftEnd == null || rightEnd == null
        ? null
        : (chain.length == 1
              ? chain.first.displayLeft + chain.first.displayRight
              : leftEnd + rightEnd);
    final isFiveSum = openSum != null && openSum > 0 && openSum % 5 == 0;

    return Container(
      key: _boardBoxKey,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 1.0,
          colors: [tableTheme.feltEnd, tableTheme.feltStart],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: tableTheme.rimColor.withValues(alpha: 0.85),
          width: VibeTheme.cartoonBorderWidth,
        ),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
          BoxShadow(
            color: tableTheme.rimColor.withValues(alpha: 0.18),
            blurRadius: 18,
          ),
        ],
      ),
      child: ClipRRect(
        key: const ValueKey('domino_table_arena'),
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: CustomPaint(
                painter: _TableArenaFeltPainter(
                  rimColor: tableTheme.rimColor,
                  accentColor: tableTheme.accentColor,
                ),
              ),
            ),
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 3),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 5,
                      runSpacing: 4,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 5,
                          runSpacing: 3,
                          children: [
                            Text(
                              chain.isEmpty
                                  ? 'PLAY FIRST TILE'
                                  : 'L:$leftEnd • R:$rightEnd',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                                color: tableTheme.rimColor,
                              ),
                            ),
                            if (openSum != null)
                              Container(
                                key: const ValueKey('board_open_sum_badge'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isFiveSum
                                      ? VibeColors.warmGold.withValues(
                                          alpha: 0.24,
                                        )
                                      : VibeColors.bgDeep.withValues(
                                          alpha: 0.72,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isFiveSum
                                        ? VibeColors.warmGold
                                        : tableTheme.rimColor.withValues(
                                            alpha: 0.55,
                                          ),
                                    width: 1.5,
                                  ),
                                  boxShadow: isFiveSum
                                      ? [
                                          BoxShadow(
                                            color: VibeColors.warmGold
                                                .withValues(alpha: 0.45),
                                            blurRadius: 8,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  isFiveSum ? 'Σ $openSum 🔥' : 'Σ $openSum',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: isFiveSum
                                        ? VibeColors.warmGold
                                        : VibeColors.textPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            GestureDetector(
                              key: const ValueKey('board_zoom_toggle'),
                              onTap: _cycleTableZoom,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: VibeColors.bgDeep.withValues(
                                    alpha: 0.72,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: VibeColors.warmGold.withValues(
                                      alpha: 0.85,
                                    ),
                                    width: 1.6,
                                  ),
                                ),
                                child: Text(
                                  _tableZoomLabel,
                                  style: const TextStyle(
                                    fontSize: 8.8,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                    color: VibeColors.warmGold,
                                  ),
                                ),
                              ),
                            ),
                            GestureDetector(
                              key: const ValueKey('board_view_toggle'),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _useSnakeView = !_useSnakeView);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: VibeColors.bgDeep.withValues(
                                    alpha: 0.72,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: _useSnakeView
                                        ? VibeColors.acidLime
                                        : VibeColors.electricCyan,
                                    width: 1.6,
                                  ),
                                ),
                                child: Text(
                                  _useSnakeView ? '🐍 SNAKE' : '↔️ LINEAR',
                                  style: TextStyle(
                                    fontSize: 8.8,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                    color: _useSnakeView
                                        ? VibeColors.acidLime
                                        : VibeColors.electricCyan,
                                  ),
                                ),
                              ),
                            ),
                            NeonBadge(
                              key: _boneyardBadgeKey,
                              label: 'BONEYARD: $_boneyardCount',
                              color: VibeColors.warmGold,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: chain.isEmpty
                      ? _buildEmptyBoardDropTarget()
                      : (_useSnakeView
                            ? _buildSnakeBoardChain(
                                chain,
                                leftEnd!,
                                rightEnd!,
                                spinnerIdx,
                                tableTheme,
                              )
                            : _buildLinearBoardChain(
                                chain,
                                leftEnd!,
                                rightEnd!,
                                spinnerIdx,
                              )),
                ),
                if (chain.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildCompactDropTarget(
                            ChainEndSide.left,
                            leftEnd!,
                          ),
                        ),
                        const SizedBox(width: 6),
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
          ],
        ),
      ),
    );
  }

  Widget _buildLinearBoardChain(
    List<PlacedDomino> chain,
    int leftEnd,
    int rightEnd,
    int? spinnerIdx,
  ) {
    final rawScale =
        (chain.length >= 14
            ? 0.50
            : chain.length >= 7
            ? 0.56
            : 0.62) *
        _tableZoomMultiplier;
    final baseScale = rawScale.clamp(0.38, 0.72);
    return Center(
      child: SingleChildScrollView(
        controller: _chainScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
        child: Row(
          children: [
            _buildChainEndDropZone(
              ChainEndSide.left,
              leftEnd,
              width: 36,
              height: 40,
            ),
            const SizedBox(width: 5),
            ...List.generate(chain.length, (idx) {
              if (_hiddenOnlineChainIndex == idx) {
                return const SizedBox(width: 36);
              }
              final placed = chain[idx];
              final isDouble = placed.tile.isDouble;
              final isSpinner = spinnerIdx == idx;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _wrapSettlingTile(
                  placed,
                  _DominoTileWidget(
                    key: ValueKey(
                      'board_domino_${placed.tile.left}_${placed.tile.right}',
                    ),
                    left: placed.displayLeft,
                    right: placed.displayRight,
                    horizontal: !isDouble,
                    scale: isDouble ? baseScale * 0.86 : baseScale,
                    isSpinner: isSpinner,
                    skin: widget.profileService.profile.tileSkin,
                  ),
                ),
              );
            }),
            const SizedBox(width: 5),
            _buildChainEndDropZone(
              ChainEndSide.right,
              rightEnd,
              width: 36,
              height: 40,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSnakeBoardChain(
    List<PlacedDomino> chain,
    int leftEnd,
    int rightEnd,
    int? spinnerIdx,
    DominoTableTheme tableTheme,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableW = math.max(120.0, constraints.maxWidth - 20.0);
        final maxItemsPerRow = availableW >= 540
            ? 8
            : availableW >= 340
            ? 7
            : availableW >= 240
            ? 6
            : 5;

        final zoomScale =
            (chain.length >= 19
                ? 0.44
                : chain.length >= 12
                ? 0.48
                : chain.length >= 6
                ? 0.54
                : 0.60) *
            _tableZoomMultiplier;
        final widthFitScale =
            ((availableW - (maxItemsPerRow * 4.5)) / (maxItemsPerRow * 96.0))
                .clamp(0.38, 0.70);
        final tileScale = math.min(zoomScale, widthFitScale).clamp(0.38, 0.70);
        const dropZoneW = 34.0;
        const itemGap = 3.5;

        final entries = <({double width, Widget widget})>[
          (
            width: dropZoneW,
            widget: _buildChainEndDropZone(
              ChainEndSide.left,
              leftEnd,
              width: dropZoneW,
              height: (36.0 * (tileScale / 0.60)).clamp(30.0, 42.0),
            ),
          ),
          ...List.generate(chain.length, (idx) {
            if (_hiddenOnlineChainIndex == idx) {
              final w = (42.0 * tileScale).clamp(22.0, 42.0);
              return (width: w, widget: SizedBox(width: w));
            }
            final placed = chain[idx];
            final isDouble = placed.tile.isDouble;
            final isSpinner = spinnerIdx == idx;
            final drawScale = isDouble ? tileScale * 0.86 : tileScale;
            final tileW = (isDouble ? 56.0 : 96.0) * drawScale;
            return (
              width: tileW,
              widget: _wrapSettlingTile(
                placed,
                _DominoTileWidget(
                  key: ValueKey(
                    'board_domino_${placed.tile.left}_${placed.tile.right}',
                  ),
                  left: placed.displayLeft,
                  right: placed.displayRight,
                  horizontal: !isDouble,
                  scale: drawScale,
                  isSpinner: isSpinner,
                  skin: widget.profileService.profile.tileSkin,
                ),
              ),
            );
          }),
          (
            width: dropZoneW,
            widget: _buildChainEndDropZone(
              ChainEndSide.right,
              rightEnd,
              width: dropZoneW,
              height: (36.0 * (tileScale / 0.60)).clamp(30.0, 42.0),
            ),
          ),
        ];

        // Greedy width-safe serpentine packing so rows never overflow horizontally.
        final rows = <List<Widget>>[];
        var currentRow = <Widget>[];
        var currentW = 0.0;
        for (final item in entries) {
          final needed = currentRow.isEmpty
              ? item.width
              : currentW + itemGap + item.width;
          final hitWidthCap = currentRow.isNotEmpty && needed > availableW;
          final hitCountCap = currentRow.length >= maxItemsPerRow;
          if (hitWidthCap || hitCountCap) {
            rows.add(currentRow);
            currentRow = <Widget>[item.widget];
            currentW = item.width;
          } else {
            currentRow.add(item.widget);
            currentW = needed;
          }
        }
        if (currentRow.isNotEmpty) {
          rows.add(currentRow);
        }

        return Center(
          child: SingleChildScrollView(
            key: const ValueKey('snake_board_scroll'),
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(rows.length, (rowIndex) {
                final reversed = rowIndex.isOdd;
                final rowWidgets = reversed
                    ? rows[rowIndex].reversed.toList()
                    : rows[rowIndex];
                final hasNext = rowIndex < rows.length - 1;

                final spacedChildren = <Widget>[];
                for (var i = 0; i < rowWidgets.length; i++) {
                  if (i > 0) spacedChildren.add(const SizedBox(width: itemGap));
                  spacedChildren.add(rowWidgets[i]);
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: rows.length == 1
                          ? MainAxisAlignment.center
                          : (reversed
                                ? MainAxisAlignment.end
                                : MainAxisAlignment.start),
                      children: spacedChildren,
                    ),
                    if (hasNext)
                      Align(
                        alignment: reversed
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Container(
                          width: 3.5,
                          height: 14,
                          margin: EdgeInsets.only(
                            left: reversed ? 16 : 0,
                            right: reversed ? 0 : 16,
                            top: 2,
                            bottom: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tableTheme.rimColor.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: tableTheme.rimColor.withValues(
                                  alpha: 0.5,
                                ),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyBoardDropTarget() {
    final targeted = _activeFlight != null && !_activeFlight!.isBoneyardBack;
    return Center(
      child: DragTarget<DominoTile>(
        onWillAcceptWithDetails: (details) =>
            _isMyTurn && !_isRoundOver && !_isAnimatingMove,
        onAcceptWithDetails: (details) => _attemptPlaceTile(
          details.data,
          ChainEndSide.right,
          fromDragDrop: true,
        ),
        builder: (context, candidateData, _) {
          final isHovering = candidateData.isNotEmpty || targeted;
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 176, maxHeight: 86),
            child: AnimatedContainer(
              key: _emptyDropKey,
              duration: const Duration(milliseconds: 160),
              width: double.infinity,
              height: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 10),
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
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'DROP OR TAP\nFIRST TILE',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: VibeColors.electricCyan,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildChainEndDropZone(
    ChainEndSide side,
    int endValue, {
    double width = 44,
    double height = 50,
  }) {
    final label = side == ChainEndSide.left ? 'L' : 'R';
    final isTargeted = _activeFlight?.targetSide == side;
    return DragTarget<DominoTile>(
      key: side == ChainEndSide.left ? _leftDropKey : _rightDropKey,
      onWillAcceptWithDetails: (details) =>
          _isMyTurn &&
          !_isRoundOver &&
          !_isAnimatingMove &&
          details.data.matches(endValue),
      onAcceptWithDetails: (details) =>
          _attemptPlaceTile(details.data, side, fromDragDrop: true),
      builder: (context, candidateData, _) {
        final hovering = candidateData.isNotEmpty || isTargeted;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: width,
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: hovering
                ? VibeColors.acidLime.withValues(alpha: 0.28)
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
                        .withValues(alpha: 0.42),
                blurRadius: hovering ? 16 : 10,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$label:$endValue',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompactDropTarget(ChainEndSide side, int endValue) {
    final isLeft = side == ChainEndSide.left;
    final isTargeted = _activeFlight?.targetSide == side;
    return DragTarget<DominoTile>(
      onWillAcceptWithDetails: (details) =>
          _isMyTurn &&
          !_isRoundOver &&
          !_isAnimatingMove &&
          details.data.matches(endValue),
      onAcceptWithDetails: (details) =>
          _attemptPlaceTile(details.data, side, fromDragDrop: true),
      builder: (context, candidateData, _) {
        final hovering = candidateData.isNotEmpty || isTargeted;
        return Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: hovering
                ? VibeColors.acidLime.withValues(alpha: 0.26)
                : VibeColors.surfaceCard,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
              width: 2.0,
            ),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              isLeft ? '◀ LEFT ($endValue)' : 'RIGHT ($endValue) ▶',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
                color: hovering ? VibeColors.acidLime : VibeColors.electricCyan,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEndChoiceBar(DominoTile tile, int? leftEnd, int? rightEnd) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: BouncyCartoonButton(
              height: 38,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.electricCyan,
              enabled: !_isAnimatingMove,
              onPressed: () => _attemptPlaceTile(tile, ChainEndSide.left),
              child: Text(
                'SNAP LEFT (${leftEnd ?? '-'})',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: VibeColors.bgDeep,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: BouncyCartoonButton(
              height: 38,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.acidLime,
              enabled: !_isAnimatingMove,
              onPressed: () => _attemptPlaceTile(tile, ChainEndSide.right),
              child: Text(
                'SNAP RIGHT (${rightEnd ?? '-'})',
                style: const TextStyle(
                  fontSize: 11.5,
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

  Widget _buildHandDock(
    List<DominoTile> hand,
    bool canPlayAny,
    _SeatedPlayer? bottomPlayer,
  ) {
    final showDraw =
        _isMyTurn && !_isRoundOver && !canPlayAny && _boneyardCount > 0;
    final showPass =
        _isMyTurn && !_isRoundOver && !canPlayAny && _boneyardCount == 0;
    final showHint = !_isOnline && _isMyTurn && !_isRoundOver && canPlayAny;
    final showOneLeft = !_isRoundOver && hand.length == 1 && _isMyTurn;
    final showStreak = (bottomPlayer?.streak ?? 0) >= 3;
    final activeLabel = _isOnline
        ? (_isMyTurn ? 'YOUR TURN' : 'OPPONENT TURN')
        : (_isCurrentPlayerBot
              ? '${_engine!.currentPlayer.name.toUpperCase()} TURN'
              : "${_engine!.currentPlayer.name.toUpperCase()} (${bottomPlayer?.score ?? 0}p)");
    final reaction = _seatReactions[TableSeat.bottom];
    final displayHand = _sortedHand(hand);

    final dock = Container(
      key: const ValueKey('table_seat_bottom'),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(10, 6, 10, _isTurnHandVisible ? 8 : 6),
      decoration: BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(
            color: _isTurnHandVisible
                ? VibeColors.electricCyan
                : VibeColors.surfaceLight,
            width: VibeTheme.cartoonBorderWidth,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              KeyedSubtree(
                key: _seatAnchorKeys[TableSeat.bottom],
                child: NeonAvatarBadge(
                  avatar: PresetAvatars.byId(
                    bottomPlayer?.avatarId ??
                        widget.profileService.profile.avatarId,
                  ),
                  size: 28,
                  isActiveTurn: _isMyTurn,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        activeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                          color: _isMyTurn
                              ? VibeColors.electricCyan
                              : VibeColors.textMuted,
                        ),
                      ),
                    ),
                    if (showOneLeft) ...[
                      const SizedBox(width: 5),
                      _buildOneLeftPill(compact: true),
                    ],
                    if (showStreak) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: VibeColors.acidLime.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: VibeColors.acidLime,
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          '🔥x${bottomPlayer!.streak}',
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: VibeColors.acidLime,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                key: const ValueKey('taunt_strip_toggle'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _showTauntStrip = !_showTauntStrip);
                },
                child: Container(
                  height: 26,
                  width: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _showTauntStrip
                        ? VibeColors.hotMagenta.withValues(alpha: 0.25)
                        : VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _showTauntStrip
                          ? VibeColors.hotMagenta
                          : VibeColors.surfaceLight,
                      width: 1.8,
                    ),
                  ),
                  child: const Text('💬', style: TextStyle(fontSize: 12)),
                ),
              ),
              if (_isMyTurn && !_isRoundOver) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  key: const ValueKey('hand_tray_toggle'),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(
                      () => _manualTrayCollapsed = !_manualTrayCollapsed,
                    );
                    _syncTurnHandVisibility(
                      popActiveRack: !_manualTrayCollapsed,
                    );
                  },
                  child: Container(
                    height: 26,
                    width: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: VibeColors.bgDeep,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: VibeColors.electricCyan.withValues(alpha: 0.8),
                        width: 1.8,
                      ),
                    ),
                    child: Icon(
                      _manualTrayCollapsed
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: VibeColors.electricCyan,
                    ),
                  ),
                ),
              ],
              if (showHint && _isTurnHandVisible) ...[
                const SizedBox(width: 4),
                SizedBox(
                  height: 28,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    borderRadius: 9,
                    borderWidth: 2,
                    backgroundColor: VibeColors.surfaceLight,
                    borderColor: VibeColors.warmGold,
                    enabled: !_isAnimatingMove,
                    onPressed: _showHint,
                    child: const Text(
                      '💡 HINT',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.warmGold,
                      ),
                    ),
                  ),
                ),
              ],
              if (showDraw) ...[
                const SizedBox(width: 4),
                SizedBox(
                  height: 28,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    borderRadius: 9,
                    borderWidth: 2,
                    backgroundColor: VibeColors.warmGold,
                    enabled: !_isAnimatingMove,
                    onPressed: _handleDrawTile,
                    child: Text(
                      'DRAW ($_boneyardCount)',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.bgDeep,
                      ),
                    ),
                  ),
                ),
              ],
              if (showPass) ...[
                const SizedBox(width: 4),
                SizedBox(
                  height: 28,
                  child: BouncyCartoonButton(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    borderRadius: 9,
                    borderWidth: 2,
                    backgroundColor: VibeColors.hotMagenta,
                    enabled: !_isAnimatingMove,
                    onPressed: _handlePassTurn,
                    child: const Text(
                      'PASS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: VibeColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (_isTurnHandVisible && displayHand.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GestureDetector(
                    key: const ValueKey('hand_sort_button'),
                    onTap: _cycleHandSort,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: VibeColors.bgDeep,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: VibeColors.electricCyan.withValues(alpha: 0.7),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        _handSortLabel,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.3,
                          color: VibeColors.electricCyan,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          AnimatedBuilder(
            animation: _handTrayController,
            builder: (context, _) {
              final rawTray = _handTrayController.value;
              final factor = Curves.easeOutCubic.transform(rawTray);
              if (!_isTurnHandVisible && rawTray <= 0.01) {
                return Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    key: const Key('hidden_hand_pill'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: VibeColors.bgDeep.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: VibeColors.surfaceLight,
                        width: 1.5,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _isCurrentPlayerBot
                            ? '🤖 ${_engine!.currentPlayer.name.toUpperCase()} PLAYING • HAND HIDDEN'
                            : (_manualTrayCollapsed
                                  ? '🔼 TAP ARROW TO POP UP YOUR HAND (${hand.length})'
                                  : '🔒 HAND HIDDEN • POPS UP ON YOUR TURN'),
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                          color: VibeColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                );
              }
              return ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: factor.clamp(0.0, 1.0),
                  child: IgnorePointer(
                    ignoring: !_isTurnHandVisible,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SizedBox(
                        height: 102,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: displayHand.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final tile = displayHand[index];
                            final isPlayable = _legalSidesFor(tile).isNotEmpty;
                            final isSelected = _selectedTileForChoice == tile;
                            final isHinted = _hintedTile == tile;
                            final isGhostFlying = _flyingHandTile == tile;

                            return Builder(
                              builder: (tileCtx) {
                                final tileWidget = Opacity(
                                  opacity: isGhostFlying ? 0.15 : 1.0,
                                  child: GestureDetector(
                                    onTap:
                                        _isTurnHandVisible && !_isAnimatingMove
                                        ? () => _handleTileTap(
                                            tile,
                                            sourceTileContext: tileCtx,
                                          )
                                        : null,
                                    child: _DominoTileWidget(
                                      key: ValueKey(
                                        'hand_domino_${tile.left}_${tile.right}',
                                      ),
                                      left: tile.left,
                                      right: tile.right,
                                      horizontal: false,
                                      highlightColor: isSelected || isHinted
                                          ? VibeColors.warmGold
                                          : (isPlayable
                                                ? VibeColors.acidLime
                                                : null),
                                      dimmed: _isMyTurn && !isPlayable,
                                      skin: widget
                                          .profileService
                                          .profile
                                          .tileSkin,
                                    ),
                                  ),
                                );

                                final interactiveTile =
                                    (!_isTurnHandVisible ||
                                        !isPlayable ||
                                        _isAnimatingMove)
                                    ? tileWidget
                                    : Draggable<DominoTile>(
                                        data: tile,
                                        feedback: Material(
                                          color: Colors.transparent,
                                          child: Transform.scale(
                                            scale: 1.08,
                                            child: _DominoTileWidget(
                                              left: tile.left,
                                              right: tile.right,
                                              horizontal: false,
                                              highlightColor:
                                                  VibeColors.electricCyan,
                                              skin: widget
                                                  .profileService
                                                  .profile
                                                  .tileSkin,
                                            ),
                                          ),
                                        ),
                                        childWhenDragging: Opacity(
                                          opacity: 0.35,
                                          child: tileWidget,
                                        ),
                                        child: tileWidget,
                                      );

                                return AnimatedBuilder(
                                  animation: Listenable.merge([
                                    _dealController,
                                    _turnPopController,
                                  ]),
                                  child: interactiveTile,
                                  builder: (context, child) {
                                    final dealRaw = _dealController.value;
                                    final popRaw = _turnPopController.value;
                                    if (dealRaw >= 1.0 && popRaw >= 1.0) {
                                      return child!;
                                    }
                                    final combined = math.min(dealRaw, popRaw);
                                    final start = (index * 0.06).clamp(
                                      0.0,
                                      0.52,
                                    );
                                    final end = (start + 0.48).clamp(0.0, 1.0);
                                    final local =
                                        ((combined - start) / (end - start))
                                            .clamp(0.0, 1.0);
                                    final eased = Curves.easeOutBack.transform(
                                      local,
                                    );
                                    final fanTilt =
                                        (index -
                                            ((displayHand.length - 1) / 2.0)) *
                                        0.032 *
                                        (1.0 - local);
                                    return Opacity(
                                      opacity: local.clamp(0.0, 1.0),
                                      child: Transform.translate(
                                        offset: Offset(0, 28.0 * (1.0 - eased)),
                                        child: Transform.rotate(
                                          angle: fanTilt,
                                          child: Transform.scale(
                                            scale: 0.78 + 0.22 * eased,
                                            child: child,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        dock,
        if (reaction != null)
          Positioned(
            top: -18,
            left: 16,
            child: IgnorePointer(child: _buildAnimatedReactionChip(reaction)),
          ),
      ],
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
                    _syncTurnHandVisibility(popActiveRack: true);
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

/// Face-down miniature domino tile used on opponent seat racks and boneyard draws.
class _MiniDominoBackTile extends StatelessWidget {
  const _MiniDominoBackTile({
    super.key,
    required this.horizontal,
    required this.width,
    required this.height,
  });

  final bool horizontal;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: VibeColors.surfaceLight,
        borderRadius: BorderRadius.circular(3.5),
        border: Border.all(
          color: VibeColors.electricCyan.withValues(alpha: 0.7),
          width: 1.4,
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: horizontal ? 1.4 : width * 0.6,
        height: horizontal ? height * 0.6 : 1.4,
        color: VibeColors.electricCyan.withValues(alpha: 0.55),
      ),
    );
  }
}

/// 2D neon-cartoon Domino tile painter supporting vertical (hand) and horizontal
/// (chain) orientations with glowing borders for legal plays.
class _DominoTileWidget extends StatelessWidget {
  const _DominoTileWidget({
    super.key,
    required this.left,
    required this.right,
    required this.horizontal,
    this.scale = 1.0,
    this.highlightColor,
    this.dimmed = false,
    this.isSpinner = false,
    this.skin,
  });

  final int left;
  final int right;
  final bool horizontal;
  final double scale;
  final Color? highlightColor;
  final bool dimmed;
  final bool isSpinner;
  final DominoTileSkin? skin;

  @override
  Widget build(BuildContext context) {
    final activeSkin = skin ?? DominoTileSkins.all.first;
    final width = (horizontal ? 96.0 : 56.0) * scale;
    final height = (horizontal ? 52.0 : 98.0) * scale;
    final borderColor = isSpinner
        ? VibeColors.warmGold
        : (highlightColor ?? activeSkin.borderColor);
    final isDarkFace = activeSkin.faceColor.computeLuminance() < 0.3;

    final borderW = (isSpinner ? 3.2 : 3.0) * scale.clamp(0.56, 1.0);
    final dividerThick = 2.4 * scale.clamp(0.56, 1.0);

    final tile = Opacity(
      opacity: dimmed ? 0.56 : 1.0,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: activeSkin.faceColor,
          borderRadius: BorderRadius.circular(13 * scale),
          border: Border.all(color: borderColor, width: borderW),
          boxShadow: [
            BoxShadow(
              color: VibeColors.borderDark,
              offset: Offset(0, 4 * scale.clamp(0.55, 1.0)),
              blurRadius: 0,
            ),
            if (isSpinner) ...[
              BoxShadow(
                color: VibeColors.warmGold.withValues(alpha: 0.72),
                blurRadius: 16,
                spreadRadius: 1.5,
              ),
              BoxShadow(
                color: VibeColors.electricCyan.withValues(alpha: 0.48),
                blurRadius: 22,
                spreadRadius: 1,
              ),
            ] else if (highlightColor != null)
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
                    width: dividerThick,
                    margin: EdgeInsets.symmetric(vertical: 5.5 * scale),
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
                    height: dividerThick,
                    margin: EdgeInsets.symmetric(horizontal: 5.5 * scale),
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

    if (!isSpinner) return tile;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        tile,
        Positioned(
          top: -11 * scale.clamp(0.7, 1.0),
          child: Container(
            key: const ValueKey('spinner_crown_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: VibeColors.warmGold,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: VibeColors.borderDark, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: VibeColors.warmGold.withValues(alpha: 0.65),
                  blurRadius: 8,
                ),
              ],
            ),
            child: const Text(
              '👑',
              style: TextStyle(fontSize: 9.5, height: 1.0),
            ),
          ),
        ),
      ],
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
    final dotSize = 6.4 * scale;

    return Padding(
      padding: EdgeInsets.all(4.6 * scale),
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

/// Custom tabletop painter rendering an inlaid neon stitch rim, glowing corner
/// rivets, subtle diamond felt weave, and a center domino medallion watermark.
class _TableArenaFeltPainter extends CustomPainter {
  const _TableArenaFeltPainter({
    required this.rimColor,
    required this.accentColor,
  });

  final Color rimColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Subtle diamond felt weave.
    final weavePaint = Paint()
      ..color = rimColor.withValues(alpha: 0.055)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    const step = 30.0;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        weavePaint,
      );
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        weavePaint,
      );
    }

    // Center domino medallion watermark.
    final center = Offset(size.width / 2, size.height / 2);
    final medallionR = math.min(size.width, size.height) * 0.24;
    if (medallionR > 22) {
      final circlePaint = Paint()
        ..color = accentColor.withValues(alpha: 0.07)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(center, medallionR, circlePaint);
      canvas.drawCircle(center, medallionR * 0.72, circlePaint);

      final rectW = medallionR * 0.62;
      final rectH = medallionR * 1.02;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: rectW, height: rectH),
        Radius.circular(medallionR * 0.14),
      );
      canvas.drawRRect(rrect, circlePaint);
      canvas.drawLine(
        Offset(center.dx - rectW * 0.36, center.dy),
        Offset(center.dx + rectW * 0.36, center.dy),
        circlePaint,
      );
    }

    // Inlaid neon stitched border 8px inside the felt edge.
    const inset = 8.0;
    final innerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        inset,
        inset,
        math.max(0, size.width - inset * 2),
        math.max(0, size.height - inset * 2),
      ),
      const Radius.circular(15),
    );
    final stitchPaint = Paint()
      ..color = rimColor.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(innerRect, stitchPaint);

    // 4 glowing corner rivets.
    const rivetInset = 15.0;
    final corners = [
      const Offset(rivetInset, rivetInset),
      Offset(size.width - rivetInset, rivetInset),
      Offset(rivetInset, size.height - rivetInset),
      Offset(size.width - rivetInset, size.height - rivetInset),
    ];
    final rivetGlow = Paint()
      ..color = accentColor.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;
    final rivetCore = Paint()
      ..color = rimColor.withValues(alpha: 0.78)
      ..style = PaintingStyle.fill;
    for (final c in corners) {
      canvas.drawCircle(c, 5.2, rivetGlow);
      canvas.drawCircle(c, 2.3, rivetCore);
    }
  }

  @override
  bool shouldRepaint(covariant _TableArenaFeltPainter oldDelegate) {
    return oldDelegate.rimColor != rimColor ||
        oldDelegate.accentColor != accentColor;
  }
}
