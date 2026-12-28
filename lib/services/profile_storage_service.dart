import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_profile.dart';
import 'device_vault_service.dart';

/// Describes which Welcome experience to show on launch.
enum OnboardingMode {
  /// Brand-new device with no saved profile in either active storage or device vault.
  firstTime,

  /// App was deleted & reinstalled (active install marker wiped), and the
  /// hardware device vault found a previous profile linked to this phone.
  reinstallRecognized,

  /// Existing active install where the player has already onboarded.
  returningActive,
}

/// Snapshot returned by [ProfileStorageService.checkOnboardingState].
class OnboardingStatus {
  const OnboardingStatus({
    required this.mode,
    required this.deviceTag,
    this.recognizedProfile,
  });

  final OnboardingMode mode;
  final String deviceTag;
  final PlayerProfile? recognizedProfile;
}

/// Persists the player's local profile, global trophy points, and per-game stats.
///
/// Uses two-tier storage:
/// 1. Active install storage (`SharedPreferences`) — cleared on uninstall.
/// 2. Optional hardware-bound [DeviceVaultService] — survives uninstall/reinstall
///    on the same device and never transfers across phones.
///
/// Enforces the VibeDeck scoring rule: stats and points ONLY save during online
/// Party Room sessions, never during offline single-phone Pass & Play or vs Bots.
class ProfileStorageService extends ChangeNotifier {
  ProfileStorageService(
    this._prefs, {
    PlayerProfile? initialProfile,
    this.deviceVault,
  }) : _profile = initialProfile ?? _readProfile(_prefs);

  static const String storageKey = 'vibedeck_player_profile_v1';
  static const String installOnboardedKey = 'vibedeck_install_onboarded_v1';

  final SharedPreferences? _prefs;
  final DeviceVaultService? deviceVault;
  PlayerProfile _profile;

  PlayerProfile get profile => _profile;

