import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_deck/games/charades_game.dart';
import 'package:vibe_deck/games/dominoes_game.dart';
import 'package:vibe_deck/games/never_have_i_ever_game.dart';
import 'package:vibe_deck/games/trivia_game.dart';
import 'package:vibe_deck/main.dart';
import 'package:vibe_deck/models/player_profile.dart';
import 'package:vibe_deck/services/deck_manager_service.dart';
import 'package:vibe_deck/services/device_vault_service.dart';
import 'package:vibe_deck/services/firebase_party_service.dart';
import 'package:vibe_deck/services/profile_storage_service.dart';
import 'package:vibe_deck/widgets/ad_banner_slot.dart';

void main() {
  Future<
    ({
      ProfileStorageService profileService,
      DeckManagerService deckManager,
      DeviceVaultService deviceVault,
    })
  >
  buildServices({InMemoryDeviceVaultBackend? backend}) async {
    SharedPreferences.setMockInitialValues({});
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
      profileService: profileService,
      deckManager: deckManager,
      deviceVault: deviceVault,
    );
  }

  testWidgets(
    'Home Hub displays profile top bar, lineup, quick actions, and banner ad',
    (tester) async {
      final services = await buildServices();

      await tester.pumpWidget(
        VibeDeckApp(
          profileService: services.profileService,
          deckManager: services.deckManager,
          partyService: FirebasePartyService.instance,
          skipIntro: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Player 1'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);

      expect(find.text('Dominoes'), findsOneWidget);
      expect(find.text('Chess'), findsOneWidget);
      expect(find.text('PLAYABLE'), findsNWidgets(2));
      expect(find.text('Charades'), findsOneWidget);
      expect(find.text('Never Have I Ever'), findsOneWidget);
      expect(find.text('Trivia'), findsOneWidget);
      expect(find.text('Locked'), findsNWidgets(3));
      expect(find.text('+ Coming Soon'), findsOneWidget);

      expect(find.text('HOST PARTY ROOM'), findsOneWidget);
      expect(find.text('JOIN BY CODE'), findsOneWidget);
      expect(find.text('🎡 VIBE SPIN'), findsOneWidget);
      expect(find.byType(AdBannerSlot), findsOneWidget);
    },
  );

  testWidgets(
    'Tapping profile top bar opens Profile & Stats and updates player name',
    (tester) async {
      final services = await buildServices();

      await tester.pumpWidget(
        VibeDeckApp(
          profileService: services.profileService,
          deckManager: services.deckManager,
          partyService: FirebasePartyService.instance,
          skipIntro: true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tap for Profile & Stats'));
      await tester.pumpAndSettle();

      expect(find.text('Profile & Stats'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'VibeKing');
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Dominoes Stats'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Dominoes Stats'), findsOneWidget);

      expect(services.profileService.profile.displayName, 'VibeKing');

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('VibeKing'), findsOneWidget);
    },
  );

  testWidgets('Starting Pass & Play Dominoes opens board with zero Banner Ad', (
    tester,
  ) async {
    final services = await buildServices();

    await tester.pumpWidget(
      VibeDeckApp(
        profileService: services.profileService,
        deckManager: services.deckManager,
        partyService: FirebasePartyService.instance,
        skipIntro: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dominoes'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Pass & Play (1 Phone)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pass & Play (1 Phone)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Party Room (Online)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Party Room (Online)'), findsOneWidget);

    final startBtn = find.text('START PASS & PLAY');
    await tester.scrollUntilVisible(
      startBtn,
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(startBtn);
    await tester.tap(startBtn);
    await tester.pumpAndSettle();

    expect(find.text('PLAY FIRST TILE'), findsOneWidget);
    expect(find.text('BONEYARD: 14'), findsOneWidget);
    expect(find.byType(AdBannerSlot), findsNothing);
  });

  testWidgets(
    'First-time launch plays Loading screen then Welcome profile setup',
    (tester) async {
      final services = await buildServices();

      await tester.pumpWidget(
        VibeDeckApp(
          profileService: services.profileService,
          deckManager: services.deckManager,
          partyService: FirebasePartyService.instance,
        ),
      );

      expect(find.text('DEVICE-LINKED • NON-TRANSFERABLE'), findsOneWidget);
      await tester.pumpAndSettle();

      expect(find.text('CREATE DEVICE PROFILE'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'CyberAce');
      final createBtn = find.text('CREATE DEVICE PROFILE');
      await tester.ensureVisible(createBtn);
      await tester.tap(createBtn);
      await tester.pumpAndSettle();

      expect(find.text('CyberAce'), findsOneWidget);
      expect(find.text('HOST PARTY ROOM'), findsOneWidget);
      expect(services.profileService.profile.displayName, 'CyberAce');
    },
  );

  testWidgets(
    'Reinstall recognizes device profile and restores old profile with points',
    (tester) async {
      final services = await buildServices();
      await services.profileService.createNewDeviceProfile(
        displayName: 'CyberAce',
        avatarId: 'cyber_fox',
      );
      await services.profileService.recordGameResult(
        mode: GameSessionMode.partyRoom,
        gameId: DominoesGame.gameId,
        won: true,
        pointsEarned: 55,
      );

      await services.profileService.simulateReinstallReset();

      await tester.pumpWidget(
        VibeDeckApp(
          profileService: services.profileService,
          deckManager: services.deckManager,
          partyService: FirebasePartyService.instance,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DEVICE RECOGNIZED!'), findsOneWidget);
      final restoreBtn = find.text('USE OLD PROFILE (CYBERACE)');
      expect(restoreBtn, findsOneWidget);
      await tester.ensureVisible(restoreBtn);
      await tester.tap(restoreBtn);
      await tester.pumpAndSettle();

      expect(find.text('CyberAce'), findsOneWidget);
      expect(find.text('55'), findsOneWidget);
      expect(
        services.profileService.profile.achievements,
        contains('comeback_legend'),
      );
    },
  );

  testWidgets(
    'Reinstall can replace old device profile and subsequent reinstall recognizes the new one',
    (tester) async {
      final services = await buildServices();
      await services.profileService.createNewDeviceProfile(
        displayName: 'CyberAce',
        avatarId: 'cyber_fox',
      );
      await services.profileService.recordGameResult(
        mode: GameSessionMode.partyRoom,
        gameId: DominoesGame.gameId,
        won: true,
        pointsEarned: 40,
      );

      await services.profileService.simulateReinstallReset();

      await tester.pumpWidget(
        VibeDeckApp(
          profileService: services.profileService,
          deckManager: services.deckManager,
          partyService: FirebasePartyService.instance,
        ),
      );
      await tester.pumpAndSettle();

      final newProfileBtn = find.text('CREATE NEW PROFILE (REPLACES OLD)');
      await tester.ensureVisible(newProfileBtn);
      await tester.tap(newProfileBtn);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'FreshVibe');
      final replaceBtn = find.text('REPLACE WITH NEW PROFILE');
      await tester.ensureVisible(replaceBtn);
      await tester.tap(replaceBtn);
      await tester.pumpAndSettle();

      expect(find.text('FreshVibe'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(services.profileService.profile.displayName, 'FreshVibe');
      expect(services.profileService.profile.globalLifetimePoints, 0);

      // Next reinstall should recognize FreshVibe, not CyberAce.
      final nextStatus = await services.profileService.simulateReinstallReset();
      expect(nextStatus.mode, OnboardingMode.reinstallRecognized);
      expect(nextStatus.recognizedProfile?.displayName, 'FreshVibe');
      expect(nextStatus.recognizedProfile?.globalLifetimePoints, 0);
    },
  );

  testWidgets(
    'Vibe Spin wheel opens from Home Hub and completes bounded spin',
    (tester) async {
      final services = await buildServices();

      await tester.pumpWidget(
        VibeDeckApp(
          profileService: services.profileService,
          deckManager: services.deckManager,
          partyService: FirebasePartyService.instance,
          skipIntro: true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('🎡 VIBE SPIN'));
      await tester.pumpAndSettle();

      expect(find.text('SPIN THE VIBE WHEEL!'), findsOneWidget);
      await tester.tap(find.text('SPIN THE VIBE WHEEL!'));
      await tester.pumpAndSettle();

      // After spin finishes, button resets and a winner description card is displayed.
      expect(find.text('SPIN THE VIBE WHEEL!'), findsOneWidget);
    },
  );

  testWidgets(
    '4-player Dominoes seats 1 player per side with zero overflow on 360x780',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final services = await buildServices();
      final players = [
        DominoPlayer(id: 'p0', name: 'Bottom', avatarId: 'cyber_fox'),
        DominoPlayer(id: 'p1', name: 'Left', avatarId: 'disco_skull'),
        DominoPlayer(id: 'p2', name: 'Top', avatarId: 'acid_alien'),
        DominoPlayer(id: 'p3', name: 'Right', avatarId: 'party_king'),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: DominoesBoardScreen.passAndPlay(
            players: players,
            profileService: services.profileService,
            initialPrivacyCurtain: false,
            teamModeEnabled: true,
            targetScore: 100,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('table_seat_bottom')), findsOneWidget);
      expect(find.byKey(const ValueKey('table_seat_left')), findsOneWidget);
      expect(find.byKey(const ValueKey('table_seat_top')), findsOneWidget);
      expect(find.byKey(const ValueKey('table_seat_right')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Placing a domino animates a flying tile before snapping onto the chain',
    (tester) async {
      final services = await buildServices();
      final players = [
        DominoPlayer(id: 'p0', name: 'Alice', avatarId: 'cyber_fox'),
        DominoPlayer(id: 'p1', name: 'Bob', avatarId: 'vibe_bot'),
      ];
      final engine = DominoesEngine(players: players);
      engine.currentPlayerIndex = 0;
      players[0].hand
        ..clear()
        ..add(const DominoTile(6, 6));

      await tester.pumpWidget(
        MaterialApp(
          home: DominoesBoardScreen.passAndPlay(
            players: players,
            profileService: services.profileService,
            initialEngine: engine,
            initialPrivacyCurtain: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PLAY FIRST TILE'), findsOneWidget);
      final bottomSeat = find.byKey(const ValueKey('table_seat_bottom'));
      final tileDraggable = find.descendant(
        of: bottomSeat,
        matching: find.byType(Draggable<DominoTile>),
      );
      await tester.tap(tileDraggable.first);
      await tester.pump(const Duration(milliseconds: 120));

      // Proves the tile flies smoothly across the tabletop instead of playing instantly.
      expect(find.byKey(const ValueKey('flying_domino_tile')), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('flying_domino_tile')), findsNothing);
      expect(find.text('PLAY FIRST TILE'), findsNothing);
    },
  );

  testWidgets('Party Host Toolkit Who Goes 1st sheet picks a starting player', (
    tester,
  ) async {
    final services = await buildServices();

    await tester.pumpWidget(
      VibeDeckApp(
        profileService: services.profileService,
        deckManager: services.deckManager,
        partyService: FirebasePartyService.instance,
        skipIntro: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('⚡ WHO GOES 1ST?'));
    await tester.pumpAndSettle();

    expect(find.text('👑 PICK 1ST PLAYER'), findsOneWidget);
    await tester.tap(find.text('👑 PICK 1ST PLAYER'));
    await tester.pumpAndSettle();

    expect(find.textContaining('GOES FIRST!'), findsOneWidget);
  });
}
