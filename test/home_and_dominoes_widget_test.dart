import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_deck/games/charades_game.dart';
import 'package:vibe_deck/games/never_have_i_ever_game.dart';
import 'package:vibe_deck/games/trivia_game.dart';
import 'package:vibe_deck/main.dart';
import 'package:vibe_deck/services/deck_manager_service.dart';
import 'package:vibe_deck/services/firebase_party_service.dart';
import 'package:vibe_deck/services/profile_storage_service.dart';
import 'package:vibe_deck/widgets/ad_banner_slot.dart';

void main() {
  Future<
    ({ProfileStorageService profileService, DeckManagerService deckManager})
  >
  buildServices() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final profileService = ProfileStorageService(prefs);
    final deckManager = DeckManagerService(
      prefs,
      builtInDecks: [
        ...CharadesGame.builtInDecks,
        ...NeverHaveIEverGame.builtInDecks,
        ...TriviaGame.builtInDecks,
      ],
    );
    return (profileService: profileService, deckManager: deckManager);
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
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Player 1'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);

      expect(find.text('Dominoes'), findsOneWidget);
      expect(find.text('PLAYABLE'), findsOneWidget);
      expect(find.text('Charades'), findsOneWidget);
      expect(find.text('Never Have I Ever'), findsOneWidget);
      expect(find.text('Trivia'), findsOneWidget);
      expect(find.text('Locked'), findsNWidgets(3));
      expect(find.text('+ Coming Soon'), findsOneWidget);

      expect(find.text('HOST PARTY ROOM'), findsOneWidget);
      expect(find.text('JOIN BY CODE'), findsOneWidget);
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
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dominoes'));
    await tester.pumpAndSettle();

    expect(find.text('Pass & Play (1 Phone)'), findsOneWidget);
    expect(find.text('Party Room (Online)'), findsOneWidget);

    await tester.tap(find.text('START PASS & PLAY'));
    await tester.pumpAndSettle();

    expect(find.text('PLAY FIRST TILE'), findsOneWidget);
    expect(find.text('BONEYARD: 14'), findsOneWidget);
    expect(find.byType(AdBannerSlot), findsNothing);
  });
}
