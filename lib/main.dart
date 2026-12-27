import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'games/charades_game.dart';
import 'games/dominoes_game.dart';
import 'games/never_have_i_ever_game.dart';
import 'games/trivia_game.dart';
import 'screens/home_hub_screen.dart';
import 'screens/vibe_loading_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/ad_manager.dart';
import 'services/deck_manager_service.dart';
import 'services/device_vault_service.dart';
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

  final deviceVault = DeviceVaultService(
    PlatformDeviceVaultBackend(fallbackPrefs: prefs),
  );
  final profileService = ProfileStorageService(prefs, deviceVault: deviceVault);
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
    this.skipIntro = false,
  });

  final ProfileStorageService profileService;
  final DeckManagerService deckManager;
  final FirebasePartyService partyService;
  final bool skipIntro;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VibeDeck',
      debugShowCheckedModeBanner: false,
      theme: VibeTheme.darkTheme,
      home: skipIntro
          ? HomeHubScreen(
              profileService: profileService,
              deckManager: deckManager,
              partyService: partyService,
            )
          : VibeBootGate(
              profileService: profileService,
              deckManager: deckManager,
              partyService: partyService,
            ),
    );
  }
}

enum _BootStage { loading, welcome, hub }

/// Coordinates the animated loading screen, hardware device-vault check, and
/// Welcome onboarding/recovery screen before entering the Home Hub.
class VibeBootGate extends StatefulWidget {
  const VibeBootGate({
    super.key,
    required this.profileService,
    required this.deckManager,
    required this.partyService,
    this.loadingDuration = const Duration(milliseconds: 1700),
  });

  final ProfileStorageService profileService;
  final DeckManagerService deckManager;
  final FirebasePartyService partyService;
  final Duration loadingDuration;

  @override
  State<VibeBootGate> createState() => _VibeBootGateState();
}

class _VibeBootGateState extends State<VibeBootGate> {
  _BootStage _stage = _BootStage.loading;
  OnboardingStatus? _onboardingStatus;
  bool _loadingFinished = false;
  bool _autoLaunchSoloBots = false;

  @override
  void initState() {
    super.initState();
    _checkDeviceVault();
  }

  Future<void> _checkDeviceVault() async {
    final status = await widget.profileService.checkOnboardingState();
    if (!mounted) return;
    setState(() {
      _onboardingStatus = status;
    });
    _maybeAdvanceToWelcome();
  }

  void _onLoadingFinished() {
    _loadingFinished = true;
    _maybeAdvanceToWelcome();
  }

  void _maybeAdvanceToWelcome() {
    if (!_loadingFinished || _onboardingStatus == null) return;
    if (!mounted || _stage != _BootStage.loading) return;
    setState(() {
      _stage = _BootStage.welcome;
    });
  }

  void _enterHub({bool quickSoloBots = false}) {
    setState(() {
      _autoLaunchSoloBots = quickSoloBots;
      _stage = _BootStage.hub;
    });
  }

  @override
  Widget build(BuildContext context) {
    return switch (_stage) {
      _BootStage.loading => VibeLoadingScreen(
        duration: widget.loadingDuration,
        onFinished: _onLoadingFinished,
      ),
      _BootStage.welcome => WelcomeScreen(
        onboardingStatus: _onboardingStatus!,
        profileService: widget.profileService,
        onContinueToHub: () => _enterHub(),
        onQuickSoloBots: () => _enterHub(quickSoloBots: true),
      ),
      _BootStage.hub => _HubWithOptionalQuickStart(
        profileService: widget.profileService,
        deckManager: widget.deckManager,
        partyService: widget.partyService,
        autoLaunchSoloBots: _autoLaunchSoloBots,
      ),
    };
  }
}

class _HubWithOptionalQuickStart extends StatefulWidget {
  const _HubWithOptionalQuickStart({
    required this.profileService,
    required this.deckManager,
    required this.partyService,
    required this.autoLaunchSoloBots,
  });

  final ProfileStorageService profileService;
  final DeckManagerService deckManager;
  final FirebasePartyService partyService;
  final bool autoLaunchSoloBots;

  @override
  State<_HubWithOptionalQuickStart> createState() =>
      _HubWithOptionalQuickStartState();
}

class _HubWithOptionalQuickStartState
    extends State<_HubWithOptionalQuickStart> {
  bool _launched = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoLaunchSoloBots && !_launched) {
      _launched = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        DominoesGame.openQuickSoloVsBots(
          context,
          profileService: widget.profileService,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return HomeHubScreen(
      profileService: widget.profileService,
      deckManager: widget.deckManager,
      partyService: widget.partyService,
    );
  }
}
