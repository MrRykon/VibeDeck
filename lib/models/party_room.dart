/// Recursively casts Firebase Realtime Database snapshot maps (`Map<Object?, Object?>`)
/// into strongly typed `Map<String, dynamic>` instances.
Map<String, dynamic> deepCastMap(Object? raw) {
  if (raw is! Map) return <String, dynamic>{};
  final result = <String, dynamic>{};
  raw.forEach((key, value) {
    final stringKey = key.toString();
    result[stringKey] = _deepCastValue(value);
  });
  return result;
}

dynamic _deepCastValue(Object? value) {
  if (value is Map) return deepCastMap(value);
  if (value is List) return value.map(_deepCastValue).toList();
  return value;
}

/// Room status enum mapped to Firebase RTDB strings (`waiting | playing | finished`).
enum PartyRoomStatus {
  waiting('waiting'),
  playing('playing'),
  finished('finished');

  const PartyRoomStatus(this.value);
  final String value;

  static PartyRoomStatus fromValue(Object? raw) {
    final s = raw?.toString();
    return PartyRoomStatus.values.firstWhere(
      (status) => status.value == s,
      orElse: () => PartyRoomStatus.waiting,
    );
  }
}

/// Represents a player entry under `rooms/{roomCode}/players/{uid}`.
class PartyRoomPlayer {
  const PartyRoomPlayer({
    required this.uid,
    required this.name,
    required this.avatar,
    this.score = 0,
    this.handCount = 0,
  });

  final String uid;
  final String name;
  final String avatar;
  final int score;
  final int handCount;

  Map<String, dynamic> toJson() => {
    'name': name,
    'avatar': avatar,
    'score': score,
    'handCount': handCount,
  };

