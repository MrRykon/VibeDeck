import 'package:material_ui/material_ui.dart';

/// Session mode determines whether wins and points persist to the local profile.
enum GameSessionMode {
  /// Single-phone offline Pass & Play. Scores NEVER save to the local profile.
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

/// Local player profile stored via `shared_preferences` (no login required).
class PlayerProfile {
  const PlayerProfile({
    this.displayName = 'Player 1',
    this.avatarId = 'cyber_fox',
    this.globalLifetimePoints = 0,
    this.perGameStats = const {},
    this.unlockedCosmetics = const [],
  });

  final String displayName;
  final String avatarId;
  final int globalLifetimePoints;
  final Map<String, GameStats> perGameStats;
  final List<String> unlockedCosmetics;

  PresetAvatar get avatar => PresetAvatars.byId(avatarId);

  GameStats statsFor(String gameId) =>
      perGameStats[gameId] ?? const GameStats();

  PlayerProfile copyWith({
    String? displayName,
    String? avatarId,
    int? globalLifetimePoints,
    Map<String, GameStats>? perGameStats,
    List<String>? unlockedCosmetics,
  }) {
    return PlayerProfile(
      displayName: displayName ?? this.displayName,
      avatarId: avatarId ?? this.avatarId,
      globalLifetimePoints: globalLifetimePoints ?? this.globalLifetimePoints,
      perGameStats: perGameStats ?? this.perGameStats,
      unlockedCosmetics: unlockedCosmetics ?? this.unlockedCosmetics,
    );
  }

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'avatarId': avatarId,
    'globalLifetimePoints': globalLifetimePoints,
    'perGameStats': perGameStats.map((k, v) => MapEntry(k, v.toJson())),
    'unlockedCosmetics': unlockedCosmetics,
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

    final name = (json['displayName'] as String?)?.trim();
    return PlayerProfile(
      displayName: (name == null || name.isEmpty) ? 'Player 1' : name,
      avatarId: (json['avatarId'] as String?) ?? 'cyber_fox',
      globalLifetimePoints:
          (json['globalLifetimePoints'] as num?)?.toInt() ?? 0,
      perGameStats: parsedStats,
      unlockedCosmetics: parsedCosmetics,
    );
  }
}
