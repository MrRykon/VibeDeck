import 'package:material_ui/material_ui.dart';

/// Session mode determines whether wins and points persist to the local profile.
enum GameSessionMode {
  /// Single-phone offline Pass & Play or vs Bots. Scores NEVER save locally.
  passAndPlay,

  /// Online Firebase Realtime Database Party Room. Scores SAVE locally.
  partyRoom,
}

/// Built-in preset neon-cartoon avatar metadata.
class PresetAvatar {
  const PresetAvatar({
    required this.id,
    required this.label,
    required this.emoji,
    required this.accentColor,
    required this.bgColor,
  });

  final String id;
  final String label;
  final String emoji;
  final Color accentColor;
  final Color bgColor;
}

/// Catalog of selectable preset neon-cartoon avatars.
abstract final class PresetAvatars {
  static const List<PresetAvatar> all = [
    PresetAvatar(
      id: 'cyber_fox',
      label: 'Cyber Fox',
      emoji: '🦊',
      accentColor: Color(0xFF00F5FF),
      bgColor: Color(0xFF103044),
    ),
    PresetAvatar(
      id: 'disco_skull',
      label: 'Disco Skull',
      emoji: '💀',
      accentColor: Color(0xFFFF2E93),
      bgColor: Color(0xFF3E1535),
    ),
    PresetAvatar(
      id: 'acid_alien',
      label: 'Acid Alien',
      emoji: '👽',
      accentColor: Color(0xFF39FF14),
      bgColor: Color(0xFF153820),
    ),
    PresetAvatar(
      id: 'party_king',
      label: 'Party King',
      emoji: '👑',
      accentColor: Color(0xFFFFD166),
      bgColor: Color(0xFF423215),
    ),
    PresetAvatar(
      id: 'vibe_bot',
      label: 'Vibe Bot',
      emoji: '🤖',
      accentColor: Color(0xFF00F5FF),
      bgColor: Color(0xFF1C2747),
    ),
    PresetAvatar(
      id: 'astro_cat',
      label: 'Astro Cat',
      emoji: '🐱',
      accentColor: Color(0xFFFF2E93),
      bgColor: Color(0xFF2E1A47),
    ),
    PresetAvatar(
      id: 'volt_ghost',
      label: 'Volt Ghost',
      emoji: '👻',
      accentColor: Color(0xFF39FF14),
      bgColor: Color(0xFF1A3336),
    ),
    PresetAvatar(
      id: 'dj_nova',
      label: 'DJ Nova',
      emoji: '🎧',
      accentColor: Color(0xFFFFD166),
      bgColor: Color(0xFF2F2047),
    ),
  ];

  static PresetAvatar byId(String id) {
    return all.firstWhere((avatar) => avatar.id == id, orElse: () => all.first);
  }
}

/// Selectable player vibe titles shown on Welcome, Home, and Profile cards.
abstract final class VibeTitles {
  static const List<String> all = [
    'Party Starter',
    'Bone Slammer',
    'Chain Architect',
    'Bluff Master',
  ];
}

/// Cosmetic 2D cartoon Domino tile skins.
class DominoTileSkin {
  const DominoTileSkin({
    required this.id,
    required this.name,
    required this.faceColor,
    required this.dividerColor,
    required this.borderColor,
    required this.accentColor,
    this.requiresUnlock = false,
    this.unlockHint = 'Free',
  });

  final String id;
  final String name;
  final Color faceColor;
  final Color dividerColor;
  final Color borderColor;
  final Color accentColor;
  final bool requiresUnlock;
  final String unlockHint;
}

/// Catalog of playable Domino tile skins.
abstract final class DominoTileSkins {
  static const String royalGoldCosmeticId = 'neon_gold_tile_skin';

  static const List<DominoTileSkin> all = [
    DominoTileSkin(
      id: 'classic_pearl',
      name: 'Classic Pearl',
      faceColor: Color(0xFFF3F6FF),
      dividerColor: Color(0xFF15192B),
      borderColor: Color(0xFF07080F),
      accentColor: Color(0xFF00F5FF),
    ),
    DominoTileSkin(
      id: 'cyber_obsidian',
      name: 'Cyber Obsidian',
      faceColor: Color(0xFF171C33),
      dividerColor: Color(0xFF00F5FF),
      borderColor: Color(0xFF00F5FF),
      accentColor: Color(0xFF00F5FF),
    ),
    DominoTileSkin(
      id: 'acid_arcade',
      name: 'Acid Arcade',
      faceColor: Color(0xFF10241A),
      dividerColor: Color(0xFF39FF14),
      borderColor: Color(0xFF39FF14),
      accentColor: Color(0xFF39FF14),
    ),
    DominoTileSkin(
      id: 'royal_gold',
      name: 'Royal Gold',
      faceColor: Color(0xFF2B2110),
      dividerColor: Color(0xFFFFD166),
      borderColor: Color(0xFFFFD166),
      accentColor: Color(0xFFFFD166),
      requiresUnlock: true,
      unlockHint: '100+ pts or Rewarded Ad',
    ),
  ];

