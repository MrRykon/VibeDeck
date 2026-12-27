import 'package:material_ui/material_ui.dart';

import '../models/prompt_deck.dart';
import '../theme/vibe_theme.dart';
import 'game_definition.dart';

/// Self-contained Trivia game module (locked for a future update).
abstract final class TriviaGame {
  static const String gameId = 'trivia';
  static const Color accentColor = VibeColors.warmGold;

  static const List<PromptDeck> builtInDecks = [
    PromptDeck(
      id: 'trivia_pop_culture',
      gameId: gameId,
      title: 'Pop Culture',
      description: 'Memes, viral moments, and modern entertainment.',
      category: DeckThemeCategory.popCulture,
      prompts: [
        GamePrompt(
          id: 'tr_pop_1',
          gameId: gameId,
          deckId: 'trivia_pop_culture',
          text: 'Which color is the highest-scoring wedge classic board trivia icon?',
          secondaryText: 'Multi-color pie / All 6 categories',
        ),
        GamePrompt(
          id: 'tr_pop_2',
          gameId: gameId,
          deckId: 'trivia_pop_culture',
          text: 'What year did the very first smartphone App Store launch?',
          secondaryText: '2008',
        ),
        GamePrompt(
          id: 'tr_pop_3',
          gameId: gameId,
          deckId: 'trivia_pop_culture',
          text: 'Which arcade hero famously chomps neon power pellets?',
          secondaryText: 'Pac-Man',
        ),
      ],
    ),
    PromptDeck(
      id: 'trivia_movies',
      gameId: gameId,
      title: 'Movies & TV',
      description: 'Box-office hits, animated classics, and plot twists.',
      category: DeckThemeCategory.movies,
      prompts: [
        GamePrompt(
          id: 'tr_mov_1',
          gameId: gameId,
          deckId: 'trivia_movies',
          text: 'In Toy Story, what is the name of the arcade where Buzz gets trapped?',
          secondaryText: 'Pizza Planet',
        ),
        GamePrompt(
          id: 'tr_mov_2',
          gameId: gameId,
          deckId: 'trivia_movies',
          text: 'Which movie features the famous line "Roads? Where we’re going, we don’t need roads."?',
          secondaryText: 'Back to the Future',
        ),
        GamePrompt(
          id: 'tr_mov_3',
          gameId: gameId,
          deckId: 'trivia_movies',
          text:
              'What animated film has a rat dreaming of becoming a Paris chef?',
          secondaryText: 'Ratatouille',
        ),
      ],
    ),
    PromptDeck(
      id: 'trivia_science',
      gameId: gameId,
      title: 'Science & Tech',
      description: 'Fast facts about space, coding, and wild nature.',
      category: DeckThemeCategory.family,
      prompts: [
        GamePrompt(
          id: 'tr_sci_1',
          gameId: gameId,
          deckId: 'trivia_science',
          text: 'Which planet spins on its side relative to its orbit?',
          secondaryText: 'Uranus',
        ),
        GamePrompt(
          id: 'tr_sci_2',
          gameId: gameId,
          deckId: 'trivia_science',
          text: 'How many bits make up one standard byte?',
          secondaryText: '8 bits',
        ),
        GamePrompt(
          id: 'tr_sci_3',
          gameId: gameId,
          deckId: 'trivia_science',
          text: 'What element gives neon signs their iconic bright red-orange glow?',
          secondaryText: 'Neon (Ne)',
        ),
      ],
    ),
    PromptDeck(
      id: 'trivia_music',
      gameId: gameId,
      title: 'Music Clash',
      description: 'Beats, instruments, and chart-topping legends.',
      category: DeckThemeCategory.party,
      prompts: [
        GamePrompt(
          id: 'tr_mus_1',
          gameId: gameId,
          deckId: 'trivia_music',
          text: 'How many keys are on a standard full-size acoustic piano?',
          secondaryText: '88 keys',
        ),
        GamePrompt(
          id: 'tr_mus_2',
          gameId: gameId,
          deckId: 'trivia_music',
          text: 'What tempo marking means "lively and fast" in music?',
          secondaryText: 'Allegro',
        ),
        GamePrompt(
          id: 'tr_mus_3',
          gameId: gameId,
          deckId: 'trivia_music',
          text: 'Which band released the iconic neon-prism album Dark Side of the Moon?',
          secondaryText: 'Pink Floyd',
        ),
      ],
    ),
  ];

  static VibeGameDefinition definition({VoidCallback? onOpen}) {
    return VibeGameDefinition(
      id: gameId,
      title: 'Trivia',
      tagline: 'Speed buzzers and bragging rights.',
      accentColor: accentColor,
      icon: Icons.bolt_rounded,
      isLocked: true,
      playerCountLabel: '2–8 Players',
      rulesSummary:
          'Battle across themed trivia packs with answers built right in, '
          'plus custom questions saved on your device.',
      builtInDecks: builtInDecks,
      onOpen: onOpen,
    );
  }
}
