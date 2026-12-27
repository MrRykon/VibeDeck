import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/prompt_deck.dart';

/// Manages built-in themed decks and user-created local custom prompts.
///
/// Each locked party game registers its own built-in decks directly from its
/// file inside `lib/games/` so unlocking games later is plug-and-play.
class DeckManagerService extends ChangeNotifier {
  DeckManagerService(this._prefs, {List<PromptDeck> builtInDecks = const []})
    : _builtInDecks = List.unmodifiable(builtInDecks),
      _customPrompts = _readCustomPrompts(_prefs);

  static const String customPromptsKey = 'vibedeck_custom_prompts_v1';

  final SharedPreferences? _prefs;
  final List<PromptDeck> _builtInDecks;
  final List<GamePrompt> _customPrompts;

  static Future<DeckManagerService> create({
    SharedPreferences? preferences,
    List<PromptDeck> builtInDecks = const [],
  }) async {
    SharedPreferences? prefs = preferences;
    if (prefs == null) {
      try {
        prefs = await SharedPreferences.getInstance();
      } catch (_) {
        // Fall back safely to in-memory prompts if storage plugin is unavailable.
      }
    }
    return DeckManagerService(prefs, builtInDecks: builtInDecks);
  }

  static List<GamePrompt> _readCustomPrompts(SharedPreferences? prefs) {
    if (prefs == null) return [];
    try {
      final raw = prefs.getString(customPromptsKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((item) => GamePrompt.fromJson(Map<String, dynamic>.from(item)))
            .where((prompt) => prompt.id.isNotEmpty && prompt.text.isNotEmpty)
            .toList();
      }
    } catch (_) {
      // Corrupted cache or storage error falls back cleanly to empty custom prompts.
    }
    return [];
  }

  Future<void> _persistCustomPrompts() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setString(
        customPromptsKey,
        jsonEncode(_customPrompts.map((p) => p.toJson()).toList()),
      );
    } catch (error) {
      debugPrint('DeckManagerService persist warning: $error');
    }
  }

  List<PromptDeck> getBuiltInDecks(String gameId) {
    return _builtInDecks
        .where((deck) => deck.gameId == gameId)
        .toList(growable: false);
  }

  List<GamePrompt> getCustomPrompts(String gameId) {
    return _customPrompts
        .where((prompt) => prompt.gameId == gameId)
        .toList(growable: false);
  }

  /// Combines prompts from selected built-in decks plus custom local prompts.
  List<GamePrompt> getCombinedPrompts(
    String gameId, {
    Set<String>? enabledDeckIds,
    bool includeCustom = true,
  }) {
    final combined = <GamePrompt>[];
    for (final deck in getBuiltInDecks(gameId)) {
      if (enabledDeckIds == null || enabledDeckIds.contains(deck.id)) {
        combined.addAll(deck.prompts);
      }
    }
    if (includeCustom) {
      combined.addAll(getCustomPrompts(gameId));
    }
    return combined;
  }

  /// Adds a user-created custom prompt stored locally on this device.
  Future<GamePrompt> addCustomPrompt({
    required String gameId,
    required String text,
    String? secondaryText,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) {
      throw ArgumentError('Prompt text cannot be empty.');
    }
    final cleanSecondary = secondaryText?.trim();
    final prompt = GamePrompt(
      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
      gameId: gameId,
      deckId: 'custom_$gameId',
      text: cleanText,
      secondaryText: (cleanSecondary == null || cleanSecondary.isEmpty)
          ? null
          : cleanSecondary,
      isCustom: true,
    );
    _customPrompts.insert(0, prompt);
    await _persistCustomPrompts();
    notifyListeners();
    return prompt;
  }

  /// Deletes a user-created custom prompt by [promptId].
  Future<bool> removeCustomPrompt(String promptId) async {
    final before = _customPrompts.length;
    _customPrompts.removeWhere((p) => p.id == promptId);
    if (_customPrompts.length == before) return false;
    await _persistCustomPrompts();
    notifyListeners();
    return true;
  }
}
