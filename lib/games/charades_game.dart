import 'package:material_ui/material_ui.dart';

import '../models/prompt_deck.dart';
import '../theme/vibe_theme.dart';
import 'game_definition.dart';

/// Self-contained Charades game module (currently locked for a future update).
///
/// Built-in themed decks are already wired into `DeckManagerService` so players
/// can add custom local prompts right away and jump in once unlocked.
abstract final class CharadesGame {
  static const String gameId = 'charades';
  static const Color accentColor = VibeColors.acidLime;

  static const List<PromptDeck> builtInDecks = [
    PromptDeck(
      id: 'charades_family',
      gameId: gameId,
      title: 'Family Fun',
      description: 'Safe, silly, high-energy prompts for every generation.',
      category: DeckThemeCategory.family,
      prompts: [
        GamePrompt(
          id: 'ch_fam_1',
          gameId: gameId,
          deckId: 'charades_family',
          text: 'Walking a stubborn dog',
        ),
        GamePrompt(
          id: 'ch_fam_2',
          gameId: gameId,
          deckId: 'charades_family',
          text: 'Baking a giant pizza',
        ),
        GamePrompt(
          id: 'ch_fam_3',
          gameId: gameId,
          deckId: 'charades_family',
          text: 'Slipping on a banana peel',
        ),
        GamePrompt(
          id: 'ch_fam_4',
          gameId: gameId,
          deckId: 'charades_family',
          text: 'Riding a roller coaster',
        ),
      ],
    ),
    PromptDeck(
      id: 'charades_party',
      gameId: gameId,
      title: 'Party Chaos',
      description: 'Wild reactions and dramatic group-night moments.',
      category: DeckThemeCategory.party,
      prompts: [
        GamePrompt(
          id: 'ch_par_1',
          gameId: gameId,
          deckId: 'charades_party',
          text: 'DJ dropping the bass',
        ),
        GamePrompt(
          id: 'ch_par_2',
          gameId: gameId,
          deckId: 'charades_party',
          text: 'Trying to parallel park',
        ),
        GamePrompt(
          id: 'ch_par_3',
          gameId: gameId,
          deckId: 'charades_party',
          text: 'Taking a dramatic slow-mo selfie',
        ),
        GamePrompt(
          id: 'ch_par_4',
          gameId: gameId,
          deckId: 'charades_party',
          text: 'Running out of phone battery at 1%',
        ),
      ],
    ),
    PromptDeck(
      id: 'charades_movies',
      gameId: gameId,
      title: 'Movie Magic',
      description: 'Act out iconic cinema scenes without speaking a word.',
      category: DeckThemeCategory.movies,
      prompts: [
        GamePrompt(
          id: 'ch_mov_1',
          gameId: gameId,
          deckId: 'charades_movies',
          text: 'Dodging lasers like a spy',
        ),
        GamePrompt(
          id: 'ch_mov_2',
          gameId: gameId,
          deckId: 'charades_movies',
          text: 'Defusing a ticking bomb',
        ),
        GamePrompt(
          id: 'ch_mov_3',
          gameId: gameId,
          deckId: 'charades_movies',
          text: 'Training a dragon',
        ),
        GamePrompt(
          id: 'ch_mov_4',
          gameId: gameId,
          deckId: 'charades_movies',
          text: 'Floating in zero gravity',
        ),
      ],
    ),
    PromptDeck(
      id: 'charades_actions',
      gameId: gameId,
      title: 'Speed Actions',
      description: 'Fast-paced physical actions for rapid-fire rounds.',
      category: DeckThemeCategory.popCulture,
      prompts: [
        GamePrompt(
          id: 'ch_act_1',
          gameId: gameId,
          deckId: 'charades_actions',
          text: 'Juggling invisible bowling pins',
        ),
        GamePrompt(
          id: 'ch_act_2',
          gameId: gameId,
          deckId: 'charades_actions',
          text: 'Surfing a massive wave',
        ),
        GamePrompt(
          id: 'ch_act_3',
          gameId: gameId,
          deckId: 'charades_actions',
          text: 'Catching a fly with chopsticks',
        ),
        GamePrompt(
          id: 'ch_act_4',
          gameId: gameId,
          deckId: 'charades_actions',
          text: 'Moonwalking across the room',
        ),
      ],
    ),
  ];

  static VibeGameDefinition definition({VoidCallback? onOpen}) {
    return VibeGameDefinition(
      id: gameId,
      title: 'Charades',
      tagline: 'Act it out fast with zero words.',
      accentColor: accentColor,
      icon: Icons.theater_comedy_rounded,
      isLocked: true,
      playerCountLabel: '3–12 Players',
      rulesSummary:
          'Hold the phone up or act out the prompt before the timer drops. '
          'Supports themed built-in decks plus your custom prompts vault!',
      builtInDecks: builtInDecks,
      onOpen: onOpen,
    );
  }
}
