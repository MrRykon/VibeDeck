import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_profile.dart';

/// Persists the player's local profile, global trophy points, and per-game stats.
///
/// Enforces the VibeDeck scoring rule: stats and points ONLY save during online
/// Party Room sessions, never during offline single-phone Pass & Play.
class ProfileStorageService extends ChangeNotifier {
  ProfileStorageService(this._prefs, {PlayerProfile? initialProfile})
    : _profile = initialProfile ?? _readProfile(_prefs);

  static const String storageKey = 'vibedeck_player_profile_v1';

  final SharedPreferences? _prefs;
  PlayerProfile _profile;

  PlayerProfile get profile => _profile;

  static Future<ProfileStorageService> create([
    SharedPreferences? preferences,
  ]) async {
    SharedPreferences? prefs = preferences;
    if (prefs == null) {
      try {
        prefs = await SharedPreferences.getInstance();
      } catch (_) {
        // Fall back safely to in-memory profile if storage plugin is unavailable.
      }
    }
    return ProfileStorageService(prefs);
  }

  static PlayerProfile _readProfile(SharedPreferences? prefs) {
    if (prefs == null) return const PlayerProfile();
    try {
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const PlayerProfile();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PlayerProfile.fromJson(decoded);
      }
      if (decoded is Map) {
        return PlayerProfile.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Corrupted cache or storage error falls back cleanly to default profile.
    }
    return const PlayerProfile();
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setString(storageKey, jsonEncode(_profile.toJson()));
    } catch (error) {
      debugPrint('ProfileStorageService persist warning: $error');
    }
  }

  Future<void> updateDisplayName(String rawName) async {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return;
    final clamped = trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
    _profile = _profile.copyWith(displayName: clamped);
    await _persist();
    notifyListeners();
  }

  Future<void> updateAvatar(String avatarId) async {
    final validId = PresetAvatars.byId(avatarId).id;
    _profile = _profile.copyWith(avatarId: validId);
    await _persist();
    notifyListeners();
  }

  /// Records a completed game result.
  ///
  /// Returns `false` without mutating state when [mode] is
  /// [GameSessionMode.passAndPlay]. Returns `true` and persists when [mode] is
  /// [GameSessionMode.partyRoom].
  Future<bool> recordGameResult({
    required GameSessionMode mode,
    required String gameId,
    required bool won,
    required int pointsEarned,
  }) async {
    if (mode != GameSessionMode.partyRoom) {
      return false;
    }

    final safePoints = math.max(0, pointsEarned);
    final updatedStats = Map<String, GameStats>.from(_profile.perGameStats);
    updatedStats[gameId] = _profile
        .statsFor(gameId)
        .recordMatch(won: won, pointsEarned: safePoints);

    _profile = _profile.copyWith(
      globalLifetimePoints: _profile.globalLifetimePoints + safePoints,
      perGameStats: updatedStats,
    );
    await _persist();
    notifyListeners();
    return true;
  }

  /// Grants an optional cosmetic reward (hooked to Rewarded Ads).
  Future<void> grantRewardedCosmetic(String cosmeticId) async {
    if (_profile.unlockedCosmetics.contains(cosmeticId)) return;
    final updated = List<String>.from(_profile.unlockedCosmetics)
      ..add(cosmeticId);
    _profile = _profile.copyWith(unlockedCosmetics: updated);
    await _persist();
    notifyListeners();
  }
}