  factory PartyRoomPlayer.fromJson(String uid, Map<String, dynamic> json) {
    return PartyRoomPlayer(
      uid: uid,
      name: (json['name'] as String?) ?? 'Player',
      avatar: (json['avatar'] as String?) ?? 'cyber_fox',
      score: (json['score'] as num?)?.toInt() ?? 0,
      handCount: (json['handCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Represents a placed domino tile stored inside `rooms/{roomCode}/boardChain`.
class BoardChainEntry {
  const BoardChainEntry({
    required this.tileLeft,
    required this.tileRight,
    required this.displayLeft,
    required this.displayRight,
    required this.placedBy,
  });

  final int tileLeft;
  final int tileRight;
  final int displayLeft;
  final int displayRight;
  final String placedBy;

  Map<String, dynamic> toJson() => {
    'tileLeft': tileLeft,
    'tileRight': tileRight,
    'displayLeft': displayLeft,
    'displayRight': displayRight,
    'placedBy': placedBy,
  };

  factory BoardChainEntry.fromJson(Map<String, dynamic> json) {
    return BoardChainEntry(
      tileLeft: (json['tileLeft'] as num?)?.toInt() ?? 0,
      tileRight: (json['tileRight'] as num?)?.toInt() ?? 0,
      displayLeft: (json['displayLeft'] as num?)?.toInt() ?? 0,
      displayRight: (json['displayRight'] as num?)?.toInt() ?? 0,
      placedBy: (json['placedBy'] as String?) ?? '',
    );
  }
}

/// Represents a Firebase Realtime Database node at `rooms/{roomCode}`.
class PartyRoomState {
  const PartyRoomState({
    required this.roomCode,
    required this.game,
    required this.hostId,
    required this.status,
    required this.currentTurn,
    this.lastUpdated,
    this.leftEnd,
    this.rightEnd,
    this.boardChain = const [],
    this.boneyardCount = 0,
    this.players = const {},
    this.roundNumber = 0,
    this.turnOrder = const [],
    this.boneyardTiles = const [],
    this.playerHands = const {},
    this.consecutivePasses = 0,
    this.winnerUid,
    this.winReason,
    this.lastRoundPoints = 0,
  });

  final String roomCode;
  final String game;
  final String hostId;
  final PartyRoomStatus status;
  final String currentTurn;
  final int? lastUpdated;
  final int? leftEnd;
  final int? rightEnd;
  final List<BoardChainEntry> boardChain;
  final int boneyardCount;
  final Map<String, PartyRoomPlayer> players;

  // Synchronized Dominoes subfields kept inside `rooms/{roomCode}` so deleting
  // the room node cleans up 100% of game data.
  final int roundNumber;
  final List<String> turnOrder;
  final List<String> boneyardTiles;
  final Map<String, List<String>> playerHands;
  final int consecutivePasses;
  final String? winnerUid;
  final String? winReason;
  final int lastRoundPoints;

  List<PartyRoomPlayer> get orderedPlayers {
    if (turnOrder.isEmpty) {
      return players.values.toList(growable: false);
    }
    final list = <PartyRoomPlayer>[];
    for (final uid in turnOrder) {
      final p = players[uid];
      if (p != null) list.add(p);
    }
    for (final p in players.values) {
      if (!turnOrder.contains(p.uid)) list.add(p);
    }
    return list;
  }

  factory PartyRoomState.fromSnapshot(String roomCode, Object? rawSnapshot) {
    final map = deepCastMap(rawSnapshot);

    final rawEnds = map['boardEnds'];
    int? leftEnd;
    int? rightEnd;
    if (rawEnds is Map) {
      leftEnd = (rawEnds['left'] as num?)?.toInt();
      rightEnd = (rawEnds['right'] as num?)?.toInt();
    }

    final chain = <BoardChainEntry>[];
    final rawChain = map['boardChain'];
    if (rawChain is List) {
      for (final item in rawChain) {
        if (item is Map) {
          chain.add(BoardChainEntry.fromJson(deepCastMap(item)));
        }
      }
    }

    final players = <String, PartyRoomPlayer>{};
    final rawPlayers = map['players'];
    if (rawPlayers is Map) {
      rawPlayers.forEach((uid, value) {
        if (value is Map) {
          players[uid.toString()] = PartyRoomPlayer.fromJson(
            uid.toString(),
            deepCastMap(value),
          );
        }
      });
    }

    final turnOrder = <String>[];
    final rawOrder = map['turnOrder'];
    if (rawOrder is List) {
      for (final item in rawOrder) {
        if (item != null) turnOrder.add(item.toString());
      }
    }

    final boneyardTiles = <String>[];
    final rawBoneyard = map['boneyardTiles'];
    if (rawBoneyard is List) {
      for (final item in rawBoneyard) {
        if (item != null) boneyardTiles.add(item.toString());
      }
    }

    final playerHands = <String, List<String>>{};
    final rawHands = map['playerHands'];
    if (rawHands is Map) {
      rawHands.forEach((uid, value) {
        if (value is List) {
          playerHands[uid.toString()] = value.map((e) => e.toString()).toList();
        }
      });
    }

    return PartyRoomState(
      roomCode: roomCode,
      game: (map['game'] as String?) ?? 'dominoes',
      hostId: (map['hostId'] as String?) ?? '',
      status: PartyRoomStatus.fromValue(map['status']),
      currentTurn: (map['currentTurn'] as String?) ?? '',
      lastUpdated: (map['lastUpdated'] as num?)?.toInt(),
      leftEnd: leftEnd,
      rightEnd: rightEnd,
      boardChain: chain,
      boneyardCount: (map['boneyardCount'] as num?)?.toInt() ?? 0,
      players: players,
      roundNumber: (map['roundNumber'] as num?)?.toInt() ?? 0,
      turnOrder: turnOrder,
      boneyardTiles: boneyardTiles,
      playerHands: playerHands,
      consecutivePasses: (map['consecutivePasses'] as num?)?.toInt() ?? 0,
      winnerUid: map['winnerUid'] as String?,
      winReason: map['winReason'] as String?,
      lastRoundPoints: (map['lastRoundPoints'] as num?)?.toInt() ?? 0,
    );
  }
}
