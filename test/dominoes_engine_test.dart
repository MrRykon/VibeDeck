import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_deck/games/dominoes_game.dart';

void main() {
  List<DominoPlayer> makePlayers(int count) {
    return List.generate(
      count,
      (i) => DominoPlayer(
        id: 'p$i',
        name: 'Player ${i + 1}',
        avatarId: 'cyber_fox',
      ),
    );
  }

  group('DominoesEngine (Double-Six)', () {
    test('generates all 28 unique tiles summing to 168 pips', () {
      final set = DominoesEngine.generateDoubleSixSet();
      expect(set.length, 28);
      expect(set.toSet().length, 28);
      final totalPips = set.fold(0, (sum, tile) => sum + tile.pipSum);
      expect(totalPips, 168);
    });

    test(
      'deals expected hand sizes and boneyard counts for 2, 3, and 4 players',
      () {
        final two = DominoesEngine(
          players: makePlayers(2),
          random: math.Random(1),
        );
        expect(two.players.every((p) => p.hand.length == 7), isTrue);
        expect(two.boneyard.length, 14);

        final three = DominoesEngine(
          players: makePlayers(3),
          random: math.Random(2),
        );
        expect(three.players.every((p) => p.hand.length == 5), isTrue);
        expect(three.boneyard.length, 13);

        final four = DominoesEngine(
          players: makePlayers(4),
          random: math.Random(3),
        );
        expect(four.players.every((p) => p.hand.length == 5), isTrue);
        expect(four.boneyard.length, 8);
      },
    );

    test(
      'matches left/right ends and flips PlacedDomino orientation accurately',
      () {
        final players = makePlayers(2);
        final engine = DominoesEngine(
          players: players,
          random: math.Random(10),
        );

        // Force deterministic hands for orientation verification.
        players[0].hand
          ..clear()
          ..addAll([const DominoTile(2, 5), const DominoTile(1, 2)]);
        players[1].hand
          ..clear()
          ..addAll([const DominoTile(5, 6), const DominoTile(0, 3)]);
        engine.boneyard.clear();
        engine.currentPlayerIndex = 0;

        // First tile [2|5].
        expect(
          engine.placeTile(0, const DominoTile(2, 5), ChainEndSide.right),
          isTrue,
        );
        expect(engine.leftEnd, 2);
        expect(engine.rightEnd, 5);

        // Player 1 plays [5|6] on right -> display [5|6], right end becomes 6.
        expect(
          engine.placeTile(1, const DominoTile(5, 6), ChainEndSide.right),
          isTrue,
        );
        expect(engine.leftEnd, 2);
        expect(engine.rightEnd, 6);
        expect(engine.boardChain.last.displayLeft, 5);
        expect(engine.boardChain.last.displayRight, 6);

        // Player 0 plays [1|2] on left -> display [1|2], left end becomes 1 and empties hand!
        expect(
          engine.placeTile(0, const DominoTile(1, 2), ChainEndSide.left),
          isTrue,
        );
        expect(engine.boardChain.first.displayLeft, 1);
        expect(engine.boardChain.first.displayRight, 2);
        expect(engine.isRoundOver, isTrue);
        expect(engine.winnerIndex, 0);
        expect(engine.winReason, DominoWinReason.emptyHand);
        // Opponent holds [0|3] -> 3 pips, minimum award is 5.
        expect(engine.lastRoundPoints, 5);
        expect(players[0].score, 5);
      },
    );

    test('allows drawing from boneyard and blocks passing while boneyard has tiles', () {
      final players = makePlayers(2);
      final engine = DominoesEngine(players: players, random: math.Random(5));
      engine.currentPlayerIndex = 0;
      engine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(6, 6),
          displayLeft: 6,
          displayRight: 6,
          placedBy: 'seed',
        ),
      );
      engine.leftEnd = 6;
      engine.rightEnd = 6;
      players[0].hand
        ..clear()
        ..add(const DominoTile(1, 2));
      engine.boneyard
        ..clear()
        ..add(const DominoTile(3, 6));

      expect(engine.passTurn(0), isFalse);
      final drawn = engine.drawFromBoneyard(0);
      expect(drawn, const DominoTile(3, 6));
      expect(engine.boneyard, isEmpty);
      expect(engine.playerHasPlayableTile(0), isTrue);
    });

    test('resolves blocked board in favor of lowest remaining pip count', () {
      final players = makePlayers(2);
      final engine = DominoesEngine(players: players, random: math.Random(9));
      engine.currentPlayerIndex = 0;
      engine.boneyard.clear();
      engine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(6, 6),
          displayLeft: 6,
          displayRight: 6,
          placedBy: 'seed',
        ),
      );
      engine.leftEnd = 6;
      engine.rightEnd = 6;

      // Neither player holds a 6.
      players[0].hand
        ..clear()
        ..addAll([const DominoTile(4, 5)]); // 9 pips
      players[1].hand
        ..clear()
        ..addAll([const DominoTile(1, 1)]); // 2 pips -> winner!

      expect(engine.passTurn(0), isTrue);
      expect(engine.currentPlayerIndex, 1);
      expect(engine.passTurn(1), isTrue);
      expect(engine.isRoundOver, isTrue);
      expect(engine.winReason, DominoWinReason.blockedBoard);
      expect(engine.winnerIndex, 1);
      expect(engine.lastRoundPoints, 9);
      expect(players[1].score, 9);
    });

    test('awards All-Fives bonus when open ends sum to a multiple of 5', () {
      final players = makePlayers(2);
      final engine = DominoesEngine(
        players: players,
        random: math.Random(11),
        allFivesEnabled: true,
      );
      engine.currentPlayerIndex = 0;
      engine.boneyard.clear();
      players[0].hand
        ..clear()
        ..addAll([const DominoTile(5, 5), const DominoTile(1, 2)]);
      players[1].hand
        ..clear()
        ..addAll([const DominoTile(5, 0), const DominoTile(3, 4)]);

      // First tile [5|5] (double-5 counts as 10 pips).
      expect(
        engine.placeTile(0, const DominoTile(5, 5), ChainEndSide.right),
        isTrue,
      );
      expect(engine.computeAllFivesPoints(), 10);
      expect(engine.lastAllFivesBonus, 10);
      expect(players[0].score, 10);

      // Next tile [5|0] leaves leftEnd=5 and rightEnd=0 -> sum 5.
      expect(
        engine.placeTile(1, const DominoTile(5, 0), ChainEndSide.right),
        isTrue,
      );
      expect(engine.lastAllFivesBonus, 5);
      expect(players[1].score, 5);
    });

    test('Tactical Pro bot prefers a move that scores an All-Fives bonus', () {
      final players = [
        DominoPlayer(
          id: 'bot',
          name: 'VoltBot',
          avatarId: 'vibe_bot',
          isBot: true,
          botDifficulty: BotDifficulty.tacticalPro,
        ),
        DominoPlayer(id: 'human', name: 'Alex', avatarId: 'cyber_fox'),
      ];
      final engine = DominoesEngine(
        players: players,
        random: math.Random(12),
        allFivesEnabled: true,
      );
      engine.currentPlayerIndex = 0;
      engine.boneyard.clear();
      engine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(2, 6),
          displayLeft: 2,
          displayRight: 6,
          placedBy: 'seed',
        ),
      );
      engine.leftEnd = 2;
      engine.rightEnd = 6;

      // [6|3] -> ends (2, 3) sum=5 (bonus 5!). [2|4] -> ends (4, 6) sum=10 (bonus 10!).
      // [6|1] -> ends (2, 1) sum=3 (bonus 0).
      players[0].hand
        ..clear()
        ..addAll([
          const DominoTile(6, 1),
          const DominoTile(6, 3),
          const DominoTile(2, 4),
        ]);

      final chosen = engine.pickBotMove(
        0,
        difficulty: BotDifficulty.tacticalPro,
      );
      expect(chosen, isNotNull);
      expect(chosen!.tile, const DominoTile(2, 4));
      expect(chosen.side, ChainEndSide.left);
    });

    test(
      'maps 2, 3, and 4 players to expected tabletop sides (1 per side for 4)',
      () {
        expect(seatsForPlayerCount(2), const [TableSeat.bottom, TableSeat.top]);
        expect(seatsForPlayerCount(3), const [
          TableSeat.bottom,
          TableSeat.left,
          TableSeat.right,
        ]);
        expect(seatsForPlayerCount(4), const [
          TableSeat.bottom,
          TableSeat.left,
          TableSeat.top,
          TableSeat.right,
        ]);
      },
    );

    test(
      'orientTileForChain and previewOrientedTile match placeTile output',
      () {
        final players = makePlayers(2);
        final engine = DominoesEngine(
          players: players,
          random: math.Random(21),
        );
        engine.currentPlayerIndex = 0;
        engine.boneyard.clear();
        players[0].hand
          ..clear()
          ..addAll([const DominoTile(2, 5), const DominoTile(0, 1)]);
        players[1].hand
          ..clear()
          ..addAll([const DominoTile(5, 6), const DominoTile(1, 3)]);

        expect(
          engine.placeTile(0, const DominoTile(2, 5), ChainEndSide.right),
          isTrue,
        );

        final preview = engine.previewOrientedTile(
          const DominoTile(5, 6),
          ChainEndSide.right,
        );
        expect(preview, (displayLeft: 5, displayRight: 6));
        expect(
          engine.placeTile(1, const DominoTile(5, 6), ChainEndSide.right),
          isTrue,
        );
        expect(engine.boardChain.last.displayLeft, preview.displayLeft);
        expect(engine.boardChain.last.displayRight, preview.displayRight);

        final leftPreview = DominoesEngine.orientTileForChain(
          tile: const DominoTile(2, 4),
          side: ChainEndSide.left,
          chainIsEmpty: false,
          leftEnd: 2,
          rightEnd: 6,
        );
        expect(leftPreview, (displayLeft: 4, displayRight: 2));
      },
    );

    test(
      'supports 4-player 2v2 Team Partners scoring only opponent team pips',
      () {
        final players = makePlayers(4);
        final engine = DominoesEngine(
          players: players,
          random: math.Random(30),
          teamModeEnabled: true,
          allFivesEnabled: true,
        );
        expect(engine.isTeamMatch, isTrue);
        engine.currentPlayerIndex = 0;
        engine.boneyard.clear();

        players[0].hand
          ..clear()
          ..add(
            const DominoTile(5, 5),
          ); // Empties hand -> +10 All-Fives + opponent team pips!
        players[1].hand
          ..clear()
          ..add(const DominoTile(3, 4)); // Team 1: 7 pips
        players[2].hand
          ..clear()
          ..add(
            const DominoTile(6, 6),
          ); // Team 0 partner: 12 pips (must NOT count!)
        players[3].hand
          ..clear()
          ..add(const DominoTile(1, 2)); // Team 1: 3 pips

        expect(
          engine.placeTile(0, const DominoTile(5, 5), ChainEndSide.right),
          isTrue,
        );
        expect(engine.isRoundOver, isTrue);
        // Team 1 has 7 + 3 = 10 pips; Team 0 also got +10 All-Fives = 20 total.
        expect(engine.lastRoundPoints, 10);
        expect(engine.teamScores[0], 20);
        expect(engine.teamScores[1], 0);
        expect(players[0].score, 20);
      },
    );

    test('tracks multi-round Race-to-Target match over and resetMatch()', () {
      final players = makePlayers(2);
      final engine = DominoesEngine(
        players: players,
        random: math.Random(40),
        targetScore: 50,
      );
      engine.currentPlayerIndex = 0;
      engine.boneyard.clear();
      players[0].hand
        ..clear()
        ..add(const DominoTile(1, 1));
      players[1].hand
        ..clear()
        ..add(const DominoTile(6, 6)); // 12 pips

      engine.placeTile(0, const DominoTile(1, 1), ChainEndSide.right);
      expect(engine.isRoundOver, isTrue);
      expect(engine.isMatchOver, isFalse);

      engine.startRound();
      engine.currentPlayerIndex = 0;
      engine.boneyard.clear();
      players[0].score = 40;
      players[0].hand
        ..clear()
        ..add(const DominoTile(2, 2));
      players[1].hand
        ..clear()
        ..add(const DominoTile(6, 6)); // +12 -> 52 >= 50!
      engine.placeTile(0, const DominoTile(2, 2), ChainEndSide.right);
      expect(engine.isMatchOver, isTrue);

      engine.resetMatch();
      expect(engine.roundNumber, 1);
      expect(engine.players.every((p) => p.score == 0), isTrue);
      expect(engine.isMatchOver, isFalse);
    });

    test('recommendMove and playedSuitCounts evaluate board accurately', () {
      final players = makePlayers(2);
      final engine = DominoesEngine(
        players: players,
        random: math.Random(50),
        allFivesEnabled: true,
      );
      engine.currentPlayerIndex = 0;
      engine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(2, 6),
          displayLeft: 2,
          displayRight: 6,
          placedBy: 'seed',
        ),
      );
      engine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(6, 6),
          displayLeft: 6,
          displayRight: 6,
          placedBy: 'seed',
        ),
      );
      engine.leftEnd = 2;
      engine.rightEnd = 6;
      players[0].hand
        ..clear()
        ..addAll([const DominoTile(2, 4), const DominoTile(6, 1)]);

      final rec = engine.recommendMove(0);
      expect(rec, isNotNull);
      expect(rec!.tile, const DominoTile(2, 4));
      expect(rec.reason, contains('All-Fives'));

      final counts = DominoesEngine.playedSuitCounts(engine.boardChain);
      expect(counts[2], 1);
      expect(counts[6], 2);
      expect(counts[0], 0);
    });
  });
}
