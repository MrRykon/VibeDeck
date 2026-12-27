import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../config/firebase_options.dart';
import '../models/party_room.dart';
import '../models/player_profile.dart';

/// Manages silent Firebase Anonymous Auth, Spark-tier room lifecycle,
/// automatic `onDisconnect()` cleanup, 2-hour stale-room recycling, and
/// real-time Dominoes multiplayer synchronization.
class FirebasePartyService extends ChangeNotifier {
  FirebasePartyService._();

  static final FirebasePartyService instance = FirebasePartyService._();

  static const String roomCodeAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  static const int roomCodeLength = 4;
  static const int maxPlayersPerRoom = 4;
  static const Duration staleRoomThreshold = Duration(hours: 2);

  static final RegExp _roomCodeRegex = RegExp(r'^[A-Z0-9]{4}$');

  bool _isReady = false;
  bool _isInitializing = false;
  String? _currentUid;
  String? _statusMessage;

  bool get isReady => _isReady;
  bool get isInitializing => _isInitializing;
  String? get currentUid => _currentUid;
  String? get statusMessage => _statusMessage;

  /// Generates a 4-character uppercase alphanumeric room code (`A-Z0-9`).
  static String generateRoomCode([math.Random? random]) {
    final rng = random ?? math.Random.secure();
    return List.generate(
      roomCodeLength,
      (_) => roomCodeAlphabet[rng.nextInt(roomCodeAlphabet.length)],
    ).join();
  }

  /// Validates that [code] is exactly 4 uppercase alphanumeric characters.
  static bool isValidRoomCode(String code) {
    return _roomCodeRegex.hasMatch(code.trim().toUpperCase());
  }

  /// Returns `true` when [lastUpdatedMs] is older than 2 hours so stale rooms
  /// are ignored/overwritten and codes recycle cleanly on the Spark tier.
  static bool isRoomStale(int? lastUpdatedMs, {DateTime? now}) {
    if (lastUpdatedMs == null) return false;
    final refTime = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return (refTime - lastUpdatedMs) > staleRoomThreshold.inMilliseconds;
  }

