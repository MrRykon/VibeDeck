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

  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance().timeout(
      const Duration(seconds: 3),
    );
  } catch (error) {
    debugPrint('SharedPreferences init fallback to in-memory: $error');
  }

  final profileService = ProfileStorageService(prefs);
  final deckManager = DeckManagerService(
    prefs,
    builtInDecks: [
      ...CharadesGame.builtInDecks,
      ...NeverHaveIEverGame.builtInDecks,
      ...TriviaGame.builtInDecks,
    ],
  );

  runApp(
    VibeDeckApp(
      profileService: profileService,
      deckManager: deckManager,
      partyService: FirebasePartyService.instance,
    ),
  );

  // Initialize AdMob and silent Firebase Anonymous Auth without blocking first frame.
  unawaited(AdManager.instance.initialize());
  unawaited(FirebasePartyService.instance.initializeAndSignInAnonymously());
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
