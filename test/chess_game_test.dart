import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_deck/games/charades_game.dart';
import 'package:vibe_deck/games/chess_game.dart';
import 'package:vibe_deck/games/never_have_i_ever_game.dart';
import 'package:vibe_deck/games/trivia_game.dart';
import 'package:vibe_deck/screens/home_hub_screen.dart';
import 'package:vibe_deck/screens/profile_stats_screen.dart';
import 'package:vibe_deck/services/deck_manager_service.dart';
import 'package:vibe_deck/services/device_vault_service.dart';
import 'package:vibe_deck/services/firebase_party_service.dart';
import 'package:vibe_deck/services/profile_storage_service.dart';
import 'package:vibe_deck/widgets/ad_banner_slot.dart';

void main() {
  Future<
    ({
      SharedPreferences prefs,
      ProfileStorageService profileService,
      DeckManagerService deckManager,
    })
  >
  buildServices() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final deviceVault = DeviceVaultService(InMemoryDeviceVaultBackend());
    final profileService = ProfileStorageService(
      prefs,
      deviceVault: deviceVault,
    );
    final deckManager = DeckManagerService(
      prefs,
      builtInDecks: [
        ...CharadesGame.builtInDecks,
        ...NeverHaveIEverGame.builtInDecks,
        ...TriviaGame.builtInDecks,
      ],
    );
    return (
      prefs: prefs,
      profileService: profileService,
      deckManager: deckManager,
    );
  }

  bool playAlgebraic(
    ChessEngine engine,
    String from,
    String to, {
    ChessPieceType? promotion,
  }) {
    final fromSq = ChessEngine.fromAlgebraic(from);
    final toSq = ChessEngine.fromAlgebraic(to);
    final move = ChessMove(from: fromSq, to: toSq, promotion: promotion);
    return engine.makeMove(move);
  }

  group('ChessEngine core rules', () {
    test('starting position has 20 legal moves', () {
      final engine = ChessEngine();
      expect(engine.legalMoves().length, 20);
      expect(engine.sideToMove, ChessColor.white);
      expect(engine.status, ChessGameStatus.playing);
    });

    test('Fool\'s Mate and Scholar\'s Mate yield checkmate with SAN #', () {
      final fools = ChessEngine();
      expect(playAlgebraic(fools, 'f2', 'f3'), isTrue);
      expect(playAlgebraic(fools, 'e7', 'e5'), isTrue);
      expect(playAlgebraic(fools, 'g2', 'g4'), isTrue);
      expect(playAlgebraic(fools, 'd8', 'h4'), isTrue);
      expect(fools.status, ChessGameStatus.checkmate);
      expect(fools.winner, ChessColor.black);
      expect(fools.moveHistory.last.san, 'Qh4#');

      final scholars = ChessEngine();
      expect(playAlgebraic(scholars, 'e2', 'e4'), isTrue);
      expect(playAlgebraic(scholars, 'e7', 'e5'), isTrue);
      expect(playAlgebraic(scholars, 'f1', 'c4'), isTrue);
      expect(playAlgebraic(scholars, 'b8', 'c6'), isTrue);
      expect(playAlgebraic(scholars, 'd1', 'h5'), isTrue);
      expect(playAlgebraic(scholars, 'g8', 'f6'), isTrue);
      expect(playAlgebraic(scholars, 'h5', 'f7'), isTrue);
      expect(scholars.status, ChessGameStatus.checkmate);
      expect(scholars.winner, ChessColor.white);
      expect(scholars.moveHistory.last.san, 'Qxf7#');
    });

    test('detects stalemate accurately', () {
      final engine = ChessEngine(fen: '7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
      expect(engine.legalMoves(), isEmpty);
      expect(engine.isInCheck(ChessColor.black), isFalse);
      engine.loadFen('7k/8/6K1/8/8/8/5Q2/8 w - - 0 1');
      expect(playAlgebraic(engine, 'f2', 'f7'), isTrue);
      expect(engine.status, ChessGameStatus.stalemate);
      expect(engine.winner, isNull);
    });

    test(
      'castling works legally, blocks through check, and revokes properly',
      () {
        final castleOk = ChessEngine(
          fen: 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1',
        );
        expect(playAlgebraic(castleOk, 'e1', 'g1'), isTrue);
        expect(castleOk.moveHistory.last.san, 'O-O');
        expect(
          castleOk.board[ChessEngine.fromAlgebraic('g1')]?.type,
          ChessPieceType.king,
        );
        expect(
          castleOk.board[ChessEngine.fromAlgebraic('f1')]?.type,
          ChessPieceType.rook,
        );
        expect(playAlgebraic(castleOk, 'e8', 'c8'), isTrue);
        expect(castleOk.moveHistory.last.san, 'O-O-O');
        expect(
          castleOk.board[ChessEngine.fromAlgebraic('c8')]?.type,
          ChessPieceType.king,
        );
        expect(
          castleOk.board[ChessEngine.fromAlgebraic('d8')]?.type,
          ChessPieceType.rook,
        );

        // Blocked through check on f1.
        final throughCheck = ChessEngine(fen: '5r2/8/8/8/8/8/8/4K2R w K - 0 1');
        expect(playAlgebraic(throughCheck, 'e1', 'g1'), isFalse);

        // Blocked while currently in check.
        final inCheck = ChessEngine(fen: '4r3/8/8/8/8/8/8/4K2R w K - 0 1');
        expect(playAlgebraic(inCheck, 'e1', 'g1'), isFalse);

        // Revoked after king moves and returns.
        final kingMoved = ChessEngine(fen: '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1');
        expect(playAlgebraic(kingMoved, 'e1', 'e2'), isTrue);
        expect(playAlgebraic(kingMoved, 'e8', 'e7'), isTrue);
        expect(playAlgebraic(kingMoved, 'e2', 'e1'), isTrue);
        expect(playAlgebraic(kingMoved, 'e7', 'e8'), isTrue);
        expect(kingMoved.whiteCastleK, isFalse);
        expect(kingMoved.whiteCastleQ, isFalse);
        expect(playAlgebraic(kingMoved, 'e1', 'g1'), isFalse);

        // Revoked when corner rook is captured.
        final rookCaptured = ChessEngine(
          fen: '4k2r/8/8/8/8/8/8/4K2R w Kk - 0 1',
        );
        expect(playAlgebraic(rookCaptured, 'h1', 'h8'), isTrue);
        expect(rookCaptured.blackCastleK, isFalse);
        expect(rookCaptured.whiteCastleK, isFalse);
      },
    );

    test('en passant works legally and rejects horizontal pin exposure', () {
      final ep = ChessEngine();
      expect(playAlgebraic(ep, 'e2', 'e4'), isTrue);
      expect(playAlgebraic(ep, 'a7', 'a6'), isTrue);
      expect(playAlgebraic(ep, 'e4', 'e5'), isTrue);
      expect(playAlgebraic(ep, 'd7', 'd5'), isTrue);
      expect(ep.enPassantSquare, ChessEngine.fromAlgebraic('d6'));
      expect(playAlgebraic(ep, 'e5', 'd6'), isTrue);
      expect(ep.board[ChessEngine.fromAlgebraic('d5')], isNull);
      expect(
        ep.board[ChessEngine.fromAlgebraic('d6')]?.color,
        ChessColor.white,
      );
      expect(ep.moveHistory.last.san, 'exd6');

      // Horizontal pin: rook on a5, white pawn e5, black pawn d5, white king h5.
      final pinned = ChessEngine(fen: '4k3/8/8/r2pP2K/8/8/8/8 w - d6 0 1');
      expect(playAlgebraic(pinned, 'e5', 'd6'), isFalse);
    });

    test('pawn promotion (Q & N) and full undo restoration', () {
      final promo = ChessEngine(fen: '6k1/4P3/8/8/8/8/8/6K1 w - - 0 1');
      expect(
        playAlgebraic(promo, 'e7', 'e8', promotion: ChessPieceType.queen),
        isTrue,
      );
      expect(
        promo.board[ChessEngine.fromAlgebraic('e8')]?.type,
        ChessPieceType.queen,
      );
      expect(promo.moveHistory.last.san, 'e8=Q+');

      expect(promo.undoMove(), isTrue);
      expect(promo.board[ChessEngine.fromAlgebraic('e8')], isNull);
      expect(
        promo.board[ChessEngine.fromAlgebraic('e7')]?.type,
        ChessPieceType.pawn,
      );
      expect(promo.sideToMove, ChessColor.white);

      expect(
        playAlgebraic(promo, 'e7', 'e8', promotion: ChessPieceType.knight),
        isTrue,
      );
      expect(
        promo.board[ChessEngine.fromAlgebraic('e8')]?.type,
        ChessPieceType.knight,
      );
      expect(promo.moveHistory.last.san, 'e8=N');
    });

    test('insufficient material and threefold repetition draw detection', () {
      // K+R vs K stays playing.
      final kbVsK = ChessEngine(fen: '4k3/7r/8/8/8/8/8/4K2R w - - 0 1');
      expect(playAlgebraic(kbVsK, 'h1', 'h7'), isTrue);
      expect(kbVsK.status, ChessGameStatus.playing);

      // Capturing last pawn leaves K+B vs K -> insufficient material draw.
      final kbDraw = ChessEngine(fen: '4k3/8/8/8/8/8/4p3/3BK3 w - - 0 1');
      expect(playAlgebraic(kbDraw, 'd1', 'e2'), isTrue);
      expect(kbDraw.status, ChessGameStatus.insufficientMaterial);
      expect(kbDraw.winner, isNull);

      // Same-color bishops draw vs opposite-color bishops stay playing.
      final sameBishop = ChessEngine(fen: '2b1k3/8/8/8/8/8/4p3/3BK3 w - - 0 1');
      // d1 is light (7+3=10 even), c8 is light (0+2=2 even).
      expect(playAlgebraic(sameBishop, 'd1', 'e2'), isTrue);
      expect(sameBishop.status, ChessGameStatus.insufficientMaterial);

      final oppBishop = ChessEngine(fen: '3bk3/8/8/8/8/8/4p3/3BK3 w - - 0 1');
      // d8 is dark (0+3=3 odd), e2 is light (6+4=10 even).
      expect(playAlgebraic(oppBishop, 'd1', 'e2'), isTrue);
      expect(oppBishop.status, ChessGameStatus.playing);

      // Threefold repetition with knights returning.
      final rep = ChessEngine();
      for (var i = 0; i < 2; i++) {
        expect(playAlgebraic(rep, 'g1', 'f3'), isTrue);
        expect(playAlgebraic(rep, 'g8', 'f6'), isTrue);
        expect(playAlgebraic(rep, 'f3', 'g1'), isTrue);
        expect(playAlgebraic(rep, 'f6', 'g8'), isTrue);
      }
      expect(rep.status, ChessGameStatus.threefoldRepetition);
      expect(rep.winner, isNull);
    });

    test('timeout flags win when opponent can mate, draws otherwise', () {
      final winFlag = ChessEngine(fen: '4k3/8/8/8/8/8/8/4K2Q w - - 0 1');
      winFlag.flagTimeout(ChessColor.black);
      expect(winFlag.status, ChessGameStatus.timeout);
      expect(winFlag.winner, ChessColor.white);

      final drawFlag = ChessEngine(fen: '4k3/8/8/8/8/8/8/4K2N w - - 0 1');
      drawFlag.flagTimeout(ChessColor.black);
      expect(drawFlag.status, ChessGameStatus.insufficientMaterial);
      expect(drawFlag.winner, isNull);
    });
  });

  group('ChessAi, ChessTacticsPuzzles, and ChessLevelProgress', () {
    test('all 7 AI levels pick legal moves including Apex Overlord', () {
      expect(ChessLevels.all.length, 7);
      expect(ChessLevels.byNumber(7).name, 'Apex Overlord');
      final engine = ChessEngine();
      for (final level in ChessLevels.all) {
        final move = ChessAi.pickBestMove(
          engine,
          level,
          random: math.Random(42),
        );
        expect(move, isNotNull, reason: 'Level ${level.number} returned null');
        expect(
          engine.legalMoves().any(
            (m) => m.from == move!.from && m.to == move.to,
          ),
          isTrue,
        );
      }
    });

    test('Level 3–7 immediately spot Mate-in-1', () {
      final matePos = ChessEngine(fen: '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1');
      for (final level in ChessLevels.all.where((l) => l.number >= 3)) {
        final move = ChessAi.pickBestMove(
          matePos,
          level,
          random: math.Random(7),
        );
        expect(move, isNotNull);
        final testEngine = matePos.clone();
        expect(testEngine.makeMove(move!), isTrue);
        expect(
          testEngine.status,
          ChessGameStatus.checkmate,
          reason: 'Level ${level.number} missed Ra8#',
        );
      }
    });

    test('Level 7 quiescence avoids hanging Queen for a defended pawn', () {
      // Black queen on d5 can grab White pawn on b3, but a2 pawn defends b3.
      final trapPos = ChessEngine(fen: '4k3/8/8/3q4/8/1P6/P7/4K2R b - - 0 1');
      final sw = Stopwatch()..start();
      final move = ChessAi.pickBestMove(
        trapPos,
        ChessLevels.byNumber(7),
        random: math.Random(1),
      );
      sw.stop();
      expect(move, isNotNull);
      final targetAlg = ChessEngine.algebraic(move!.to);
      expect(
        targetAlg,
        isNot('b3'),
        reason: 'Apex Overlord blundered Qxb3 axb3!',
      );
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });

    test('King of the Hill declares hillConquered on center hill entry', () {
      final koth = ChessEngine(
        fen: '7k/8/8/8/8/4K3/8/8 w - - 0 1',
        variant: ChessVariant.kingOfTheHill,
      );
      expect(playAlgebraic(koth, 'e3', 'e4'), isTrue);
      expect(koth.status, ChessGameStatus.hillConquered);
      expect(koth.winner, ChessColor.white);
      expect(koth.moveHistory.isNotEmpty, isTrue);
    });

    test('Freestyle generates valid mirrored army with opposite-color bishops and 20 moves', () {
      for (var seed = 0; seed < 12; seed++) {
        final fen = ChessEngine.generateFreestyleFen(math.Random(seed));
        final whiteBack = fen.split(' ').first.split('/').last;
        expect(whiteBack.length, 8);
        expect(whiteBack, isNot('RNBQKBNR'));
        expect(whiteBack[0], 'R');
        expect(whiteBack[4], 'K');
        expect(whiteBack[7], 'R');
        final bishopIdx = [
          for (var i = 0; i < 8; i++)
            if (whiteBack[i] == 'B') i,
        ];
        expect(bishopIdx.length, 2);
        expect(bishopIdx[0].isEven != bishopIdx[1].isEven, isTrue);

        final engine = ChessEngine(fen: fen, variant: ChessVariant.freestyle);
        expect(engine.legalMoves().length, 20);
      }
    });

    test('Opening detector identifies classic openings and variants', () {
      final sicilian = ChessEngine();
      playAlgebraic(sicilian, 'e2', 'e4');
      playAlgebraic(sicilian, 'c7', 'c5');
      expect(sicilian.detectOpeningOrPhase(), 'Sicilian Defense');

      final koth = ChessEngine(variant: ChessVariant.kingOfTheHill);
      expect(koth.detectOpeningOrPhase(), contains('King of the Hill'));

      final freestyle = ChessEngine(variant: ChessVariant.freestyle);
      expect(freestyle.detectOpeningOrPhase(), contains('Freestyle'));
    });

    test('all 6 tactics puzzles solve cleanly with Mate-in-1', () {
      expect(ChessTacticsPuzzles.all.length, 6);
      for (final puzzle in ChessTacticsPuzzles.all) {
        final engine = ChessEngine(fen: puzzle.fen);
        final mates = engine.legalMoves().where((move) {
          final copy = engine.clone();
          return copy.makeMove(move) &&
              copy.status == ChessGameStatus.checkmate;
        }).toList();
        expect(
          mates,
          isNotEmpty,
          reason: 'Puzzle ${puzzle.id} has no Mate-in-1 move',
        );
      }
    });

    test('ChessLevelProgress persists max stars and solved puzzles', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await ChessLevelProgress.recordLevelWin(1, 3, preferences: prefs);
      await ChessLevelProgress.recordLevelWin(1, 1, preferences: prefs);
      await ChessLevelProgress.recordLevelWin(7, 2, preferences: prefs);
      await ChessLevelProgress.recordPuzzleSolved(
        'p1_back_rank',
        preferences: prefs,
      );

      final loaded = await ChessLevelProgress.load(prefs);
      expect(loaded.levelStars[1], 3);
      expect(loaded.levelStars[7], 2);
      expect(loaded.solvedPuzzles, contains('p1_back_rank'));
    });
  });

  group('Chess UI & multi-viewport widget tests', () {
    testWidgets(
      'Home Hub opens ChessModeSelectorScreen with 7 levels & variants and launches board without Banner Ad',
      (tester) async {
        final services = await buildServices();

        await tester.pumpWidget(
          MaterialApp(
            home: HomeHubScreen(
              profileService: services.profileService,
              deckManager: services.deckManager,
              partyService: FirebasePartyService.instance,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chess'), findsOneWidget);
        await tester.tap(find.text('Chess'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('chess_variant_classic')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('chess_variant_kingOfTheHill')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('chess_variant_freestyle')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('chess_level_1')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('chess_timer_untimed')),
          findsOneWidget,
        );

        final selectorScrollable = find
            .descendant(
              of: find.byType(ChessModeSelectorScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        final lvl7 = find.byKey(const ValueKey('chess_level_7'));
        await tester.scrollUntilVisible(
          lvl7,
          250,
          scrollable: selectorScrollable,
        );
        expect(lvl7, findsOneWidget);

        final pnpBtn = find.byKey(const ValueKey('chess_start_pnp_button'));
        await tester.scrollUntilVisible(
          pnpBtn,
          300,
          scrollable: selectorScrollable,
        );
        await tester.ensureVisible(pnpBtn);
        await tester.pumpAndSettle();
        await tester.tap(pnpBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('chess_sq_e2')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('chess_board_surface')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('chess_opening_badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('chess_threat_toggle')),
          findsOneWidget,
        );
        expect(find.byType(AdBannerSlot), findsNothing);
      },
    );

    testWidgets(
      'Unified pointer supports wobbly tap, instant commit, smooth drag, King-onto-Rook castling & Threat Radar',
      (tester) async {
        final services = await buildServices();

        await tester.pumpWidget(
          MaterialApp(
            home: ChessBoardScreen.passAndPlay(
              profileService: services.profileService,
              whiteName: 'Alice',
              blackName: 'Bob',
              timeControl: ChessTimeControls.untimed,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Wobbly tap on e2 (10px thumb jitter inside square) keeps e2 selected!
        final e2Center = tester.getCenter(
          find.byKey(const ValueKey('chess_sq_e2')),
        );
        final gesture = await tester.startGesture(e2Center);
        await tester.pump();
        await gesture.moveBy(const Offset(10, 4));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        // Single pointer-down on e4 immediately commits e2->e4.
        await tester.tap(find.byKey(const ValueKey('chess_sq_e4')));
        await tester.pumpAndSettle();
        expect(find.text("King's Pawn"), findsOneWidget);

        // Toggle Threat Radar cleanly.
        await tester.tap(find.byKey(const ValueKey('chess_threat_toggle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chess_threat_toggle')));
        await tester.pumpAndSettle();

        // 2. Smooth drag-and-drop Black knight g8->f6 in one continuous gesture.
        final g8Center = tester.getCenter(
          find.byKey(const ValueKey('chess_sq_g8')),
        );
        final f6Center = tester.getCenter(
          find.byKey(const ValueKey('chess_sq_f6')),
        );
        final drag = await tester.startGesture(g8Center);
        await tester.pump();
        await drag.moveTo(f6Center);
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();
        expect(find.textContaining('Nf6'), findsOneWidget);

        // 3. King-onto-own-Rook shortcut castles kingside (e1 -> h1).
        final castleEngine = ChessEngine(
          fen: '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: ChessBoardScreen.passAndPlay(
              key: const ValueKey('castle_board'),
              profileService: services.profileService,
              whiteName: 'King',
              blackName: 'Rook',
              timeControl: ChessTimeControls.untimed,
              initialEngine: castleEngine,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('chess_sq_e1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chess_sq_h1')));
        await tester.pumpAndSettle();
        expect(castleEngine.moveHistory.last.san, 'O-O');
      },
    );

    testWidgets(
      'Untimed Pass & Play plays e2->e4, undoes, hints, cycles theme, resigns without mutating profile',
      (tester) async {
        final services = await buildServices();

        await tester.pumpWidget(
          MaterialApp(
            home: ChessBoardScreen.passAndPlay(
              profileService: services.profileService,
              whiteName: 'Alice',
              blackName: 'Bob',
              timeControl: ChessTimeControls.untimed,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap e2 then e4.
        await tester.tap(find.byKey(const ValueKey('chess_sq_e2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chess_sq_e4')));
        await tester.pumpAndSettle();

        // Undo button reverts move cleanly.
        await tester.tap(find.byKey(const ValueKey('chess_undo_button')));
        await tester.pumpAndSettle();

        // Hint button and theme cycle work without errors.
        await tester.tap(find.byKey(const ValueKey('chess_hint_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chess_theme_button')));
        await tester.pumpAndSettle();

        // Resign ends game without touching global lifetime points/stats.
        await tester.tap(find.byKey(const ValueKey('chess_resign_button')));
        await tester.pumpAndSettle();
        expect(find.textContaining('RESIGNED'), findsOneWidget);

        expect(services.profileService.profile.globalLifetimePoints, 0);
        expect(services.profileService.profile.perGameStats, isEmpty);
      },
    );

    testWidgets(
      'Timed 1m Bullet clock ticks, pauses cleanly, and triggers timeout game over',
      (tester) async {
        final services = await buildServices();

        await tester.pumpWidget(
          MaterialApp(
            home: ChessBoardScreen.passAndPlay(
              profileService: services.profileService,
              whiteName: 'Flash',
              blackName: 'Volt',
              timeControl: ChessTimeControls.byId('bullet_1_0'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Move e2 -> e4 to start the clock.
        await tester.tap(find.byKey(const ValueKey('chess_sq_e2')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('chess_sq_e4')));
        await tester.pump(const Duration(milliseconds: 250));

        // Advance 2 seconds: Black clock should drop from 1:00 to 0:58.
        await tester.pump(const Duration(seconds: 2));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('chess_clock_black')),
            matching: find.text('0:58'),
          ),
          findsOneWidget,
        );

        // Pause halts clock.
        await tester.tap(find.byKey(const ValueKey('chess_clock_pause')));
        await tester.pump(const Duration(seconds: 3));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('chess_clock_black')),
            matching: find.text('0:58'),
          ),
          findsOneWidget,
        );

        // Resume and let Black flag on time.
        await tester.tap(find.byKey(const ValueKey('chess_clock_pause')));
        await tester.pump(const Duration(seconds: 60));
        await tester.pumpAndSettle();
        expect(find.textContaining('TIME OUT'), findsOneWidget);

        expect(services.profileService.profile.globalLifetimePoints, 0);
        expect(services.profileService.profile.perGameStats, isEmpty);
      },
    );

    testWidgets(
      'ChessPuzzlesScreen solves Back-Rank Blitz and persists offline progress',
      (tester) async {
        final services = await buildServices();

        await tester.pumpWidget(const MaterialApp(home: ChessPuzzlesScreen()));
        await tester.pumpAndSettle();

        final a1 = find.byKey(const ValueKey('puzzle_sq_a1'));
        final a8 = find.byKey(const ValueKey('puzzle_sq_a8'));
        await tester.ensureVisible(a1);
        await tester.tap(a1);
        await tester.pumpAndSettle();
        await tester.ensureVisible(a8);
        await tester.tap(a8);
        await tester.pumpAndSettle();

        final saved = await ChessLevelProgress.load(services.prefs);
        expect(saved.solvedPuzzles, contains('p1_back_rank'));
        expect(services.profileService.profile.globalLifetimePoints, 0);
        expect(services.profileService.profile.perGameStats, isEmpty);
      },
    );

    for (final size in const [
      Size(320, 640),
      Size(360, 780),
      Size(800, 600),
      Size(1024, 768),
    ]) {
      testWidgets(
        'Zero layout overflow on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final services = await buildServices();

          // Home Hub
          await tester.pumpWidget(
            MaterialApp(
              home: HomeHubScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
                partyService: FirebasePartyService.instance,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Profile Stats
          await tester.pumpWidget(
            MaterialApp(
              home: ProfileStatsScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Chess Mode Selector
          await tester.pumpWidget(
            MaterialApp(
              home: ChessModeSelectorScreen(
                profileService: services.profileService,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Chess Board (untimed King of the Hill)
          await tester.pumpWidget(
            MaterialApp(
              home: ChessBoardScreen.passAndPlay(
                profileService: services.profileService,
                whiteName: 'Alpha',
                blackName: 'Omega',
                timeControl: ChessTimeControls.untimed,
                variant: ChessVariant.kingOfTheHill,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Chess Board (timed Blitz vs Level 7 Apex Overlord)
          await tester.pumpWidget(
            MaterialApp(
              home: ChessBoardScreen.vsAi(
                profileService: services.profileService,
                level: ChessLevels.byNumber(7),
                humanColor: ChessColor.white,
                timeControl: ChessTimeControls.byId('blitz_3_2'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Chess Puzzles
          await tester.pumpWidget(
            const MaterialApp(home: ChessPuzzlesScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