  static DominoTileSkin byId(String id) {
    return all.firstWhere((skin) => skin.id == id, orElse: () => all.first);
  }

  static bool isUnlocked(DominoTileSkin skin, PlayerProfile profile) {
    if (!skin.requiresUnlock) return true;
    return profile.globalLifetimePoints >= 100 ||
        profile.unlockedCosmetics.contains(royalGoldCosmeticId);
  }
}

/// Cosmetic tabletop felt themes for the 4-sided Dominoes arena.
class DominoTableTheme {
  const DominoTableTheme({
    required this.id,
    required this.name,
    required this.feltStart,
    required this.feltEnd,
    required this.rimColor,
    required this.accentColor,
  });

  final String id;
  final String name;
  final Color feltStart;
  final Color feltEnd;
  final Color rimColor;
  final Color accentColor;
}

/// Catalog of playable Dominoes tabletop felt themes.
abstract final class DominoTableThemes {
  static const List<DominoTableTheme> all = [
    DominoTableTheme(
      id: 'midnight_slate',
      name: 'Midnight Grid',
      feltStart: Color(0xFF0D0F1A),
      feltEnd: Color(0xFF141A30),
      rimColor: Color(0xFF00F5FF),
      accentColor: Color(0xFF00F5FF),
    ),
    DominoTableTheme(
      id: 'emerald_club',
      name: 'Domino Club Felt',
      feltStart: Color(0xFF0A241C),
      feltEnd: Color(0xFF10382B),
      rimColor: Color(0xFFFFD166),
      accentColor: Color(0xFF39FF14),
    ),
    DominoTableTheme(
      id: 'sunset_arcade',
      name: 'Sunset Arcade',
      feltStart: Color(0xFF240E26),
      feltEnd: Color(0xFF381430),
      rimColor: Color(0xFFFF2E93),
      accentColor: Color(0xFFFFD166),
    ),
    DominoTableTheme(
      id: 'cyber_violet',
      name: 'Cyber Matrix',
      feltStart: Color(0xFF151030),
      feltEnd: Color(0xFF21184A),
      rimColor: Color(0xFF39FF14),
      accentColor: Color(0xFF8B7CFF),
    ),
  ];

  static DominoTableTheme byId(String id) {
    return all.firstWhere((theme) => theme.id == id, orElse: () => all.first);
  }
}

/// Per-game lifetime statistics stored on the device.
class GameStats {
  const GameStats({
    this.wins = 0,
    this.gamesPlayed = 0,
    this.totalPoints = 0,
    this.currentStreak = 0,
    this.bestStreak = 0,
  });

  final int wins;
  final int gamesPlayed;
  final int totalPoints;
  final int currentStreak;
  final int bestStreak;

  /// Returns an updated [GameStats] instance for a completed online match.
  GameStats recordMatch({required bool won, required int pointsEarned}) {
    final safePoints = pointsEarned < 0 ? 0 : pointsEarned;
    final nextStreak = won ? currentStreak + 1 : 0;
    return GameStats(
      wins: wins + (won ? 1 : 0),
      gamesPlayed: gamesPlayed + 1,
      totalPoints: totalPoints + safePoints,
      currentStreak: nextStreak,
      bestStreak: nextStreak > bestStreak ? nextStreak : bestStreak,
    );
  }

  Map<String, dynamic> toJson() => {
    'wins': wins,
    'gamesPlayed': gamesPlayed,
    'totalPoints': totalPoints,
    'currentStreak': currentStreak,
    'bestStreak': bestStreak,
  };