  bool get isOnboardedThisInstall {
    try {
      return _prefs?.getBool(installOnboardedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<ProfileStorageService> create([
    SharedPreferences? preferences,
    DeviceVaultService? deviceVault,
  ]) async {
    SharedPreferences? prefs = preferences;
    if (prefs == null) {
      try {
        prefs = await SharedPreferences.getInstance();
      } catch (_) {
        // Fall back safely to in-memory profile if storage plugin is unavailable.
      }
    }
    return ProfileStorageService(prefs, deviceVault: deviceVault);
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

  Future<void> _persist({bool mirrorToVault = true}) async {
    final prefs = _prefs;
    if (prefs != null) {
      try {
        await prefs.setString(storageKey, jsonEncode(_profile.toJson()));
      } catch (error) {
        debugPrint('ProfileStorageService persist warning: $error');
      }
    }
    if (mirrorToVault && isOnboardedThisInstall) {
      await deviceVault?.writeVaultProfile(_profile);
    }
  }

  Future<void> _markInstallOnboarded() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setBool(installOnboardedKey, true);
    } catch (error) {
      debugPrint('ProfileStorageService marker warning: $error');
    }
  }

  /// Checks whether this device is opening VibeDeck for the first time,
  /// returning after an uninstall/reinstall (with an existing device-linked
  /// profile in the hardware vault), or returning on an active install.
  Future<OnboardingStatus> checkOnboardingState() async {
    final deviceTag =
        await deviceVault?.getDeviceTag() ??
        _profile.deviceTag ??
        'VD-LOCAL-0001';

    if (isOnboardedThisInstall) {
      if (_profile.deviceTag == null) {
        _profile = _profile.copyWith(deviceTag: deviceTag);
        await _persist();
      }
      return OnboardingStatus(
        mode: OnboardingMode.returningActive,
        deviceTag: deviceTag,
        recognizedProfile: _profile,
      );
    }

    final vaultProfile = await deviceVault?.readVaultProfile();
    if (vaultProfile != null) {
      return OnboardingStatus(
        mode: OnboardingMode.reinstallRecognized,
        deviceTag: deviceTag,
        recognizedProfile: vaultProfile.copyWith(deviceTag: deviceTag),
      );
    }

    return OnboardingStatus(
      mode: OnboardingMode.firstTime,
      deviceTag: deviceTag,
    );
  }

  /// Creates a brand-new profile linked to this device.
  ///
  /// Replaces any previous profile stored in the device hardware vault so
  /// future reinstalls recognize this newly created profile instead.
  Future<void> createNewDeviceProfile({
    required String displayName,
    required String avatarId,
    String vibeTitle = 'Party Starter',
    String? deviceTag,
  }) async {
    final trimmed = displayName.trim();
    final safeName = trimmed.isEmpty
        ? 'Player 1'
        : (trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed);
    final resolvedTag =
        deviceTag ?? await deviceVault?.getDeviceTag() ?? 'VD-LOCAL-0001';

    _profile = PlayerProfile(
      displayName: safeName,
      avatarId: PresetAvatars.byId(avatarId).id,
      globalLifetimePoints: 0,
      perGameStats: const {},
      unlockedCosmetics: const [],
      vibeTitle: vibeTitle.trim().isEmpty ? 'Party Starter' : vibeTitle.trim(),
      selectedTileSkinId: 'classic_pearl',
      deviceTag: resolvedTag,
      achievements: const ['device_linked'],
    );
    await _markInstallOnboarded();
    await _persist(mirrorToVault: false);
    await deviceVault?.writeVaultProfile(_profile);
    notifyListeners();
  }

  /// Restores a previously saved device-linked profile after reinstalling.
  Future<void> restoreRecognizedProfile(PlayerProfile oldProfile) async {
    final tag =
        oldProfile.deviceTag ??
        await deviceVault?.getDeviceTag() ??
        'VD-LOCAL-0001';
    final updatedAchievements = List<String>.from(oldProfile.achievements);
    if (!updatedAchievements.contains('comeback_legend')) {
      updatedAchievements.add('comeback_legend');
    }
    _profile = oldProfile.copyWith(
      deviceTag: tag,
      achievements: updatedAchievements,
    );
    await _markInstallOnboarded();
    await _persist(mirrorToVault: false);
    await deviceVault?.writeVaultProfile(_profile);
    notifyListeners();
  }

  /// Simulates uninstalling & reinstalling the app: wipes active install
  /// `SharedPreferences` keys while preserving the hardware-bound device vault.
  Future<OnboardingStatus> simulateReinstallReset() async {
    final prefs = _prefs;
    if (prefs != null) {
      try {
        await prefs.remove(installOnboardedKey);
        await prefs.remove(storageKey);
      } catch (error) {
        debugPrint('simulateReinstallReset warning: $error');
      }
    }
    _profile = const PlayerProfile();
    notifyListeners();
    return checkOnboardingState();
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

  Future<void> updateVibeTitle(String title) async {
    final clean = title.trim();
    if (clean.isEmpty) return;
    _profile = _profile.copyWith(vibeTitle: clean);
    await _persist();
    notifyListeners();
  }

  Future<void> updateTileSkin(String skinId) async {
    final skin = DominoTileSkins.byId(skinId);
    if (!DominoTileSkins.isUnlocked(skin, _profile)) return;
    _profile = _profile.copyWith(selectedTileSkinId: skin.id);
    await _persist();
    notifyListeners();
  }

  Future<void> updateTableTheme(String themeId) async {
    final theme = DominoTableThemes.byId(themeId);
    _profile = _profile.copyWith(selectedTableThemeId: theme.id);
    await _persist();
    notifyListeners();
  }

  Future<void> unlockAchievement(String achievementId) async {
    if (_profile.achievements.contains(achievementId)) return;
    final updated = List<String>.from(_profile.achievements)
      ..add(achievementId);
    _profile = _profile.copyWith(achievements: updated);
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
    final nextStats = _profile
        .statsFor(gameId)
        .recordMatch(won: won, pointsEarned: safePoints);
    updatedStats[gameId] = nextStats;

    final newGlobalPoints = _profile.globalLifetimePoints + safePoints;
    final updatedAchievements = List<String>.from(_profile.achievements);
    if (won && !updatedAchievements.contains('first_party_win')) {
      updatedAchievements.add('first_party_win');
    }
    if (nextStats.bestStreak >= 3 &&
        !updatedAchievements.contains('streak_3')) {
      updatedAchievements.add('streak_3');
    }
    if (newGlobalPoints >= 100 &&
        !updatedAchievements.contains('century_club')) {
      updatedAchievements.add('century_club');
    }

    _profile = _profile.copyWith(
      globalLifetimePoints: newGlobalPoints,
      perGameStats: updatedStats,
      achievements: updatedAchievements,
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
