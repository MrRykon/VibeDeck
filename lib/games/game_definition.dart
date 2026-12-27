import 'package:material_ui/material_ui.dart';

import '../models/prompt_deck.dart';

/// Shared contract for every VibeDeck game file under `lib/games/`.
///
/// Each game lives in its own dedicated Dart file containing its theme accent,
/// metadata, built-in decks, and (when unlocked) playable game screen.
class VibeGameDefinition {
  const VibeGameDefinition({
    required this.id,
    required this.title,
    required this.tagline,
    required this.accentColor,
    required this.icon,
    required this.isLocked,
    required this.playerCountLabel,
    required this.rulesSummary,
    this.builtInDecks = const [],
    this.onOpen,
  });

  final String id;
  final String title;
  final String tagline;
  final Color accentColor;
  final IconData icon;
  final bool isLocked;
  final String playerCountLabel;
  final String rulesSummary;
  final List<PromptDeck> builtInDecks;
  final VoidCallback? onOpen;
}