  factory GameStats.fromJson(Map<String, dynamic> json) {
    return GameStats(
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      gamesPlayed: (json['gamesPlayed'] as num?)?.toInt() ?? 0,
      totalPoints: (json['totalPoints'] as num?)?.toInt() ?? 0,
      currentStreak: (json['currentStreak'] as num?)?.toInt() ?? 0,
      bestStreak: (json['bestStreak'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Local device-linked player profile (no login required, non-transferable).
class PlayerProfile {
  const PlayerProfile({
    this.displayName = 'Player 1',
    this.avatarId = 'cyber_fox',
    this.globalLifetimePoints = 0,
    this.perGameStats = const {},
    this.unlockedCosmetics = const [],
    this.vibeTitle = 'Party Starter',
    this.selectedTileSkinId = 'classic_pearl',
    this.selectedTableThemeId = 'midnight_slate',
    this.deviceTag,
    this.achievements = const [],
  });

  final String displayName;
  final String avatarId;
  final int globalLifetimePoints;
  final Map<String, GameStats> perGameStats;
  final List<String> unlockedCosmetics;
  final String vibeTitle;
  final String selectedTileSkinId;
  final String selectedTableThemeId;
  final String? deviceTag;
  final List<String> achievements;

  PresetAvatar get avatar => PresetAvatars.byId(avatarId);

  DominoTileSkin get tileSkin => DominoTileSkins.byId(selectedTileSkinId);

  DominoTableTheme get tableTheme =>
      DominoTableThemes.byId(selectedTableThemeId);

  /// Dynamic neon party rank derived from global lifetime points.
  String get vibeRank {
    if (globalLifetimePoints >= 500) return 'Vibe Legend';
    if (globalLifetimePoints >= 250) return 'Domino Boss';
    if (globalLifetimePoints >= 100) return 'Chain Architect';
    if (globalLifetimePoints >= 30) return 'Neon Hustler';
    return 'Rookie Roller';
  }

  GameStats statsFor(String gameId) =>
      perGameStats[gameId] ?? const GameStats();

  PlayerProfile copyWith({
    String? displayName,
    String? avatarId,
    int? globalLifetimePoints,
    Map<String, GameStats>? perGameStats,
    List<String>? unlockedCosmetics,
    String? vibeTitle,
    String? selectedTileSkinId,
    String? selectedTableThemeId,
    String? deviceTag,
    List<String>? achievements,
  }) {
    return PlayerProfile(
      displayName: displayName ?? this.displayName,
      avatarId: avatarId ?? this.avatarId,
      globalLifetimePoints: globalLifetimePoints ?? this.globalLifetimePoints,
      perGameStats: perGameStats ?? this.perGameStats,
      unlockedCosmetics: unlockedCosmetics ?? this.unlockedCosmetics,
      vibeTitle: vibeTitle ?? this.vibeTitle,
      selectedTileSkinId: selectedTileSkinId ?? this.selectedTileSkinId,
      selectedTableThemeId: selectedTableThemeId ?? this.selectedTableThemeId,
      deviceTag: deviceTag ?? this.deviceTag,
      achievements: achievements ?? this.achievements,
    );
  }

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'avatarId': avatarId,
    'globalLifetimePoints': globalLifetimePoints,
    'perGameStats': perGameStats.map((k, v) => MapEntry(k, v.toJson())),
    'unlockedCosmetics': unlockedCosmetics,
    'vibeTitle': vibeTitle,
    'selectedTileSkinId': selectedTileSkinId,
    'selectedTableThemeId': selectedTableThemeId,
    'deviceTag': deviceTag,
    'achievements': achievements,
  };

  factory PlayerProfile.fromJson(Map<String, dynamic> json) {
    final rawStats = json['perGameStats'];
    final parsedStats = <String, GameStats>{};
    if (rawStats is Map) {
      rawStats.forEach((key, value) {
        if (key is String && value is Map) {
          parsedStats[key] = GameStats.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }

    final rawCosmetics = json['unlockedCosmetics'];
    final parsedCosmetics = rawCosmetics is List
        ? rawCosmetics.whereType<String>().toList()
        : const <String>[];

    final rawAchievements = json['achievements'];
    final parsedAchievements = rawAchievements is List
        ? rawAchievements.whereType<String>().toList()
        : const <String>[];

    final name = (json['displayName'] as String?)?.trim();
    final title = (json['vibeTitle'] as String?)?.trim();
    return PlayerProfile(
      displayName: (name == null || name.isEmpty) ? 'Player 1' : name,
      avatarId: (json['avatarId'] as String?) ?? 'cyber_fox',
      globalLifetimePoints:
          (json['globalLifetimePoints'] as num?)?.toInt() ?? 0,
      perGameStats: parsedStats,
      unlockedCosmetics: parsedCosmetics,
      vibeTitle: (title == null || title.isEmpty) ? 'Party Starter' : title,
      selectedTileSkinId:
          (json['selectedTileSkinId'] as String?) ?? 'classic_pearl',
      selectedTableThemeId:
          (json['selectedTableThemeId'] as String?) ?? 'midnight_slate',
      deviceTag: json['deviceTag'] as String?,
      achievements: parsedAchievements,
    );
  }
}
