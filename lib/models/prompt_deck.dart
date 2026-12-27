import 'package:material_ui/material_ui.dart';

/// Theme categories supported by VibeDeck prompt-based party games.
enum DeckThemeCategory {
  family('Family', Color(0xFF00F5FF)),
  party('Party', Color(0xFF39FF14)),
  spicy('Spicy', Color(0xFFFF2E93)),
  movies('Movies', Color(0xFFFFD166)),
  popCulture('Pop Culture', Color(0xFF8B7CFF)),
  custom('Custom', Color(0xFFF7F9FF));

  const DeckThemeCategory(this.label, this.color);

  final String label;
  final Color color;
}

/// A single playable prompt or trivia card inside a [PromptDeck].
class GamePrompt {
  const GamePrompt({
    required this.id,
    required this.gameId,
    required this.deckId,
    required this.text,
    this.secondaryText,
    this.isCustom = false,
  });

  final String id;
  final String gameId;
  final String deckId;
  final String text;

  /// Optional hint, category tag, or answer (used by Trivia).
  final String? secondaryText;
  final bool isCustom;

  Map<String, dynamic> toJson() => {
    'id': id,
    'gameId': gameId,
    'deckId': deckId,
    'text': text,
    'secondaryText': secondaryText,
    'isCustom': isCustom,
  };

  factory GamePrompt.fromJson(Map<String, dynamic> json) {
    return GamePrompt(
      id: (json['id'] as String?) ?? '',
      gameId: (json['gameId'] as String?) ?? '',
      deckId: (json['deckId'] as String?) ?? 'custom',
      text: (json['text'] as String?) ?? '',
      secondaryText: json['secondaryText'] as String?,
      isCustom: (json['isCustom'] as bool?) ?? true,
    );
  }
}

/// A themed collection of prompts for future games like Charades,
/// Never Have I Ever, and Trivia.
class PromptDeck {
  const PromptDeck({
    required this.id,
    required this.gameId,
    required this.title,
    required this.description,
    required this.category,
    required this.prompts,
    this.isBuiltIn = true,
  });

  final String id;
  final String gameId;
  final String title;
  final String description;
  final DeckThemeCategory category;
  final List<GamePrompt> prompts;
  final bool isBuiltIn;
}
