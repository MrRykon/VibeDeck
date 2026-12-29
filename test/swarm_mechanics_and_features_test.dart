import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_deck/games/charades_game.dart';
import 'package:vibe_deck/games/dominoes_game.dart';
import 'package:vibe_deck/games/never_have_i_ever_game.dart';
import 'package:vibe_deck/games/trivia_game.dart';
import 'package:vibe_deck/models/player_profile.dart';
import 'package:vibe_deck/screens/home_hub_screen.dart';
import 'package:vibe_deck/screens/party_bounties_and_forfeits_sheet.dart';
import 'package:vibe_deck/screens/party_toolkit_sheets.dart';
import 'package:vibe_deck/screens/profile_stats_screen.dart';
import 'package:vibe_deck/screens/vibe_loading_screen.dart';
import 'package:vibe_deck/screens/vibe_puzzles_screen.dart';
import 'package:vibe_deck/screens/vibe_spin_sheet.dart';
import 'package:vibe_deck/screens/welcome_screen.dart';
import 'package:vibe_deck/services/deck_manager_service.dart';
import 'package:vibe_deck/services/device_vault_service.dart';
import 'package:vibe_deck/services/firebase_party_service.dart';
import 'package:vibe_deck/services/profile_storage_service.dart';
import 'package:vibe_deck/theme/vibe_theme.dart';

