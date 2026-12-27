import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'games/charades_game.dart';
import 'games/never_have_i_ever_game.dart';
import 'games/trivia_game.dart';
import 'screens/home_hub_screen.dart';
import 'services/ad_manager.dart';
import 'services/deck_manager_service.dart';
import 'services/firebase_party_service.dart';
import 'services/profile_storage_service.dart';
import 'theme/vibe_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  // Initialize Google AdMob (safe no-op on desktop/tests).
  await AdManager.instance.initialize();

  // Silently sign in anonymously with Firebase (zero login screens).
  // Non-blocking so offline Pass & Play launches instantaneously.
  unawaited(FirebasePartyService.instance.initializeAndSignInAnonymously());

  runApp(
    VibeDeckApp(
      profileService: profileService,
      deckManager: deckManager,
      partyService: FirebasePartyService.instance,
    ),
  );
}

/// Root VibeDeck application widget.
class VibeDeckApp extends StatelessWidget {
  const VibeDeckApp({
    super.key,
    required this.profileService,
    required this.deckManager,
    required this.partyService,
  });

  final ProfileStorageService profileService;
  final DeckManagerService deckManager;
  final FirebasePartyService partyService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VibeDeck',
      debugShowCheckedModeBanner: false,
      theme: VibeTheme.darkTheme,
      home: HomeHubScreen(
        profileService: profileService,
        deckManager: deckManager,
        partyService: partyService,
      ),
    );
  }
}