  /// Initializes Firebase and silently signs in anonymously (zero login UI).
  ///
  /// Safely skips initialization with a clear status message while
  /// `lib/config/firebase_options.dart` still holds placeholder values.
  Future<void> initializeAndSignInAnonymously() async {
    if (_isReady || _isInitializing) return;
    _isInitializing = true;
    notifyListeners();

    if (!DefaultFirebaseOptions.isConfigured) {
      _statusMessage =
          'Firebase placeholders detected. Plug in google-services.json, '
          'GoogleService-Info.plist, and firebase_options.dart to go live.';
      _isInitializing = false;
      notifyListeners();
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      final auth = FirebaseAuth.instance;
      User? user = auth.currentUser;
      if (user == null) {
        final credential = await auth.signInAnonymously();
        user = credential.user;
      }

      if (user != null) {
        _currentUid = user.uid;
        _isReady = true;
        _statusMessage = null;
      } else {
        _statusMessage = 'Anonymous sign-in returned no user ID.';
      }
    } catch (error) {
      _isReady = false;
      _statusMessage = 'Firebase unavailable: $error';
      debugPrint('FirebasePartyService init skipped: $error');
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  DatabaseReference _roomsRef() => FirebaseDatabase.instance.ref('rooms');

  DatabaseReference _roomRef(String roomCode) =>
      _roomsRef().child(roomCode.trim().toUpperCase());

  /// Watches live changes for `rooms/{roomCode}`.
  Stream<PartyRoomState?> watchRoom(String roomCode) {
    final normalized = roomCode.trim().toUpperCase();
    return _roomRef(normalized).onValue.map((event) {
      final value = event.snapshot.value;
      if (value == null) return null;
      return PartyRoomState.fromSnapshot(normalized, value);
    });
  }

  /// Creates a new Party Room (recycling codes older than 2 hours) and
  /// registers `onDisconnect().remove()` on the room node for automatic cleanup.
  Future<PartyRoomState> hostRoom({
    required PlayerProfile hostProfile,
    String game = 'dominoes',
  }) async {
    _ensureReady();
    final uid = _currentUid!;
    String? chosenCode;

    for (var attempt = 0; attempt < 12; attempt++) {
      final candidate = generateRoomCode();
      final snapshot = await _roomRef(candidate).get();
      if (!snapshot.exists) {
        chosenCode = candidate;
        break;
      }
      final existing = PartyRoomState.fromSnapshot(candidate, snapshot.value);
      if (isRoomStale(existing.lastUpdated)) {
        // Stale room (>2 hours old): overwrite cleanly to recycle the code.
        chosenCode = candidate;
        break;
      }
    }

    if (chosenCode == null) {
      throw StateError('Could not allocate an open 4-character room code.');
    }

    final ref = _roomRef(chosenCode);
    await ref.set({
      'game': game,
      'hostId': uid,
      'status': PartyRoomStatus.waiting.value,
      'currentTurn': uid,
      'lastUpdated': ServerValue.timestamp,
      'boardEnds': null,
      'boardChain': <Map<String, dynamic>>[],
      'boneyardCount': 0,
      'roundNumber': 0,
      'turnOrder': <String>[uid],
      'consecutivePasses': 0,
      'players': {
        uid: PartyRoomPlayer(
          uid: uid,
          name: hostProfile.displayName,
          avatar: hostProfile.avatarId,
          score: 0,
          handCount: 0,
        ).toJson(),
      },
    });

    // Spark-tier auto-cleanup: closing the app unexpectedly removes the room.
    await ref.onDisconnect().remove();

    final created = await ref.get();
    return PartyRoomState.fromSnapshot(chosenCode, created.value);
  }

  /// Joins an existing Party Room by 4-character code and registers
  /// `onDisconnect().remove()` on the joining player's own nodes.
  Future<PartyRoomState> joinRoom({
    required String rawCode,
    required PlayerProfile playerProfile,
  }) async {
    _ensureReady();
    final code = rawCode.trim().toUpperCase();
    if (!isValidRoomCode(code)) {
      throw FormatException(
        'Room code must be 4 letters or numbers (A-Z, 0-9).',
      );
    }

    final uid = _currentUid!;
    final ref = _roomRef(code);
    final snapshot = await ref.get();
    if (!snapshot.exists) {
      throw StateError('No active Party Room found for code $code.');
    }

    final existing = PartyRoomState.fromSnapshot(code, snapshot.value);
    if (isRoomStale(existing.lastUpdated)) {
      await ref.remove();
      throw StateError('Room $code expired after 2 hours of inactivity.');
    }

    if (!existing.players.containsKey(uid) &&
        existing.players.length >= maxPlayersPerRoom) {
      throw StateError('Room $code is already full (max 4 players).');
    }

    if (!existing.players.containsKey(uid) &&
        existing.status == PartyRoomStatus.playing) {
      throw StateError('Match already in progress in room $code.');
    }

    final playerRef = ref.child('players').child(uid);
    final handRef = ref.child('playerHands').child(uid);

    await playerRef.set(
      PartyRoomPlayer(
        uid: uid,
        name: playerProfile.displayName,
        avatar: playerProfile.avatarId,
        score: existing.players[uid]?.score ?? 0,
        handCount: existing.players[uid]?.handCount ?? 0,
      ).toJson(),
    );

    final updatedOrder = List<String>.from(existing.turnOrder);
    if (!updatedOrder.contains(uid)) {
      updatedOrder.add(uid);
    }

    await ref.update({
      'turnOrder': updatedOrder,
      'lastUpdated': ServerValue.timestamp,
    });

    // Spark-tier auto-cleanup for joining guest nodes.
    await playerRef.onDisconnect().remove();
    await handRef.onDisconnect().remove();

    final fresh = await ref.get();
    return PartyRoomState.fromSnapshot(code, fresh.value);
  }

  /// Host closes & deletes the entire room, or a guest leaves (deleting the
  /// room if they were the final player remaining).
  Future<void> closeOrLeaveRoom(String roomCode) async {
    if (!_isReady || _currentUid == null) return;
    final code = roomCode.trim().toUpperCase();
    final ref = _roomRef(code);
    final uid = _currentUid!;

    try {
      final snapshot = await ref.get();
      if (!snapshot.exists) return;

      final room = PartyRoomState.fromSnapshot(code, snapshot.value);
      if (room.hostId == uid) {
        await ref.onDisconnect().cancel();
        await ref.remove();
        return;
      }

      final playerRef = ref.child('players').child(uid);
      final handRef = ref.child('playerHands').child(uid);
      await playerRef.onDisconnect().cancel();
      await handRef.onDisconnect().cancel();
      await playerRef.remove();
      await handRef.remove();

      final remaining = await ref.child('players').get();
      if (!remaining.exists || remaining.children.isEmpty) {
        await ref.remove();
      } else {
        final nextOrder = room.turnOrder.where((id) => id != uid).toList();
        await ref.update({
          'turnOrder': nextOrder,
          'lastUpdated': ServerValue.timestamp,
        });
      }
    } catch (error) {
      debugPrint('closeOrLeaveRoom warning: $error');
    }
  }

  /// Deals a fresh Double-Six round (host triggers) for 2–4 joined players.
  Future<void> startDominoesRound(String roomCode) async {
    _ensureReady();
    final code = roomCode.trim().toUpperCase();
    final ref = _roomRef(code);
    final snapshot = await ref.get();
    if (!snapshot.exists) {
      throw StateError('Room $code no longer exists.');
    }

    final room = PartyRoomState.fromSnapshot(code, snapshot.value);
    final playerIds = room.orderedPlayers.map((p) => p.uid).toList();
    if (playerIds.length < 2) {
      throw StateError('Need at least 2 players to start Dominoes.');
    }

    final deck = _generateShuffledDoubleSix();
    final tilesPerPlayer = playerIds.length == 2 ? 7 : 5;
    final hands = <String, List<String>>{};
    final updatedPlayers = <String, Map<String, dynamic>>{};

    var cursor = 0;
    for (final uid in playerIds) {
      final hand = deck.sublist(cursor, cursor + tilesPerPlayer);
      cursor += tilesPerPlayer;
      hands[uid] = hand;
      final existing = room.players[uid]!;
      updatedPlayers[uid] = PartyRoomPlayer(
        uid: uid,
        name: existing.name,
        avatar: existing.avatar,
        score: existing.score,
        handCount: hand.length,
      ).toJson();
    }

    final boneyard = deck.sublist(cursor);
    final starterUid = _pickStartingPlayerUid(hands, playerIds);

    await ref.update({
      'status': PartyRoomStatus.playing.value,
      'currentTurn': starterUid,
      'lastUpdated': ServerValue.timestamp,
      'boardEnds': null,
      'boardChain': <Map<String, dynamic>>[],
      'boneyardCount': boneyard.length,
      'boneyardTiles': boneyard,
      'playerHands': hands,
      'players': updatedPlayers,
      'turnOrder': playerIds,
      'consecutivePasses': 0,
      'roundNumber': room.roundNumber + 1,
      'winnerUid': null,
      'winReason': null,
      'lastRoundPoints': 0,
    });
  }

  /// Submits a tile placement transactionally to `rooms/{roomCode}`.
  Future<void> submitDominoMove({
    required String roomCode,
    required int tileLeft,
    required int tileRight,
    required bool placeOnLeft,
  }) async {
    _ensureReady();
    final uid = _currentUid!;
    final code = roomCode.trim().toUpperCase();
    final ref = _roomRef(code);

    await ref.runTransaction((current) {
      if (current == null) return Transaction.abort();
      final map = deepCastMap(current);
      if (map['status'] != PartyRoomStatus.playing.value) {
        return Transaction.abort();
      }
      if (map['currentTurn'] != uid) return Transaction.abort();

      final handsMap = deepCastMap(map['playerHands']);
      final rawHand = handsMap[uid];
      final myHand = rawHand is List
          ? rawHand.map((e) => e.toString()).toList()
          : <String>[];
      final encoded = _encodeTile(tileLeft, tileRight);
      final tileIndex = myHand.indexOf(encoded);
      if (tileIndex == -1) return Transaction.abort();

      final rawChain = map['boardChain'];
      final chain = rawChain is List
          ? rawChain.whereType<Map>().map(deepCastMap).toList()
          : <Map<String, dynamic>>[];

      final rawEnds = map['boardEnds'];
      int displayLeft;
      int displayRight;
      int nextLeftEnd;
      int nextRightEnd;

      if (rawEnds is! Map || chain.isEmpty) {
        displayLeft = tileLeft;
        displayRight = tileRight;
        nextLeftEnd = tileLeft;
        nextRightEnd = tileRight;
        chain.add({
          'tileLeft': tileLeft,
          'tileRight': tileRight,
          'displayLeft': displayLeft,
          'displayRight': displayRight,
          'placedBy': uid,
        });
      } else {
        final leftEnd = (rawEnds['left'] as num).toInt();
        final rightEnd = (rawEnds['right'] as num).toInt();
        if (placeOnLeft) {
          if (tileRight == leftEnd) {
            displayLeft = tileLeft;
            displayRight = tileRight;
          } else if (tileLeft == leftEnd) {
            displayLeft = tileRight;
            displayRight = tileLeft;
          } else {
            return Transaction.abort();
          }
          nextLeftEnd = displayLeft;
          nextRightEnd = rightEnd;
          chain.insert(0, {
            'tileLeft': tileLeft,
            'tileRight': tileRight,
            'displayLeft': displayLeft,
            'displayRight': displayRight,
            'placedBy': uid,
          });
        } else {
          if (tileLeft == rightEnd) {
            displayLeft = tileLeft;
            displayRight = tileRight;
          } else if (tileRight == rightEnd) {
            displayLeft = tileRight;
            displayRight = tileLeft;
          } else {
            return Transaction.abort();
          }
          nextLeftEnd = leftEnd;
          nextRightEnd = displayRight;
          chain.add({
            'tileLeft': tileLeft,
            'tileRight': tileRight,
            'displayLeft': displayLeft,
            'displayRight': displayRight,
            'placedBy': uid,
          });
        }
      }

      myHand.removeAt(tileIndex);
      handsMap[uid] = myHand;

      final playersMap = deepCastMap(map['players']);
      final myPlayer = deepCastMap(playersMap[uid]);
      myPlayer['handCount'] = myHand.length;
      playersMap[uid] = myPlayer;

      map['boardEnds'] = {'left': nextLeftEnd, 'right': nextRightEnd};
      map['boardChain'] = chain;
      map['playerHands'] = handsMap;
      map['players'] = playersMap;
      map['consecutivePasses'] = 0;
      map['lastUpdated'] = ServerValue.timestamp;

      if (myHand.isEmpty) {
        final points = _sumAllOpponentsPips(handsMap, uid);
        final awarded = points < 5 ? 5 : points;
        myPlayer['score'] =
            ((myPlayer['score'] as num?)?.toInt() ?? 0) + awarded;
        playersMap[uid] = myPlayer;
        map['players'] = playersMap;
        map['status'] = PartyRoomStatus.finished.value;
        map['winnerUid'] = uid;
        map['winReason'] = 'domino';
        map['lastRoundPoints'] = awarded;
      } else {
        final order =
            (map['turnOrder'] as List?)?.map((e) => e.toString()).toList() ??
            playersMap.keys.toList();
        final nextTurn = _nextTurnUid(order, uid);
        map['currentTurn'] = nextTurn;

        // Check if board is blocked (boneyard empty & nobody can play).
        final boneyardCount = (map['boneyardCount'] as num?)?.toInt() ?? 0;
        if (boneyardCount == 0 &&
            !_anyPlayerCanPlay(handsMap, nextLeftEnd, nextRightEnd)) {
          _applyBlockedBoardWin(map, handsMap, playersMap, order);
        }
      }

      return Transaction.success(map);
    });
  }

  /// Draws one tile from the room boneyard for the active player.
  Future<void> drawDominoTile(String roomCode) async {
    _ensureReady();
    final uid = _currentUid!;
    final ref = _roomRef(roomCode);

    await ref.runTransaction((current) {
      if (current == null) return Transaction.abort();
      final map = deepCastMap(current);
      if (map['status'] != PartyRoomStatus.playing.value ||
          map['currentTurn'] != uid) {
        return Transaction.abort();
      }

      final boneyard =
          (map['boneyardTiles'] as List?)?.map((e) => e.toString()).toList() ??
          <String>[];
      if (boneyard.isEmpty) return Transaction.abort();

      final drawn = boneyard.removeLast();
      final handsMap = deepCastMap(map['playerHands']);
      final myHand =
          (handsMap[uid] as List?)?.map((e) => e.toString()).toList() ??
          <String>[];
      myHand.add(drawn);
      handsMap[uid] = myHand;

      final playersMap = deepCastMap(map['players']);
      final myPlayer = deepCastMap(playersMap[uid]);
      myPlayer['handCount'] = myHand.length;
      playersMap[uid] = myPlayer;

      map['boneyardTiles'] = boneyard;
      map['boneyardCount'] = boneyard.length;
      map['playerHands'] = handsMap;
      map['players'] = playersMap;
      map['consecutivePasses'] = 0;
      map['lastUpdated'] = ServerValue.timestamp;

      return Transaction.success(map);
    });
  }

  /// Passes the active player's turn when boneyard is empty and no tile fits.
  Future<void> passDominoTurn(String roomCode) async {
    _ensureReady();
    final uid = _currentUid!;
    final ref = _roomRef(roomCode);

    await ref.runTransaction((current) {
      if (current == null) return Transaction.abort();
      final map = deepCastMap(current);
      if (map['status'] != PartyRoomStatus.playing.value ||
          map['currentTurn'] != uid) {
        return Transaction.abort();
      }

      final boneyardCount = (map['boneyardCount'] as num?)?.toInt() ?? 0;
      if (boneyardCount > 0) return Transaction.abort();

      final playersMap = deepCastMap(map['players']);
      final handsMap = deepCastMap(map['playerHands']);
      final order =
          (map['turnOrder'] as List?)?.map((e) => e.toString()).toList() ??
          playersMap.keys.toList();

      final passes = ((map['consecutivePasses'] as num?)?.toInt() ?? 0) + 1;
      map['consecutivePasses'] = passes;
      map['lastUpdated'] = ServerValue.timestamp;

      if (passes >= order.length) {
        _applyBlockedBoardWin(map, handsMap, playersMap, order);
      } else {
        map['currentTurn'] = _nextTurnUid(order, uid);
      }

      return Transaction.success(map);
    });
  }

  void _ensureReady() {
    if (!_isReady || _currentUid == null) {
      throw StateError(
        _statusMessage ?? 'Firebase is not connected yet. Check config files.',
      );
    }
  }

  static String _encodeTile(int a, int b) {
    final lo = math.min(a, b);
    final hi = math.max(a, b);
    return '$lo-$hi';
  }

  static List<String> _generateShuffledDoubleSix() {
    final tiles = <String>[];
    for (var i = 0; i <= 6; i++) {
      for (var j = i; j <= 6; j++) {
        tiles.add('$i-$j');
      }
    }
    tiles.shuffle(math.Random.secure());
    return tiles;
  }

  static int _pipSumOfEncoded(String tile) {
    final parts = tile.split('-');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) + (int.tryParse(parts[1]) ?? 0);
  }

  static String _pickStartingPlayerUid(
    Map<String, List<String>> hands,
    List<String> order,
  ) {
    var bestUid = order.first;
    var bestDouble = -1;
    var bestPip = -1;

    for (final uid in order) {
      final hand = hands[uid] ?? const [];
      for (final tile in hand) {
        final parts = tile.split('-');
        final a = int.tryParse(parts[0]) ?? 0;
        final b = int.tryParse(parts[1]) ?? 0;
        if (a == b && a > bestDouble) {
          bestDouble = a;
          bestUid = uid;
        } else if (bestDouble == -1 && (a + b) > bestPip) {
          bestPip = a + b;
          bestUid = uid;
        }
      }
    }
    return bestUid;
  }

  static String _nextTurnUid(List<String> order, String currentUid) {
    final idx = order.indexOf(currentUid);
    if (idx == -1) return order.first;
    return order[(idx + 1) % order.length];
  }

  static bool _anyPlayerCanPlay(
    Map<String, dynamic> handsMap,
    int leftEnd,
    int rightEnd,
  ) {
    for (final value in handsMap.values) {
      if (value is! List) continue;
      for (final raw in value) {
        final parts = raw.toString().split('-');
        if (parts.length != 2) continue;
        final a = int.tryParse(parts[0]) ?? -1;
        final b = int.tryParse(parts[1]) ?? -1;
        if (a == leftEnd || b == leftEnd || a == rightEnd || b == rightEnd) {
          return true;
        }
      }
    }
    return false;
  }

  static int _sumAllOpponentsPips(
    Map<String, dynamic> handsMap,
    String winnerUid,
  ) {
    var sum = 0;
    handsMap.forEach((uid, value) {
      if (uid == winnerUid || value is! List) return;
      for (final raw in value) {
        sum += _pipSumOfEncoded(raw.toString());
      }
    });
    return sum;
  }

  static void _applyBlockedBoardWin(
    Map<String, dynamic> map,
    Map<String, dynamic> handsMap,
    Map<String, dynamic> playersMap,
    List<String> order,
  ) {
    var winnerUid = order.first;
    var lowestPips = 9999;

    for (final uid in order) {
      final rawHand = handsMap[uid];
      var pipTotal = 0;
      if (rawHand is List) {
        for (final raw in rawHand) {
          pipTotal += _pipSumOfEncoded(raw.toString());
        }
      }
      if (pipTotal < lowestPips) {
        lowestPips = pipTotal;
        winnerUid = uid;
      }
    }

    final points = _sumAllOpponentsPips(handsMap, winnerUid);
    final awarded = points < 5 ? 5 : points;
    final winnerData = deepCastMap(playersMap[winnerUid]);
    winnerData['score'] =
        ((winnerData['score'] as num?)?.toInt() ?? 0) + awarded;
    playersMap[winnerUid] = winnerData;

    map['players'] = playersMap;
    map['status'] = PartyRoomStatus.finished.value;
    map['winnerUid'] = winnerUid;
    map['winReason'] = 'blocked';
    map['lastRoundPoints'] = awarded;
  }
}