void main() {
  Future<
    ({
      SharedPreferences prefs,
      ProfileStorageService profileService,
      DeckManagerService deckManager,
      DeviceVaultService deviceVault,
    })
  >
  buildServices({
    Map<String, Object> initialPrefs = const {},
    InMemoryDeviceVaultBackend? backend,
  }) async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    final prefs = await SharedPreferences.getInstance();
    final deviceVault = DeviceVaultService(
      backend ?? InMemoryDeviceVaultBackend(),
    );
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
      deviceVault: deviceVault,
    );
  }

  List<DominoPlayer> makePlayers(int count, {bool mixDifficulties = true}) {
    const names = ['Alice', 'VoltBot', 'NeonNova', 'CyberAce'];
    const avatars = ['cyber_fox', 'vibe_bot', 'disco_skull', 'acid_alien'];
    return List.generate(
      count,
      (i) => DominoPlayer(
        id: 'p$i',
        name: names[i],
        avatarId: avatars[i],
        isBot: i > 0,
        botDifficulty: mixDifficulties && i.isOdd
            ? BotDifficulty.tacticalPro
            : BotDifficulty.chill,
      ),
    );
  }

  void assertTileConservationAndAdjacency(
    DominoesEngine engine,
    Set<DominoTile> fullSet,
  ) {
    final allTiles = <DominoTile>[
      for (final p in engine.players) ...p.hand,
      for (final placed in engine.boardChain) placed.tile,
      ...engine.boneyard,
    ];
    final handCount = engine.players.fold<int>(
      0,
      (sum, p) => sum + p.hand.length,
    );
    expect(
      handCount + engine.boardChain.length + engine.boneyard.length,
      28,
      reason: 'Tile count must stay conserved at 28 on every step.',
    );
    expect(allTiles.length, 28);
    expect(allTiles.toSet(), fullSet);

    final totalPips = allTiles.fold<int>(0, (sum, tile) => sum + tile.pipSum);
    expect(
      totalPips,
      168,
      reason: 'Double-Six pip sum must stay conserved at 168 on every step.',
    );

    final suitCounts = DominoesEngine.playedSuitCounts(engine.boardChain);
    for (var suit = 0; suit <= 6; suit++) {
      expect(suitCounts[suit], inInclusiveRange(0, 7));
    }

    if (engine.boardChain.isEmpty) {
      expect(engine.leftEnd, isNull);
      expect(engine.rightEnd, isNull);
      return;
    }

    expect(engine.boardChain.first.displayLeft, engine.leftEnd);
    expect(engine.boardChain.last.displayRight, engine.rightEnd);
    for (var i = 0; i < engine.boardChain.length; i++) {
      final current = engine.boardChain[i];
      expect(
        DominoTile(current.displayLeft, current.displayRight),
        current.tile,
        reason: 'PlacedDomino orientation must preserve underlying tile pips.',
      );
      if (i > 0) {
        final prev = engine.boardChain[i - 1];
        expect(
          prev.displayRight,
          current.displayLeft,
          reason: 'Adjacent tiles on chain must match pips at index $i.',
        );
      }
    }
  }

  String simulateSingleRound(DominoesEngine engine, Set<DominoTile> fullSet) {
    final transcript = StringBuffer();
    assertTileConservationAndAdjacency(engine, fullSet);

    var steps = 0;
    while (!engine.isRoundOver && steps < 200) {
      steps++;
      final idx = engine.currentPlayerIndex;
      final diff = engine.players[idx].botDifficulty;
      final move = engine.pickBotMove(idx, difficulty: diff);
      if (move != null) {
        final placed = engine.placeTile(idx, move.tile, move.side);
        expect(placed, isTrue, reason: 'Bot move must be legal.');
        transcript.write('P$idx:${move.tile}@${move.side.name};');
      } else if (engine.boneyard.isNotEmpty) {
        final drawn = engine.drawFromBoneyard(idx);
        expect(drawn, isNotNull);
        transcript.write('D$idx:$drawn;');
      } else {
        final passed = engine.passTurn(idx);
        expect(
          passed,
          isTrue,
          reason: 'Pass must succeed with empty boneyard.',
        );
        transcript.write('X$idx;');
      }
      assertTileConservationAndAdjacency(engine, fullSet);
    }

    expect(
      engine.isRoundOver,
      isTrue,
      reason: 'Round must finish cleanly without looping.',
    );
    expect(engine.winnerIndex, isNotNull);
    expect(engine.winReason, isNotNull);
    expect(engine.lastRoundPoints, greaterThanOrEqualTo(5));

    if (engine.isTeamMatch) {
      expect(
        engine.teamScores[0],
        engine.players[0].score + engine.players[2].score,
      );
      expect(
        engine.teamScores[1],
        engine.players[1].score + engine.players[3].score,
      );
    }

    transcript.write(
      'END:W=${engine.winnerIndex},R=${engine.winReason!.name},PTS=${engine.lastRoundPoints}',
    );
    return transcript.toString();
  }

  group('Wave 1 — 28-Tile Conservation & Determinism Stress Tests', () {
    final fullSet = DominoesEngine.generateDoubleSixSet().toSet();

    test('conserves 28 tiles, 168 pips, and chain adjacency across 20 full 2p/3p/4p/2v2 rounds', () {
      for (var i = 0; i < 20; i++) {
        final seed = 1000 + i;
        final configs = [
          (count: 2, team: false, allFives: i.isEven),
          (count: 3, team: false, allFives: i.isOdd),
          (count: 4, team: false, allFives: i % 3 == 0),
          (count: 4, team: true, allFives: true),
        ];

        for (final cfg in configs) {
          final engine = DominoesEngine(
            players: makePlayers(cfg.count),
            allFivesEnabled: cfg.allFives,
            teamModeEnabled: cfg.team,
            random: math.Random(seed + cfg.count * 17 + (cfg.team ? 99 : 0)),
          );
          simulateSingleRound(engine, fullSet);
        }
      }
    });

    test('produces 100% deterministic deals, moves, and scores for identical seeds', () {
      for (final count in [2, 3, 4]) {
        final a = DominoesEngine(
          players: makePlayers(count),
          allFivesEnabled: true,
          teamModeEnabled: count == 4,
          random: math.Random(4242 + count),
        );
        final b = DominoesEngine(
          players: makePlayers(count),
          allFivesEnabled: true,
          teamModeEnabled: count == 4,
          random: math.Random(4242 + count),
        );

        final traceA = simulateSingleRound(a, fullSet);
        final traceB = simulateSingleRound(b, fullSet);
        expect(traceA, traceB);
        expect(a.players.map((p) => p.score).toList(), [
          for (final p in b.players) p.score,
        ]);
      }
    });
  });

  group('Wave 1 — Strict Offline vs Online Scoring Isolation', () {
    test('Solo vs Bots, 2v2 Teams, and Pass & Play NEVER mutate profile points or stats; Party Room DOES', () async {
      final services = await buildServices();
      final profileService = services.profileService;

      // Offline Pass & Play
      expect(
        await profileService.recordGameResult(
          mode: GameSessionMode.passAndPlay,
          gameId: DominoesGame.gameId,
          won: true,
          pointsEarned: 35,
        ),
        isFalse,
      );
      // Offline Solo vs Bots
      expect(
        await profileService.recordGameResult(
          mode: GameSessionMode.passAndPlay,
          gameId: DominoesGame.gameId,
          won: true,
          pointsEarned: 50,
        ),
        isFalse,
      );
      // Offline 2v2 Team match loss
      expect(
        await profileService.recordGameResult(
          mode: GameSessionMode.passAndPlay,
          gameId: DominoesGame.gameId,
          won: false,
          pointsEarned: 20,
        ),
        isFalse,
      );

      expect(profileService.profile.globalLifetimePoints, 0);
      expect(profileService.profile.perGameStats, isEmpty);
      expect(profileService.profile.achievements, isEmpty);

      // Online Party Room DOES save points, stats, and achievements.
      expect(
        await profileService.recordGameResult(
          mode: GameSessionMode.partyRoom,
          gameId: DominoesGame.gameId,
          won: true,
          pointsEarned: 40,
        ),
        isTrue,
      );
      final reloaded = ProfileStorageService(services.prefs);
      expect(reloaded.profile.globalLifetimePoints, 40);
      final stats = reloaded.profile.statsFor(DominoesGame.gameId);
      expect(stats.gamesPlayed, 1);
      expect(stats.wins, 1);
      expect(stats.totalPoints, 40);
      expect(reloaded.profile.achievements, contains('first_party_win'));
    });

    testWidgets(
      'Finishing offline Solo vs Bots and 2v2 Teams boards leaves lifetime stats at zero',
      (tester) async {
        final services = await buildServices();

        // Solo vs Bots winning final placement
        final soloPlayers = [
          DominoPlayer(id: 'human', name: 'Alice', avatarId: 'cyber_fox'),
          DominoPlayer(
            id: 'bot',
            name: 'VoltBot',
            avatarId: 'vibe_bot',
            isBot: true,
          ),
        ];
        final soloEngine = DominoesEngine(
          players: soloPlayers,
          allFivesEnabled: true,
        );
        soloEngine.currentPlayerIndex = 0;
        soloEngine.boneyard.clear();
        soloPlayers[0].hand
          ..clear()
          ..add(const DominoTile(5, 5));
        soloPlayers[1].hand
          ..clear()
          ..add(const DominoTile(6, 4));

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              players: soloPlayers,
              profileService: services.profileService,
              initialEngine: soloEngine,
              initialPrivacyCurtain: false,
              allFivesEnabled: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final tile = find.descendant(
          of: find.byKey(const ValueKey('table_seat_bottom')),
          matching: find.byType(Draggable<DominoTile>),
        );
        await tester.tap(tile.first);
        await tester.pumpAndSettle();

        expect(soloEngine.isRoundOver, isTrue);
        expect(services.profileService.profile.globalLifetimePoints, 0);
        expect(
          services.profileService.profile
              .statsFor(DominoesGame.gameId)
              .gamesPlayed,
          0,
        );
      },
    );

    testWidgets(
      'Finishing offline 2v2 Teams board leaves lifetime stats at zero',
      (tester) async {
        final services = await buildServices();
        final teamPlayers = makePlayers(4);
        final teamEngine = DominoesEngine(
          players: teamPlayers,
          teamModeEnabled: true,
          allFivesEnabled: true,
        );
        teamEngine.currentPlayerIndex = 0;
        teamEngine.boneyard.clear();
        teamPlayers[0].hand
          ..clear()
          ..add(const DominoTile(5, 5));
        teamPlayers[1].hand
          ..clear()
          ..add(const DominoTile(3, 4));
        teamPlayers[2].hand
          ..clear()
          ..add(const DominoTile(6, 6));
        teamPlayers[3].hand
          ..clear()
          ..add(const DominoTile(2, 1));

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              players: teamPlayers,
              profileService: services.profileService,
              initialEngine: teamEngine,
              initialPrivacyCurtain: false,
              teamModeEnabled: true,
              allFivesEnabled: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final teamTile = find.descendant(
          of: find.byKey(const ValueKey('table_seat_bottom')),
          matching: find.byType(Draggable<DominoTile>),
        );
        await tester.tap(teamTile.first);
        await tester.pumpAndSettle();

        expect(teamEngine.isRoundOver, isTrue);
        expect(services.profileService.profile.globalLifetimePoints, 0);
        expect(
          services.profileService.profile
              .statsFor(DominoesGame.gameId)
              .gamesPlayed,
          0,
        );
      },
    );
  });

  group('Wave 1 — Multi-Viewport Layout Stress Tests', () {
    const viewports = <String, Size>{
      'compact_320x640': Size(320, 640),
      'portrait_360x780': Size(360, 780),
      'landscape_800x600': Size(800, 600),
      'tablet_1024x768': Size(1024, 768),
    };

    for (final entry in viewports.entries) {
      final viewportName = entry.key;
      final viewportSize = entry.value;

      group(viewportName, () {
        void configureViewport(WidgetTester tester) {
          tester.view.physicalSize = viewportSize;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
        }

        testWidgets('VibeLoadingScreen renders with zero exceptions', (
          tester,
        ) async {
          configureViewport(tester);
          var finished = false;
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: VibeLoadingScreen(
                duration: const Duration(milliseconds: 200),
                onFinished: () => finished = true,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(finished, isTrue);
          expect(tester.takeException(), isNull);
        });

        testWidgets('WelcomeScreen (firstTime) renders with zero exceptions', (
          tester,
        ) async {
          configureViewport(tester);
          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: WelcomeScreen(
                onboardingStatus: const OnboardingStatus(
                  mode: OnboardingMode.firstTime,
                  deviceTag: 'VD-TEST-0001',
                ),
                profileService: services.profileService,
                onContinueToHub: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets(
          'WelcomeScreen (reinstallRecognized) renders with zero exceptions',
          (tester) async {
            configureViewport(tester);
            final services = await buildServices();
            await tester.pumpWidget(
              MaterialApp(
                theme: VibeTheme.darkTheme,
                home: WelcomeScreen(
                  onboardingStatus: const OnboardingStatus(
                    mode: OnboardingMode.reinstallRecognized,
                    deviceTag: 'VD-TEST-0002',
                    recognizedProfile: PlayerProfile(
                      displayName: 'CyberLegend',
                      avatarId: 'party_king',
                      globalLifetimePoints: 185,
                      vibeTitle: 'Chain Architect',
                    ),
                  ),
                  profileService: services.profileService,
                  onContinueToHub: () {},
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets('HomeHubScreen renders with zero exceptions', (
          tester,
        ) async {
          configureViewport(tester);
          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: HomeHubScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
                partyService: FirebasePartyService.instance,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('ProfileStatsScreen renders with zero exceptions', (
          tester,
        ) async {
          configureViewport(tester);
          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: ProfileStatsScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('VibeSpinSheet renders cleanly in modal sheet', (
          tester,
        ) async {
          configureViewport(tester);
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: Scaffold(
                body: Center(
                  child: Builder(
                    builder: (context) => ElevatedButton(
                      onPressed: () => VibeSpinSheet.show(context),
                      child: const Text('OPEN SPIN'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('OPEN SPIN'));
          await tester.pumpAndSettle();
          expect(find.text('Vibe Spin Wheel'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        for (final playerCount in [2, 3, 4]) {
          testWidgets(
            '${playerCount}p DominoesBoardScreen renders with zero exceptions',
            (tester) async {
              configureViewport(tester);
              final services = await buildServices();
              final players = List.generate(
                playerCount,
                (i) => DominoPlayer(
                  id: 'p$i',
                  name: 'Seat${i + 1}',
                  avatarId: PresetAvatars.all[i].id,
                ),
              );
              await tester.pumpWidget(
                MaterialApp(
                  theme: VibeTheme.darkTheme,
                  home: DominoesBoardScreen.passAndPlay(
                    players: players,
                    profileService: services.profileService,
                    initialPrivacyCurtain: false,
                    teamModeEnabled: playerCount == 4,
                    allFivesEnabled: true,
                    targetScore: 100,
                  ),
                ),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            },
          );
        }
      });
    }
  });

  group(
    'Wave 2 — Features Deliverables (Puzzles, Bounties, Rivalry, Profile)',
    () {
      test(
        'all 8 Slam Puzzles in catalog resolve cleanly on their winning move',
        () {
          expect(VibePuzzlesScreen.catalog.length, greaterThanOrEqualTo(8));
          for (final puzzle in VibePuzzlesScreen.catalog) {
            final winningSide = puzzle.winningSide == PuzzleSide.either
                ? PuzzleSide.left
                : puzzle.winningSide;
            final eval = puzzle.evaluate(
              tileIndex: puzzle.winningTileIndex,
              side: winningSide,
            );
            expect(
              eval.isWin,
              isTrue,
              reason: 'Puzzle ${puzzle.id} winning move must succeed.',
            );
            expect(eval.isLegal, isTrue);
            if (puzzle.winningSide == PuzzleSide.either) {
              final evalRight = puzzle.evaluate(
                tileIndex: puzzle.winningTileIndex,
                side: PuzzleSide.right,
              );
              expect(evalRight.isWin, isTrue);
            }
          }
        },
      );

      testWidgets(
        'Home Hub opens VibePuzzlesScreen, solves puzzle #1, persists stars locally without touching profile score',
        (tester) async {
          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: HomeHubScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
                partyService: FirebasePartyService.instance,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final puzzlesBtn = find.byKey(const Key('home_slam_puzzles_button'));
          await tester.ensureVisible(puzzlesBtn);
          await tester.tap(puzzlesBtn);
          await tester.pumpAndSettle();

          expect(find.text('Neon Slam Puzzles'), findsOneWidget);

          // Puzzle #1 winning move: tile index 1 ([3|6]) on RIGHT.
          final winTile = find.byKey(const Key('puzzle_tile_1'));
          await tester.ensureVisible(winTile);
          await tester.tap(winTile);
          await tester.pumpAndSettle();

          final slamRight = find.byKey(const Key('puzzle_side_right'));
          await tester.ensureVisible(slamRight);
          await tester.tap(slamRight);
          await tester.pumpAndSettle();

          expect(find.text('+10 ALL-FIVES SLAM!'), findsOneWidget);

          final savedStars = await VibePuzzlesScreen.loadSavedStars(
            services.prefs,
          );
          expect(savedStars['p1_all_fives_ten'], 3);
          expect(VibePuzzlesScreen.totalStars(savedStars), 3);

          // Advance to Puzzle #2 via NEXT PUZZLE button (chip strip is scrolled off-screen).
          final nextBtn = find.text('NEXT PUZZLE ➡');
          await tester.scrollUntilVisible(
            nextBtn,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(nextBtn);
          await tester.pumpAndSettle();

          final wrongTile = find.byKey(const Key('puzzle_tile_2'));
          await tester.ensureVisible(wrongTile);
          await tester.tap(wrongTile);
          await tester.pumpAndSettle();
          final rightBtn = find.byKey(const Key('puzzle_side_right'));
          await tester.ensureVisible(rightBtn);
          await tester.tap(rightBtn);
          await tester.pumpAndSettle();

          final p2WinTile = find.byKey(const Key('puzzle_tile_1'));
          await tester.ensureVisible(p2WinTile);
          await tester.tap(p2WinTile);
          await tester.pumpAndSettle();
          await tester.ensureVisible(rightBtn);
          await tester.tap(rightBtn);
          await tester.pumpAndSettle();

          final reloadedStars = await VibePuzzlesScreen.loadSavedStars(
            services.prefs,
          );
          expect(reloadedStars['p2_big_five_match'], 2);
          expect(services.profileService.profile.globalLifetimePoints, 0);
          expect(services.profileService.profile.perGameStats, isEmpty);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'Home Hub opens PartyBountiesSheet, claims/rerolls bounties, flips forfeits, and saves custom forfeit',
        (tester) async {
          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: HomeHubScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
                partyService: FirebasePartyService.instance,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final bountiesBtn = find.byKey(
            const Key('home_bounties_dares_button'),
          );
          await tester.ensureVisible(bountiesBtn);
          await tester.tap(bountiesBtn);
          await tester.pumpAndSettle();

          expect(find.text('Neon Session Bounties'), findsOneWidget);

          // Claim the first active bounty.
          final firstBounty = find.byKey(
            const Key('bounty_card_b_all_fives_ten'),
          );
          await tester.ensureVisible(firstBounty);
          await tester.tap(firstBounty);
          await tester.pumpAndSettle();

          expect(find.text('TOTAL: 1'), findsOneWidget);
          final summaryAfterClaim = await PartyBountiesSheet.loadSummary(
            services.prefs,
          );
          expect(summaryAfterClaim.lifetimeClaimed, 1);
          expect(summaryAfterClaim.activeClaimed, 1);

          // Reroll rotates active bounties while preserving lifetimeClaimed.
          final rerollBtn = find.byKey(const Key('reroll_bounties_button'));
          await tester.ensureVisible(rerollBtn);
          await tester.tap(rerollBtn);
          await tester.pumpAndSettle();

          final rawJson = services.prefs.getString(
            PartyBountiesSheet.storageKey,
          );
          expect(rawJson, isNotNull);
          final decoded = jsonDecode(rawJson!) as Map<String, dynamic>;
          final activeIds = (decoded['activeIds'] as List).cast<String>();
          expect(activeIds.length, PartyBountiesSheet.activeBountyCount);
          expect(activeIds, isNot(contains('b_all_fives_ten')));
          expect(decoded['lifetimeClaimed'], 1);

          // Switch to Loser's Neon Forfeit Deck.
          await tester.tap(find.byKey(const Key('forfeits_tab_button')));
          await tester.pumpAndSettle();

          expect(find.text("Loser's Neon Forfeit Deck"), findsOneWidget);
          expect(find.text('FLIP CARD'), findsOneWidget);

          final flipBtn = find.byKey(const Key('flip_forfeit_button'));
          await tester.ensureVisible(flipBtn);
          await tester.tap(flipBtn);
          await tester.pumpAndSettle();
          expect(find.text('HIDE CARD'), findsOneWidget);

          final drawBtn = find.byKey(const Key('draw_forfeit_button'));
          await tester.ensureVisible(drawBtn);
          await tester.tap(drawBtn);
          await tester.pumpAndSettle();
          expect(find.text('HIDE CARD'), findsOneWidget);

          final input = find.byKey(const Key('custom_forfeit_input'));
          await tester.ensureVisible(input);
          await tester.enterText(input, 'Speak like a pirate for 1 round!');
          final addBtn = find.byKey(const Key('add_custom_forfeit_button'));
          await tester.ensureVisible(addBtn);
          await tester.tap(addBtn);
          await tester.pumpAndSettle();

          expect(
            find.text('Speak like a pirate for 1 round!'),
            findsNWidgets(2),
          );
          final summaryAfterCustom = await PartyBountiesSheet.loadSummary(
            services.prefs,
          );
          expect(summaryAfterCustom.customForfeitsCount, 1);
          expect(services.profileService.profile.globalLifetimePoints, 0);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'WhoGoesFirstSheet Rivalry Scorekeeper tab updates +1/+5/-1 scores and resets cleanly',
        (tester) async {
          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: HomeHubScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
                partyService: FirebasePartyService.instance,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final toolkitBtn = find.text('⚡ WHO GOES 1ST?');
          await tester.ensureVisible(toolkitBtn);
          await tester.tap(toolkitBtn);
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('toolkit_rivalry_tab')));
          await tester.pumpAndSettle();

          expect(find.text('RIVALRY'), findsOneWidget);

          final plus1 = find.byKey(const Key('rivalry_plus1_0'));
          final plus5 = find.byKey(const Key('rivalry_plus5_0'));
          final minus1 = find.byKey(const Key('rivalry_minus1_0'));
          final p1Minus1 = find.byKey(const Key('rivalry_minus1_1'));

          await tester.ensureVisible(plus1);
          await tester.tap(plus1);
          await tester.pump();
          expect(
            tester.widget<Text>(find.byKey(const Key('rivalry_score_0'))).data,
            '1',
          );

          await tester.tap(plus5);
          await tester.pump();
          expect(
            tester.widget<Text>(find.byKey(const Key('rivalry_score_0'))).data,
            '6',
          );

          await tester.tap(minus1);
          await tester.pump();
          expect(
            tester.widget<Text>(find.byKey(const Key('rivalry_score_0'))).data,
            '5',
          );

          // Floor at zero for player 1.
          await tester.ensureVisible(p1Minus1);
          await tester.tap(p1Minus1);
          await tester.pump();
          expect(
            tester.widget<Text>(find.byKey(const Key('rivalry_score_1'))).data,
            '0',
          );

          final resetBtn = find.byKey(const Key('rivalry_reset_button'));
          await tester.ensureVisible(resetBtn);
          await tester.tap(resetBtn);
          await tester.pump();
          expect(
            tester.widget<Text>(find.byKey(const Key('rivalry_score_0'))).data,
            '0',
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'ProfileStatsScreen displays Slam Puzzle & Bounty Progress summary card from local storage',
        (tester) async {
          final services = await buildServices(
            initialPrefs: {
              VibePuzzlesScreen.storageKey: jsonEncode({
                'p1_all_fives_ten': 3,
                'p2_big_five_match': 2,
              }),
              PartyBountiesSheet.storageKey: jsonEncode({
                'activeIds': [
                  'b_all_fives_ten',
                  'b_capicua_close',
                  'b_double_six_open',
                  'b_lockout_architect',
                ],
                'claimedIds': ['b_all_fives_ten'],
                'customForfeits': ['Do a moonwalk'],
                'lifetimeClaimed': 7,
              }),
            },
          );

          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: ProfileStatsScreen(
                profileService: services.profileService,
                deckManager: services.deckManager,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.text('Slam Puzzle & Bounty Progress'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Slam Puzzle & Bounty Progress'), findsOneWidget);
          expect(find.text('OFFLINE LOCAL'), findsOneWidget);
          expect(find.text('2/8'), findsOneWidget);
          expect(find.text('5/24'), findsOneWidget);
          expect(find.text('7'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );

      for (final size in [const Size(320, 640), const Size(800, 600)]) {
        final label = '${size.width.toInt()}x${size.height.toInt()}';

        testWidgets('VibePuzzlesScreen renders with zero overflow at $label', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: VibePuzzlesScreen(preferences: services.prefs),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('PartyBountiesSheet renders with zero overflow at $label', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final services = await buildServices();
          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => PartyBountiesSheet.show(
                      context,
                      preferences: services.prefs,
                    ),
                    child: const Text('OPEN BOUNTIES'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('OPEN BOUNTIES'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('forfeits_tab_button')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('WhoGoesFirstSheet renders with zero overflow at $label', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MaterialApp(
              theme: VibeTheme.darkTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () =>
                        WhoGoesFirstSheet.show(context, hostName: 'HostX'),
                    child: const Text('OPEN TOOLKIT'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('OPEN TOOLKIT'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('toolkit_rivalry_tab')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    },
  );

  group('Wave 2 — Mechanics Deliverables (Capicúa, MoveLog, Snake, FX)', () {
    test('Capicúa awards +10 only when capicuaEnabled=true and last tile matches both open ends of non-empty chain', () {
      // Default capicuaEnabled: false preserves exact backwards compatibility.
      final defaultPlayers = makePlayers(2, mixDifficulties: false);
      final defaultEngine = DominoesEngine(players: defaultPlayers);
      defaultEngine.currentPlayerIndex = 0;
      defaultEngine.boneyard.clear();
      defaultEngine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(2, 5),
          displayLeft: 2,
          displayRight: 5,
          placedBy: 'seed',
        ),
      );
      defaultEngine.leftEnd = 2;
      defaultEngine.rightEnd = 5;
      defaultPlayers[0].hand
        ..clear()
        ..add(const DominoTile(2, 5));
      defaultPlayers[1].hand
        ..clear()
        ..add(const DominoTile(0, 3)); // 3 pips -> min award 5

      expect(defaultEngine.capicuaEnabled, isFalse);
      expect(
        defaultEngine.placeTile(0, const DominoTile(2, 5), ChainEndSide.left),
        isTrue,
      );
      expect(defaultEngine.lastWinWasCapicua, isFalse);
      expect(defaultEngine.lastCapicuaBonus, 0);
      expect(defaultPlayers[0].score, 5);

      // capicuaEnabled: true + both-ends finish -> +10 Capicúa bonus!
      final capPlayers = makePlayers(4, mixDifficulties: false);
      final capEngine = DominoesEngine(
        players: capPlayers,
        teamModeEnabled: true,
        capicuaEnabled: true,
      );
      capEngine.currentPlayerIndex = 0;
      capEngine.boneyard.clear();
      capEngine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(2, 5),
          displayLeft: 2,
          displayRight: 5,
          placedBy: 'seed',
        ),
      );
      capEngine.leftEnd = 2;
      capEngine.rightEnd = 5;
      capPlayers[0].hand
        ..clear()
        ..add(const DominoTile(2, 5));
      capPlayers[1].hand
        ..clear()
        ..add(const DominoTile(3, 4)); // Team 1: 7 pips
      capPlayers[2].hand
        ..clear()
        ..add(const DominoTile(6, 6)); // Team 0 partner: excluded
      capPlayers[3].hand
        ..clear()
        ..add(const DominoTile(1, 2)); // Team 1: 3 pips

      expect(
        capEngine.placeTile(0, const DominoTile(2, 5), ChainEndSide.right),
        isTrue,
      );
      expect(capEngine.isRoundOver, isTrue);
      expect(capEngine.lastWinWasCapicua, isTrue);
      expect(capEngine.lastCapicuaBonus, 10);
      expect(capEngine.lastRoundPoints, 10);
      expect(capPlayers[0].score, 20);
      expect(capEngine.teamScores[0], 20);
      expect(
        capEngine.moveLog.any((entry) => entry.contains('CAPICÚA! +10')),
        isTrue,
      );

      // Single-end finish with capicuaEnabled: true -> +0 Capicúa!
      final singlePlayers = makePlayers(2, mixDifficulties: false);
      final singleEngine = DominoesEngine(
        players: singlePlayers,
        capicuaEnabled: true,
      );
      singleEngine.currentPlayerIndex = 0;
      singleEngine.boneyard.clear();
      singleEngine.boardChain.add(
        const PlacedDomino(
          tile: DominoTile(2, 5),
          displayLeft: 2,
          displayRight: 5,
          placedBy: 'seed',
        ),
      );
      singleEngine.leftEnd = 2;
      singleEngine.rightEnd = 5;
      singlePlayers[0].hand
        ..clear()
        ..add(const DominoTile(2, 4));
      singlePlayers[1].hand
        ..clear()
        ..add(const DominoTile(1, 6)); // 7 pips

      expect(
        singleEngine.placeTile(0, const DominoTile(2, 4), ChainEndSide.left),
        isTrue,
      );
      expect(singleEngine.lastWinWasCapicua, isFalse);
      expect(singleEngine.lastCapicuaBonus, 0);
      expect(singlePlayers[0].score, 7);

      // Empty-chain 1-tile opening finish must NOT trigger Capicúa.
      final emptyPlayers = makePlayers(2, mixDifficulties: false);
      final emptyEngine = DominoesEngine(
        players: emptyPlayers,
        capicuaEnabled: true,
      );
      emptyEngine.currentPlayerIndex = 0;
      emptyEngine.boneyard.clear();
      emptyPlayers[0].hand
        ..clear()
        ..add(const DominoTile(6, 6));
      emptyPlayers[1].hand
        ..clear()
        ..add(const DominoTile(2, 4)); // 6 pips

      expect(
        emptyEngine.placeTile(0, const DominoTile(6, 6), ChainEndSide.right),
        isTrue,
      );
      expect(emptyEngine.lastWinWasCapicua, isFalse);
      expect(emptyEngine.lastCapicuaBonus, 0);
      expect(emptyPlayers[0].score, 6);
    });

    test('moveLog records placements, All-Fives, draws, passes, wins, and clears on startRound()', () {
      final players = makePlayers(2, mixDifficulties: false);
      final engine = DominoesEngine(
        players: players,
        allFivesEnabled: true,
        capicuaEnabled: true,
      );
      expect(engine.moveLog, isEmpty);

      engine.currentPlayerIndex = 0;
      engine.boardChain.clear();
      engine.leftEnd = null;
      engine.rightEnd = null;
      engine.boneyard
        ..clear()
        ..add(const DominoTile(0, 1));
      players[0].hand
        ..clear()
        ..addAll([const DominoTile(5, 5), const DominoTile(2, 3)]);
      players[1].hand
        ..clear()
        ..add(const DominoTile(6, 4));

      // Placement + All-Fives bonus + spinner tracking
      expect(
        engine.placeTile(0, const DominoTile(5, 5), ChainEndSide.right),
        isTrue,
      );
      expect(engine.spinnerTile, const DominoTile(5, 5));
      expect(engine.moveLog.any((e) => e.contains('slammed [5|5]')), isTrue);
      expect(
        engine.moveLog.any((e) => e.contains('scored +10 All-Fives')),
        isTrue,
      );

      // Draw from boneyard (tile value hidden for Pass & Play privacy)
      final drawn = engine.drawFromBoneyard(1);
      expect(drawn, const DominoTile(0, 1));
      expect(
        engine.moveLog.any((e) => e.contains('drew from boneyard')),
        isTrue,
      );
      expect(engine.moveLog.any((e) => e.contains('[0|1]')), isFalse);

      // Pass turn when blocked and boneyard empty
      expect(engine.passTurn(1), isTrue);
      expect(engine.moveLog.any((e) => e.contains('passed (blocked)')), isTrue);

      // startRound clears moveLog and spinner tracking
      engine.startRound();
      expect(engine.moveLog, isEmpty);
      expect(engine.spinnerTile, isNull);
      expect(engine.lastWinWasCapicua, isFalse);
    });

    testWidgets(
      'DominoesBoardScreen toggles SNAKE vs LINEAR view, shows spinner crown, 1 LEFT! badge, floating callout, and Suit Tracker history',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final services = await buildServices();
        final players = [
          DominoPlayer(id: 'p0', name: 'Alice', avatarId: 'cyber_fox'),
          DominoPlayer(id: 'p1', name: 'Bob', avatarId: 'vibe_bot'),
        ];
        final engine = DominoesEngine(
          players: players,
          allFivesEnabled: true,
          capicuaEnabled: true,
        );
        engine.currentPlayerIndex = 0;
        engine.boneyard.clear();
        // Seed a multi-tile chain with a spinner so 2D snake wrap & crown badge render.
        engine.boardChain.addAll(const [
          PlacedDomino(
            tile: DominoTile(1, 3),
            displayLeft: 1,
            displayRight: 3,
            placedBy: 'p0',
          ),
          PlacedDomino(
            tile: DominoTile(3, 3),
            displayLeft: 3,
            displayRight: 3,
            placedBy: 'p1',
          ),
          PlacedDomino(
            tile: DominoTile(3, 5),
            displayLeft: 3,
            displayRight: 5,
            placedBy: 'p0',
          ),
          PlacedDomino(
            tile: DominoTile(5, 2),
            displayLeft: 5,
            displayRight: 2,
            placedBy: 'p1',
          ),
          PlacedDomino(
            tile: DominoTile(2, 4),
            displayLeft: 2,
            displayRight: 4,
            placedBy: 'p0',
          ),
          PlacedDomino(
            tile: DominoTile(4, 6),
            displayLeft: 4,
            displayRight: 6,
            placedBy: 'p1',
          ),
        ]);
        engine.spinnerTile = const DominoTile(3, 3);
        engine.leftEnd = 1;
        engine.rightEnd = 6;
        engine.moveLog.add('Round 1: Bob slammed [4|6]');
        // Player 0 holds [6|6] + [0|2] -> playing [6|6] leaves 1 tile & triggers double slam!
        players[0].hand
          ..clear()
          ..addAll([const DominoTile(6, 6), const DominoTile(0, 2)]);
        // Player 1 already holds 1 playable tile -> "1 LEFT!" warning badge visible!
        players[1].hand
          ..clear()
          ..add(const DominoTile(1, 5));

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              players: players,
              profileService: services.profileService,
              initialEngine: engine,
              initialPrivacyCurtain: false,
              allFivesEnabled: true,
              capicuaEnabled: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Starts in 2D Snake view with spinner crown badge and "1 LEFT!" pill.
        expect(
          find.byKey(const ValueKey('snake_board_scroll')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spinner_crown_badge')),
          findsOneWidget,
        );
        expect(find.text('1 LEFT!'), findsOneWidget);
        expect(find.text('⚡ CAPICÚA'), findsOneWidget);

        // Toggle SNAKE -> LINEAR -> SNAKE.
        final toggleBtn = find.byKey(const ValueKey('board_view_toggle'));
        await tester.tap(toggleBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('snake_board_scroll')), findsNothing);
        expect(find.text('↔️ LINEAR'), findsOneWidget);

        await tester.tap(toggleBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('snake_board_scroll')),
          findsOneWidget,
        );
        expect(find.text('🐍 SNAKE'), findsOneWidget);

        // Play [6|6] double slam and verify floating callout appears then settles cleanly.
        final doubleTile = find.descendant(
          of: find.byKey(const ValueKey('table_seat_bottom')),
          matching: find.byType(Draggable<DominoTile>),
        );
        await tester.tap(doubleTile.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 560));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.byKey(const ValueKey('floating_callout')), findsOneWidget);

        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('floating_callout')), findsNothing);
        expect(engine.moveLog.any((e) => e.contains('slammed [6|6]')), isTrue);

        // Dismiss Pass & Play privacy curtain that appears between turns.
        final revealBtn = find.text("REVEAL BOB'S HAND");
        if (revealBtn.evaluate().isNotEmpty) {
          await tester.tap(revealBtn);
          await tester.pumpAndSettle();
        }

        // Open Suit & Pip Tracker and verify Recent Plays move history renders.
        await tester.tap(find.byTooltip('Suit & pip tracker'));
        await tester.pumpAndSettle();
        expect(find.text('Suit & Pip Tracker (0–6)'), findsOneWidget);
        expect(find.text('Recent Plays'), findsOneWidget);
        expect(find.textContaining('slammed [6|6]'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Wave 3 — v1.4.0 Bigger Table, Pop-Up Turn Hands, Shrunk Placed Tiles & Boss Gauntlet', () {
    testWidgets(
      'Inactive players/bots hide dominoes while active turn pops up and expands table when hidden',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final services = await buildServices();
        final players = makePlayers(4);
        final engine = DominoesEngine(
          players: players,
          random: math.Random(101),
        );
        engine.currentPlayerIndex = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              players: players,
              profileService: services.profileService,
              initialEngine: engine,
              initialPrivacyCurtain: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Human active: bottom hand visible; all 3 inactive bots' racks hidden.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('table_seat_bottom')),
            matching: find.byType(Draggable<DominoTile>),
          ),
          findsWidgets,
        );
        expect(find.byKey(const Key('hidden_hand_pill')), findsNothing);
        expect(
          find.byKey(const ValueKey('active_seat_rack_left')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('active_seat_rack_top')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('active_seat_rack_right')),
          findsNothing,
        );

        final humanTurnArenaHeight = tester
            .getSize(find.byKey(const ValueKey('domino_table_arena')))
            .height;

        // Manual tray tuck expands table vertically and hides bottom draggables.
        final trayToggle = find.byKey(const ValueKey('hand_tray_toggle'));
        await tester.tap(trayToggle);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('hidden_hand_pill')), findsOneWidget);
        final collapsedArenaHeight = tester
            .getSize(find.byKey(const ValueKey('domino_table_arena')))
            .height;
        expect(collapsedArenaHeight, greaterThan(humanTurnArenaHeight + 80));

        // Re-open tray cleanly.
        await tester.tap(trayToggle);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('hidden_hand_pill')), findsNothing);

        // Bot turn (Left seat, index 1): inspect immediately before bot timer fires.
        final botPlayers = makePlayers(4);
        final botEngine = DominoesEngine(
          players: botPlayers,
          random: math.Random(202),
        );
        botEngine.currentPlayerIndex = 1;

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              key: const ValueKey('bot_turn_board'),
              players: botPlayers,
              profileService: services.profileService,
              initialEngine: botEngine,
              initialPrivacyCurtain: false,
            ),
          ),
        );
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('table_seat_bottom')),
            matching: find.byType(Draggable<DominoTile>),
          ),
          findsNothing,
        );
        expect(find.byKey(const Key('hidden_hand_pill')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('active_seat_rack_left')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('active_seat_rack_top')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('active_seat_rack_right')),
          findsNothing,
        );

        final botTurnArenaHeight = tester
            .getSize(find.byKey(const ValueKey('domino_table_arena')))
            .height;
        expect(botTurnArenaHeight, greaterThan(humanTurnArenaHeight + 60));

        // Advance past bot think & flight animations to settle cleanly.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Placed dominoes shrink on table compared to hand tiles and zoom toggle cycles cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final services = await buildServices();
        final players = makePlayers(2, mixDifficulties: false);
        final engine = DominoesEngine(players: players, allFivesEnabled: true);
        engine.currentPlayerIndex = 0;
        engine.boardChain.add(
          const PlacedDomino(
            tile: DominoTile(2, 3),
            displayLeft: 2,
            displayRight: 3,
            placedBy: 'p0',
          ),
        );
        engine.leftEnd = 2;
        engine.rightEnd = 3;
        players[0].hand
          ..clear()
          ..addAll([const DominoTile(3, 6), const DominoTile(1, 4)]);

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              players: players,
              profileService: services.profileService,
              initialEngine: engine,
              initialPrivacyCurtain: false,
              allFivesEnabled: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final boardTileSize = tester.getSize(
          find.byKey(const ValueKey('board_domino_2_3')),
        );
        final handTileSize = tester.getSize(
          find.byKey(const ValueKey('hand_domino_3_6')),
        );
        final boardArea = boardTileSize.width * boardTileSize.height;
        final handArea = handTileSize.width * handTileSize.height;
        expect(boardArea, lessThan(handArea * 0.60));

        final zoomBtn = find.byKey(const ValueKey('board_zoom_toggle'));
        expect(find.text('🔍 AUTO'), findsOneWidget);
        await tester.tap(zoomBtn);
        await tester.pumpAndSettle();
        expect(find.text('🔍 MINI'), findsOneWidget);
        await tester.tap(zoomBtn);
        await tester.pumpAndSettle();
        expect(find.text('🔍 COZY'), findsOneWidget);
        await tester.tap(zoomBtn);
        await tester.pumpAndSettle();
        expect(find.text('🔍 AUTO'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    test('playStreaks increments on consecutive placements and resets on draw or pass', () {
      final players = makePlayers(2, mixDifficulties: false);
      final engine = DominoesEngine(players: players);
      engine.currentPlayerIndex = 0;
      engine.boardChain.clear();
      engine.leftEnd = null;
      engine.rightEnd = null;
      engine.boneyard
        ..clear()
        ..add(const DominoTile(0, 0));
      players[0].hand
        ..clear()
        ..addAll([
          const DominoTile(6, 6),
          const DominoTile(5, 6),
          const DominoTile(4, 5),
          const DominoTile(1, 3),
        ]);
      players[1].hand
        ..clear()
        ..addAll([
          const DominoTile(6, 4),
          const DominoTile(4, 3),
          const DominoTile(2, 2),
        ]);

      // Player 0 plays 3 times (interleaved with Player 1 passes/draws/plays).
      expect(
        engine.placeTile(0, const DominoTile(6, 6), ChainEndSide.right),
        isTrue,
      );
      expect(engine.playStreaks['p0'], 1);
      expect(engine.lastActorStreak, 1);

      expect(
        engine.placeTile(1, const DominoTile(6, 4), ChainEndSide.right),
        isTrue,
      );
      expect(
        engine.placeTile(0, const DominoTile(5, 6), ChainEndSide.left),
        isTrue,
      );
      expect(engine.playStreaks['p0'], 2);

      expect(engine.drawFromBoneyard(1), const DominoTile(0, 0));
      expect(engine.playStreaks['p1'], 0);
      expect(engine.lastActorStreak, 0);

      expect(
        engine.placeTile(1, const DominoTile(4, 3), ChainEndSide.right),
        isTrue,
      );
      expect(
        engine.placeTile(0, const DominoTile(4, 5), ChainEndSide.left),
        isTrue,
      );
      expect(engine.playStreaks['p0'], 3);
      expect(engine.lastActorStreak, 3);

      // Force pass reset with empty boneyard.
      engine.boneyard.clear();
      engine.currentPlayerIndex = 1;
      players[1].hand
        ..clear()
        ..add(const DominoTile(0, 1));
      expect(engine.passTurn(1), isTrue);
      expect(engine.playStreaks['p1'], 0);
      expect(engine.lastActorStreak, 0);
    });

    testWidgets(
      'Open-end sum badge highlights multiples of 5, hand sort cycles, and pass triggers knock overlay',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final services = await buildServices();
        final players = makePlayers(2, mixDifficulties: false);
        final engine = DominoesEngine(players: players, allFivesEnabled: true);
        engine.currentPlayerIndex = 0;
        engine.boneyard.clear();
        engine.boardChain.add(
          const PlacedDomino(
            tile: DominoTile(2, 3),
            displayLeft: 2,
            displayRight: 3,
            placedBy: 'p0',
          ),
        );
        engine.leftEnd = 2;
        engine.rightEnd = 3;
        // Player 0 has no matching tiles -> PASS button visible.
        players[0].hand
          ..clear()
          ..addAll([const DominoTile(0, 1), const DominoTile(5, 6)]);
        // Ensure Player 1 has a disjoint tile (no duplicate [2|3]).
        players[1].hand
          ..clear()
          ..addAll([const DominoTile(0, 4), const DominoTile(3, 6)]);

        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              players: players,
              profileService: services.profileService,
              initialEngine: engine,
              initialPrivacyCurtain: false,
              allFivesEnabled: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('board_open_sum_badge')),
          findsOneWidget,
        );
        expect(find.text('Σ 5 🔥'), findsOneWidget);

        final sortBtn = find.byKey(const ValueKey('hand_sort_button'));
        expect(find.text('🔀 ORDER'), findsOneWidget);
        await tester.tap(sortBtn);
        await tester.pumpAndSettle();
        expect(find.text('🔀 PLAYABLE'), findsOneWidget);
        await tester.tap(sortBtn);
        await tester.pumpAndSettle();
        expect(find.text('🔀 PIPS'), findsOneWidget);

        // Pass triggers bounded knock ripple overlay and settles cleanly.
        await tester.tap(find.text('PASS'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          find.byKey(const ValueKey('table_knock_overlay')),
          findsOneWidget,
        );

        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('table_knock_overlay')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Neon Boss Gauntlet launches Stage 1/3, conquers Stage 3/3 locally without mutating profile, and opens forfeit deck',
      (tester) async {
        final services = await buildServices();
        await tester.pumpWidget(
          MaterialApp(
            theme: VibeTheme.darkTheme,
            home: DominoesModeSelectorScreen(
              profileService: services.profileService,
              onSelectPartyRoom: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final startGauntlet = find.byKey(
          const ValueKey('start_boss_gauntlet_button'),
        );
        await tester.scrollUntilVisible(
          startGauntlet,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(startGauntlet);
        await tester.pumpAndSettle();
        await tester.tap(startGauntlet);
        await tester.pumpAndSettle();
        expect(find.text('⚔️ BOSS 1/3'), findsOneWidget);

        // Jump to final boss Stage 3/3 with guaranteed winning tile [5|5].
        final bossPlayers = [
          DominoPlayer(id: 'local_0', name: 'Hero', avatarId: 'cyber_fox'),
          DominoPlayer(
            id: 'boss_2',
            name: 'KingNova',
            avatarId: 'party_king',
            isBot: true,
            botDifficulty: BotDifficulty.tacticalPro,
          ),
        ];
        final bossEngine = DominoesEngine(
          players: bossPlayers,
          allFivesEnabled: true,
          capicuaEnabled: true,
        );
        bossEngine.currentPlayerIndex = 0;
        bossEngine.boneyard.clear();
        bossPlayers[0].hand
          ..clear()
          ..add(const DominoTile(5, 5));
        bossPlayers[1].hand
          ..clear()
          ..add(const DominoTile(6, 4));

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('stage_3_app'),
            theme: VibeTheme.darkTheme,
            home: DominoesBoardScreen.passAndPlay(
              key: const ValueKey('boss_stage_3'),
              players: bossPlayers,
              profileService: services.profileService,
              initialEngine: bossEngine,
              initialPrivacyCurtain: false,
              allFivesEnabled: true,
              capicuaEnabled: true,
              gauntletStageIndex: 2,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('⚔️ BOSS 3/3'), findsOneWidget);

        final winTile = find.descendant(
          of: find.byKey(const ValueKey('table_seat_bottom')),
          matching: find.byType(Draggable<DominoTile>),
        );
        await tester.tap(winTile.first);
        await tester.pumpAndSettle();

        expect(find.text('👑 GAUNTLET CONQUERED!'), findsOneWidget);
        final progress = await DominoBossGauntlet.loadProgress(services.prefs);
        expect(progress.crowns, 1);
        expect(progress.bestStage, 3);
        expect(services.profileService.profile.globalLifetimePoints, 0);

        final forfeitBtn = find.byKey(
          const ValueKey('round_end_forfeit_button'),
        );
        await tester.ensureVisible(forfeitBtn);
        await tester.tap(forfeitBtn);
        await tester.pumpAndSettle();
        expect(find.text("Loser's Neon Forfeit Deck"), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
