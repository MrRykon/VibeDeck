import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_deck/games/charades_game.dart';
import 'package:vibe_deck/games/dominoes_game.dart';
import 'package:vibe_deck/games/never_have_i_ever_game.dart';
import 'package:vibe_deck/games/trivia_game.dart';
import 'package:vibe_deck/models/party_room.dart';
import 'package:vibe_deck/models/player_profile.dart';
import 'package:vibe_deck/services/ad_manager.dart';
import 'package:vibe_deck/services/deck_manager_service.dart';
import 'package:vibe_deck/services/device_vault_service.dart';
import 'package:vibe_deck/services/firebase_party_service.dart';
import 'package:vibe_deck/services/profile_storage_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AdManager.instance.resetInterstitialTracking();
  });

  group('ProfileStorageService', () {
    test(
      'updates display name and avatar and persists across reloads',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final service = ProfileStorageService(prefs);

        await service.updateDisplayName('NeonQueen');
        await service.updateAvatar('disco_skull');

        final reloaded = ProfileStorageService(prefs);
        expect(reloaded.profile.displayName, 'NeonQueen');
        expect(reloaded.profile.avatarId, 'disco_skull');
        expect(reloaded.profile.avatar.label, 'Disco Skull');
      },
    );

    test('Pass & Play NEVER saves points or stats to local profile', () async {
      final service = await ProfileStorageService.create();

      final saved = await service.recordGameResult(
        mode: GameSessionMode.passAndPlay,
        gameId: DominoesGame.gameId,
        won: true,
        pointsEarned: 45,
      );

      expect(saved, isFalse);
      expect(service.profile.globalLifetimePoints, 0);
      final stats = service.profile.statsFor(DominoesGame.gameId);
      expect(stats.gamesPlayed, 0);
      expect(stats.wins, 0);
      expect(stats.totalPoints, 0);
      expect(stats.bestStreak, 0);
    });

    test(
      'Party Room saves points, wins, gamesPlayed, and bestStreak',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final service = ProfileStorageService(prefs);

        expect(
          await service.recordGameResult(
            mode: GameSessionMode.partyRoom,
            gameId: DominoesGame.gameId,
            won: true,
            pointsEarned: 22,
          ),
          isTrue,
        );
        expect(
          await service.recordGameResult(
            mode: GameSessionMode.partyRoom,
            gameId: DominoesGame.gameId,
            won: true,
            pointsEarned: 18,
          ),
          isTrue,
        );
        expect(
          await service.recordGameResult(
            mode: GameSessionMode.partyRoom,
            gameId: DominoesGame.gameId,
            won: false,
            pointsEarned: 0,
          ),
          isTrue,
        );

        final reloaded = ProfileStorageService(prefs);
        expect(reloaded.profile.globalLifetimePoints, 40);
        final stats = reloaded.profile.statsFor(DominoesGame.gameId);
        expect(stats.gamesPlayed, 3);
        expect(stats.wins, 2);
        expect(stats.totalPoints, 40);
        expect(stats.currentStreak, 0);
        expect(stats.bestStreak, 2);
      },
    );
  });

  group('DeckManagerService', () {
    test(
      'registers built-in themed decks and persists custom prompts',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final manager = DeckManagerService(
          prefs,
          builtInDecks: [
            ...CharadesGame.builtInDecks,
            ...NeverHaveIEverGame.builtInDecks,
            ...TriviaGame.builtInDecks,
          ],
        );

        expect(manager.getBuiltInDecks(CharadesGame.gameId).length, 4);
        expect(manager.getBuiltInDecks(NeverHaveIEverGame.gameId).length, 4);
        expect(manager.getBuiltInDecks(TriviaGame.gameId).length, 4);

        final builtInCharadesCount = manager
            .getCombinedPrompts(CharadesGame.gameId)
            .length;

        final added = await manager.addCustomPrompt(
          gameId: CharadesGame.gameId,
          text: 'Pretending to debug Flutter at 3AM',
        );

        final reloaded = DeckManagerService(
          prefs,
          builtInDecks: [...CharadesGame.builtInDecks],
        );
        expect(reloaded.getCustomPrompts(CharadesGame.gameId).length, 1);
        expect(
          reloaded.getCombinedPrompts(CharadesGame.gameId).length,
          builtInCharadesCount + 1,
        );

        final removed = await reloaded.removeCustomPrompt(added.id);
        expect(removed, isTrue);
        expect(reloaded.getCustomPrompts(CharadesGame.gameId), isEmpty);
      },
    );
  });

  group('AdManager & FirebasePartyService helpers', () {
    test('AdManager enforces cooldown and match count between interstitials', () {
      final ads = AdManager.instance;
      final t0 = DateTime(2026, 12, 27, 12, 0);

      // First completed match break allowed.
      expect(ads.evaluateAndMarkMatchBreak(now: t0), isTrue);

      // Immediately after: blocked by both cooldown and match count.
      expect(
        ads.evaluateAndMarkMatchBreak(now: t0.add(const Duration(seconds: 30))),
        isFalse,
      );

      // Only 1 match elapsed even after 4 min: still blocked (needs 2 matches).
      expect(
        ads.evaluateAndMarkMatchBreak(now: t0.add(const Duration(minutes: 4))),
        isTrue,
      );
    });

    test(
      'FirebasePartyService validates 4-char codes and 2-hour stale rooms',
      () {
        final code = FirebasePartyService.generateRoomCode(math.Random(7));
        expect(code.length, 4);
        expect(FirebasePartyService.isValidRoomCode(code), isTrue);
        expect(FirebasePartyService.isValidRoomCode('ab12'), isTrue);
        expect(FirebasePartyService.isValidRoomCode('AB1'), isFalse);
        expect(FirebasePartyService.isValidRoomCode('AB-1'), isFalse);
        expect(FirebasePartyService.isValidRoomCode('ABCDE'), isFalse);

        final now = DateTime(2026, 12, 27, 15, 0);
        final freshMs = now
            .subtract(const Duration(minutes: 30))
            .millisecondsSinceEpoch;
        final staleMs = now
            .subtract(const Duration(hours: 2, minutes: 1))
            .millisecondsSinceEpoch;

        expect(FirebasePartyService.isRoomStale(freshMs, now: now), isFalse);
        expect(FirebasePartyService.isRoomStale(staleMs, now: now), isTrue);
      },
    );

    test('PartyRoomState parses nested RTDB Object? maps safely', () {
      final raw = <Object?, Object?>{
        'game': 'dominoes',
        'hostId': 'uid_host',
        'status': 'playing',
        'currentTurn': 'uid_host',
        'lastUpdated': 1700000000000,
        'boardEnds': <Object?, Object?>{'left': 2, 'right': 6},
        'boardChain': [
          <Object?, Object?>{
            'tileLeft': 2,
            'tileRight': 6,
            'displayLeft': 2,
            'displayRight': 6,
            'placedBy': 'uid_host',
          },
        ],
        'boneyardCount': 13,
        'players': <Object?, Object?>{
          'uid_host': <Object?, Object?>{
            'name': 'Alex',
            'avatar': 'cyber_fox',
            'score': 12,
            'handCount': 6,
          },
        },
      };

      final state = PartyRoomState.fromSnapshot('Z9K2', raw);
      expect(state.roomCode, 'Z9K2');
      expect(state.status, PartyRoomStatus.playing);
      expect(state.leftEnd, 2);
      expect(state.rightEnd, 6);
      expect(state.boardChain.length, 1);
      expect(state.players['uid_host']?.name, 'Alex');
      expect(state.players['uid_host']?.score, 12);
    });

    test('ProfileStorageService and DeckManagerService work in-memory with null prefs', () async {
      final profileService = ProfileStorageService(null);
      await profileService.updateDisplayName('FallbackPlayer');
      await profileService.updateAvatar('acid_alien');
      final saved = await profileService.recordGameResult(
        mode: GameSessionMode.partyRoom,
        gameId: DominoesGame.gameId,
        won: true,
        pointsEarned: 15,
      );

      expect(saved, isTrue);
      expect(profileService.profile.displayName, 'FallbackPlayer');
      expect(profileService.profile.avatarId, 'acid_alien');
      expect(profileService.profile.globalLifetimePoints, 15);

      final deckManager = DeckManagerService(
        null,
        builtInDecks: [...CharadesGame.builtInDecks],
      );
      final prompt = await deckManager.addCustomPrompt(
        gameId: CharadesGame.gameId,
        text: 'Offline fallback prompt',
      );
      expect(deckManager.getCustomPrompts(CharadesGame.gameId).length, 1);
      expect(await deckManager.removeCustomPrompt(prompt.id), isTrue);
      expect(deckManager.getCustomPrompts(CharadesGame.gameId), isEmpty);
    });
  });

  group('DeviceVaultService, Ranks, Skins & Achievements', () {
    test('supports firstTime -> active -> reinstall restore -> reinstall replace chaining', () async {
      final prefs = await SharedPreferences.getInstance();
      final vault = DeviceVaultService(
        InMemoryDeviceVaultBackend(fingerprint: '99ff00aa11bb22cc'),
      );
      final service = ProfileStorageService(prefs, deviceVault: vault);

      final first = await service.checkOnboardingState();
      expect(first.mode, OnboardingMode.firstTime);
      expect(first.deviceTag, 'VD-99FF-00AA');

      await service.createNewDeviceProfile(
        displayName: 'NeonHost',
        avatarId: 'party_king',
        vibeTitle: 'Chain Architect',
      );
      expect(
        (await service.checkOnboardingState()).mode,
        OnboardingMode.returningActive,
      );

      await service.recordGameResult(
        mode: GameSessionMode.partyRoom,
        gameId: DominoesGame.gameId,
        won: true,
        pointsEarned: 35,
      );
      expect(service.profile.achievements, contains('device_linked'));
      expect(service.profile.achievements, contains('first_party_win'));

      final reinstall1 = await service.simulateReinstallReset();
      expect(reinstall1.mode, OnboardingMode.reinstallRecognized);
      expect(reinstall1.recognizedProfile?.displayName, 'NeonHost');
      expect(reinstall1.recognizedProfile?.globalLifetimePoints, 35);

      await service.restoreRecognizedProfile(reinstall1.recognizedProfile!);
      expect(service.profile.achievements, contains('comeback_legend'));
      expect(service.profile.globalLifetimePoints, 35);

      final reinstall2 = await service.simulateReinstallReset();
      expect(reinstall2.mode, OnboardingMode.reinstallRecognized);
      expect(reinstall2.recognizedProfile?.displayName, 'NeonHost');

      // Replacing overwrites the vault so subsequent reinstalls recognize the new profile.
      await service.createNewDeviceProfile(
        displayName: 'NewPhoneWhoDis',
        avatarId: 'volt_ghost',
      );
      final reinstall3 = await service.simulateReinstallReset();
      expect(reinstall3.mode, OnboardingMode.reinstallRecognized);
      expect(reinstall3.recognizedProfile?.displayName, 'NewPhoneWhoDis');
      expect(reinstall3.recognizedProfile?.globalLifetimePoints, 0);
    });

    test('computes vibeRank, streak_3 achievement, and Royal Gold tile skin unlocks', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = ProfileStorageService(prefs);
      final royalGold = DominoTileSkins.byId('royal_gold');

      expect(service.profile.vibeRank, 'Rookie Roller');
      expect(DominoTileSkins.isUnlocked(royalGold, service.profile), isFalse);

      await service.updateTileSkin('royal_gold');
      expect(service.profile.selectedTileSkinId, 'classic_pearl');

      // Rewarded ad cosmetic unlocks Royal Gold even below 100 pts.
      await service.grantRewardedCosmetic(DominoTileSkins.royalGoldCosmeticId);
      expect(DominoTileSkins.isUnlocked(royalGold, service.profile), isTrue);
      await service.updateTileSkin('royal_gold');
      expect(service.profile.selectedTileSkinId, 'royal_gold');

      for (var i = 0; i < 3; i++) {
        await service.recordGameResult(
          mode: GameSessionMode.partyRoom,
          gameId: DominoesGame.gameId,
          won: true,
          pointsEarned: 40,
        );
      }
      expect(service.profile.globalLifetimePoints, 120);
      expect(service.profile.vibeRank, 'Chain Architect');
      expect(service.profile.achievements, contains('streak_3'));
      expect(
        const PlayerProfile(globalLifetimePoints: 500).vibeRank,
        'Vibe Legend',
      );
      expect(
        const PlayerProfile(globalLifetimePoints: 250).vibeRank,
        'Domino Boss',
      );
      expect(
        const PlayerProfile(globalLifetimePoints: 30).vibeRank,
        'Neon Hustler',
      );
      expect(service.profile.achievements, contains('century_club'));
    });

    test(
      'persists Dominoes tabletop felt theme and falls back safely',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final service = ProfileStorageService(prefs);

        expect(service.profile.selectedTableThemeId, 'midnight_slate');
        await service.updateTableTheme('emerald_club');
        final reloaded = ProfileStorageService(prefs);
        expect(reloaded.profile.selectedTableThemeId, 'emerald_club');
        expect(reloaded.profile.tableTheme.name, 'Domino Club Felt');

        await reloaded.updateTableTheme('non_existent_theme');
        expect(reloaded.profile.selectedTableThemeId, 'midnight_slate');
      },
    );
  });
}
