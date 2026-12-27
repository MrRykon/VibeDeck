import 'package:material_ui/material_ui.dart';

import '../models/prompt_deck.dart';
import '../theme/vibe_theme.dart';
import 'game_definition.dart';

/// Self-contained Never Have I Ever game module (locked for a future update).
abstract final class NeverHaveIEverGame {
  static const String gameId = 'never_have_i_ever';
  static const Color accentColor = VibeColors.hotMagenta;

  static const List<PromptDeck> builtInDecks = [
    PromptDeck(
      id: 'nhie_family',
      gameId: gameId,
      title: 'Family Night',
      description: 'Lighthearted confessions everyone can laugh at.',
      category: DeckThemeCategory.family,
      prompts: [
        GamePrompt(
          id: 'nh_fam_1',
          gameId: gameId,
          deckId: 'nhie_family',
          text: 'Never have I ever eaten dessert before dinner.',
        ),
        GamePrompt(
          id: 'nh_fam_2',
          gameId: gameId,
          deckId: 'nhie_family',
          text: 'Never have I ever forgotten someone’s name seconds after meeting them.',
        ),
        GamePrompt(
          id: 'nh_fam_3',
          gameId: gameId,
          deckId: 'nhie_family',
          text: 'Never have I ever waved back at someone waving behind me.',
        ),
        GamePrompt(
          id: 'nh_fam_4',
          gameId: gameId,
          deckId: 'nhie_family',
          text: 'Never have I ever blamed a board game loss on bad dice.',
        ),
      ],
    ),
    PromptDeck(
      id: 'nhie_party',
      gameId: gameId,
      title: 'Party Mix',
      description: 'Classic icebreakers for late-night hangouts.',
      category: DeckThemeCategory.party,
      prompts: [
        GamePrompt(
          id: 'nh_par_1',
          gameId: gameId,
          deckId: 'nhie_party',
          text: 'Never have I ever stayed up past sunrise playing games.',
        ),
        GamePrompt(
          id: 'nh_par_2',
          gameId: gameId,
          deckId: 'nhie_party',
          text:
              'Never have I ever sung karaoke like I was headlining a stadium.',
        ),
        GamePrompt(
          id: 'nh_par_3',
          gameId: gameId,
          deckId: 'nhie_party',
          text: 'Never have I ever texted the wrong group chat.',
        ),
        GamePrompt(
          id: 'nh_par_4',
          gameId: gameId,
          deckId: 'nhie_party',
          text: 'Never have I ever ordered food while already standing in a kitchen.',
        ),
      ],
    ),
    PromptDeck(
      id: 'nhie_spicy',
      gameId: gameId,
      title: 'Spicy Hot',
      description: 'Cheeky plot twists for brave adult party nights.',
      category: DeckThemeCategory.spicy,
      prompts: [
        GamePrompt(
          id: 'nh_spi_1',
          gameId: gameId,
          deckId: 'nhie_spicy',
          text: 'Never have I ever snooped through a friend’s old photos.',
        ),
        GamePrompt(
          id: 'nh_spi_2',
          gameId: gameId,
          deckId: 'nhie_spicy',
          text: 'Never have I ever ghosted a text just to avoid awkward small talk.',
        ),
        GamePrompt(
          id: 'nh_spi_3',
          gameId: gameId,
          deckId: 'nhie_spicy',
          text: 'Never have I ever lied about liking a song on someone’s playlist.',
        ),
        GamePrompt(
          id: 'nh_spi_4',
          gameId: gameId,
          deckId: 'nhie_spicy',
          text:
              'Never have I ever rehearsed a dramatic comeback in the shower.',
        ),
      ],
    ),
    PromptDeck(
      id: 'nhie_travel',
      gameId: gameId,
      title: 'Travel Tales',
      description: 'Road trips, missed flights, and vacation detours.',
      category: DeckThemeCategory.popCulture,
      prompts: [
        GamePrompt(
          id: 'nh_trv_1',
          gameId: gameId,
          deckId: 'nhie_travel',
          text:
              'Never have I ever packed way too many shoes for a weekend trip.',
        ),
        GamePrompt(
          id: 'nh_trv_2',
          gameId: gameId,
          deckId: 'nhie_travel',
          text: 'Never have I ever sprinted through an airport gate.',
        ),
        GamePrompt(
          id: 'nh_trv_3',
          gameId: gameId,
          deckId: 'nhie_travel',
          text: 'Never have I ever gotten lost even with GPS shouting directions.',
        ),
        GamePrompt(
          id: 'nh_trv_4',
          gameId: gameId,
          deckId: 'nhie_travel',
          text: 'Never have I ever slept straight through a scenic view.',
        ),
      ],
    ),
  ];

  static VibeGameDefinition definition({VoidCallback? onOpen}) {
    return VibeGameDefinition(
      id: gameId,
      title: 'Never Have I Ever',
      tagline: 'Confessions, gasps, and bold reveals.',
      accentColor: accentColor,
      icon: Icons.local_fire_department_rounded,
      isLocked: true,
      playerCountLabel: '2–10 Players',
      rulesSummary:
          'Flip through themed decks from Family to Spicy, count down your '
          'streak, and mix in your own saved custom prompts.',
      builtInDecks: builtInDecks,
      onOpen: onOpen,
    );
  }
}
