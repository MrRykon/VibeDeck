import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_profile.dart';
import '../screens/party_bounties_and_forfeits_sheet.dart';
import '../services/ad_manager.dart';
import '../services/profile_storage_service.dart';
import '../theme/vibe_theme.dart';
import '../widgets/cartoon_widgets.dart';
import '../widgets/neon_confetti_overlay.dart';
import 'game_definition.dart';

// ---------------------------------------------------------------------------
// Core Chess Models & Pure Dart Engine
// ---------------------------------------------------------------------------

/// Side to move or piece allegiance.
enum ChessColor {
  white,
  black;

  ChessColor get opposite =>
      this == ChessColor.white ? ChessColor.black : ChessColor.white;

  String get label => this == ChessColor.white ? 'White' : 'Black';
}

/// Standard Chess piece types with classical centipawn values.
enum ChessPieceType {
  pawn(100, ''),
  knight(320, 'N'),
  bishop(330, 'B'),
  rook(500, 'R'),
  queen(900, 'Q'),
  king(20000, 'K');

  const ChessPieceType(this.materialValue, this.letter);

  final int materialValue;
  final String letter;
}

/// Immutable chess piece occupying a board square.
class ChessPiece {
  const ChessPiece(this.color, this.type);

  final ChessColor color;
  final ChessPieceType type;

  String get label => '${color.label} ${type.name}';

  String get fenChar {
    final c = switch (type) {
      ChessPieceType.pawn => 'p',
      ChessPieceType.knight => 'n',
      ChessPieceType.bishop => 'b',
      ChessPieceType.rook => 'r',
      ChessPieceType.queen => 'q',
      ChessPieceType.king => 'k',
    };
    return color == ChessColor.white ? c.toUpperCase() : c;
  }

  String get symbol {
    return switch ((color, type)) {
      (ChessColor.white, ChessPieceType.king) => '♔',
      (ChessColor.white, ChessPieceType.queen) => '♕',
      (ChessColor.white, ChessPieceType.rook) => '♖',
      (ChessColor.white, ChessPieceType.bishop) => '♗',
      (ChessColor.white, ChessPieceType.knight) => '♘',
      (ChessColor.white, ChessPieceType.pawn) => '♙',
      (ChessColor.black, ChessPieceType.king) => '♚',
      (ChessColor.black, ChessPieceType.queen) => '♛',
      (ChessColor.black, ChessPieceType.rook) => '♜',
      (ChessColor.black, ChessPieceType.bishop) => '♝',
      (ChessColor.black, ChessPieceType.knight) => '♞',
      (ChessColor.black, ChessPieceType.pawn) => '♟',
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChessPiece && color == other.color && type == other.type;

  @override
  int get hashCode => Object.hash(color, type);
}

/// A single chess move with special flags and optional recorded SAN string.
class ChessMove {
  const ChessMove({
    required this.from,
    required this.to,
    this.promotion,
    this.isEnPassant = false,
    this.isCastleKingside = false,
    this.isCastleQueenside = false,
    this.captured,
    this.san = '',
  });

  final int from;
  final int to;
  final ChessPieceType? promotion;
  final bool isEnPassant;
  final bool isCastleKingside;
  final bool isCastleQueenside;
  final ChessPiece? captured;
  final String san;

  ChessMove copyWith({ChessPiece? captured, String? san}) {
    return ChessMove(
      from: from,
      to: to,
      promotion: promotion,
      isEnPassant: isEnPassant,
      isCastleKingside: isCastleKingside,
      isCastleQueenside: isCastleQueenside,
      captured: captured ?? this.captured,
      san: san ?? this.san,
    );
  }

  bool matchesCoords(int fromSq, int toSq, {ChessPieceType? promo}) =>
      from == fromSq && to == toSq && (promo == null || promotion == promo);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChessMove &&
          from == other.from &&
          to == other.to &&
          promotion == other.promotion &&
          isEnPassant == other.isEnPassant &&
          isCastleKingside == other.isCastleKingside &&
          isCastleQueenside == other.isCastleQueenside;

  @override
  int get hashCode => Object.hash(
    from,
    to,
    promotion,
    isEnPassant,
    isCastleKingside,
    isCastleQueenside,
  );
}

/// Terminal or active status of a chess match.
enum ChessGameStatus {
  playing,
  checkmate,
  stalemate,
  insufficientMaterial,
  fiftyMoveRule,
  threefoldRepetition,
  timeout,
  resigned,
}

class _UndoSnapshot {
  const _UndoSnapshot({
    required this.move,
    required this.capturedSquare,
    required this.capturedPiece,
    required this.prevWhiteCastleK,
    required this.prevWhiteCastleQ,
    required this.prevBlackCastleK,
    required this.prevBlackCastleQ,
    required this.prevEnPassantSquare,
    required this.prevHalfMoveClock,
    required this.prevFullMoveNumber,
    required this.prevPositionKey,
    required this.prevStatus,
    required this.prevWinner,
  });

  final ChessMove move;
  final int? capturedSquare;
  final ChessPiece? capturedPiece;
  final bool prevWhiteCastleK;
  final bool prevWhiteCastleQ;
  final bool prevBlackCastleK;
  final bool prevBlackCastleQ;
  final int? prevEnPassantSquare;
  final int prevHalfMoveClock;
  final int prevFullMoveNumber;
  final String prevPositionKey;
  final ChessGameStatus prevStatus;
  final ChessColor? prevWinner;
}

/// Full pure-Dart Chess engine (`0..63`, row 0 = rank 8, row 7 = rank 1).
class ChessEngine {
  ChessEngine({String? fen}) : board = List<ChessPiece?>.filled(64, null) {
    loadFen(fen ?? startingFen);
  }

  static const String startingFen =
      'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

  final List<ChessPiece?> board;
  final List<ChessMove> moveHistory = [];
  final List<_UndoSnapshot> _undoStack = [];
  final Map<String, int> positionCounts = {};

  ChessColor sideToMove = ChessColor.white;
  bool whiteCastleK = true;
  bool whiteCastleQ = true;
  bool blackCastleK = true;
  bool blackCastleQ = true;
  int? enPassantSquare;
  int halfMoveClock = 0;
  int fullMoveNumber = 1;
  ChessGameStatus status = ChessGameStatus.playing;
  ChessColor? winner;

  static int squareOf(int row, int col) => row * 8 + col;
  static int rowOf(int sq) => sq >> 3;
  static int colOf(int sq) => sq & 7;

  static bool inBounds(int row, int col) =>
      row >= 0 && row < 8 && col >= 0 && col < 8;

  static String algebraic(int sq) {
    final file = String.fromCharCode('a'.codeUnitAt(0) + colOf(sq));
    final rank = 8 - rowOf(sq);
    return '$file$rank';
  }

  static int fromAlgebraic(String coord) {
    final clean = coord.trim().toLowerCase();
    final col = clean.codeUnitAt(0) - 'a'.codeUnitAt(0);
    final row = 8 - int.parse(clean.substring(1, 2));
    return squareOf(row, col);
  }

  /// Creates an independent deep copy for AI search and hint evaluation.
  ChessEngine clone() {
    final copy = ChessEngine._blank();
    for (var i = 0; i < 64; i++) {
      copy.board[i] = board[i];
    }
    copy.sideToMove = sideToMove;
    copy.whiteCastleK = whiteCastleK;
    copy.whiteCastleQ = whiteCastleQ;
    copy.blackCastleK = blackCastleK;
    copy.blackCastleQ = blackCastleQ;
    copy.enPassantSquare = enPassantSquare;
    copy.halfMoveClock = halfMoveClock;
    copy.fullMoveNumber = fullMoveNumber;
    copy.status = status;
    copy.winner = winner;
    copy.positionCounts.addAll(positionCounts);
    return copy;
  }

  ChessEngine._blank() : board = List<ChessPiece?>.filled(64, null);

  /// Loads a standard FEN string and resets history/status.
  void loadFen(String fen) {
    for (var i = 0; i < 64; i++) {
      board[i] = null;
    }
    moveHistory.clear();
    _undoStack.clear();
    positionCounts.clear();

    final parts = fen.trim().split(RegExp(r'\s+'));
    final ranks = parts[0].split('/');
    for (var r = 0; r < 8 && r < ranks.length; r++) {
      var c = 0;
      for (final rune in ranks[r].runes) {
        final ch = String.fromCharCode(rune);
        final digit = int.tryParse(ch);
        if (digit != null) {
          c += digit;
        } else {
          final piece = _pieceFromFenChar(ch);
          if (piece != null && c < 8) {
            board[squareOf(r, c)] = piece;
          }
          c++;
        }
      }
    }

    sideToMove = (parts.length > 1 && parts[1] == 'b')
        ? ChessColor.black
        : ChessColor.white;

    final castling = parts.length > 2 ? parts[2] : '-';
    whiteCastleK = castling.contains('K');
    whiteCastleQ = castling.contains('Q');
    blackCastleK = castling.contains('k');
    blackCastleQ = castling.contains('q');

    final ep = parts.length > 3 ? parts[3] : '-';
    enPassantSquare = (ep == '-' || ep.length < 2) ? null : fromAlgebraic(ep);

    halfMoveClock = parts.length > 4 ? (int.tryParse(parts[4]) ?? 0) : 0;
    fullMoveNumber = parts.length > 5 ? (int.tryParse(parts[5]) ?? 1) : 1;

    status = ChessGameStatus.playing;
    winner = null;

    final key = _positionKey();
    positionCounts[key] = 1;
    _refreshTerminalStatus();
  }

  static ChessPiece? _pieceFromFenChar(String ch) {
    final isWhite = ch == ch.toUpperCase();
    final color = isWhite ? ChessColor.white : ChessColor.black;
    final type = switch (ch.toLowerCase()) {
      'p' => ChessPieceType.pawn,
      'n' => ChessPieceType.knight,
      'b' => ChessPieceType.bishop,
      'r' => ChessPieceType.rook,
      'q' => ChessPieceType.queen,
      'k' => ChessPieceType.king,
      _ => null,
    };
    return type == null ? null : ChessPiece(color, type);
  }

  bool get isGameOver => status != ChessGameStatus.playing;

  /// Returns the square holding [color]'s king, or `-1` if missing.
  int findKing(ChessColor color) {
    for (var sq = 0; sq < 64; sq++) {
      final p = board[sq];
      if (p != null && p.color == color && p.type == ChessPieceType.king) {
        return sq;
      }
    }
    return -1;
  }

  /// True when [sq] is attacked by any piece belonging to [byColor].
  bool isSquareAttacked(int sq, ChessColor byColor) {
    final r = rowOf(sq);
    final c = colOf(sq);

    // Pawn attacks.
    final pawnRow = byColor == ChessColor.white ? r + 1 : r - 1;
    for (final dc in const [-1, 1]) {
      final pc = c + dc;
      if (inBounds(pawnRow, pc)) {
        final p = board[squareOf(pawnRow, pc)];
        if (p != null && p.color == byColor && p.type == ChessPieceType.pawn) {
          return true;
        }
      }
    }

    // Knight attacks.
    const knightDeltas = [
      (-2, -1),
      (-2, 1),
      (-1, -2),
      (-1, 2),
      (1, -2),
      (1, 2),
      (2, -1),
      (2, 1),
    ];
    for (final (dr, dc) in knightDeltas) {
      final nr = r + dr;
      final nc = c + dc;
      if (inBounds(nr, nc)) {
        final p = board[squareOf(nr, nc)];
        if (p != null &&
            p.color == byColor &&
            p.type == ChessPieceType.knight) {
          return true;
        }
      }
    }

    // King attacks.
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final kr = r + dr;
        final kc = c + dc;
        if (inBounds(kr, kc)) {
          final p = board[squareOf(kr, kc)];
          if (p != null &&
              p.color == byColor &&
              p.type == ChessPieceType.king) {
            return true;
          }
        }
      }
    }

    // Orthogonal sliders (rook, queen).
    const orthoDirs = [(-1, 0), (1, 0), (0, -1), (0, 1)];
    for (final (dr, dc) in orthoDirs) {
      var cr = r + dr;
      var cc = c + dc;
      while (inBounds(cr, cc)) {
        final p = board[squareOf(cr, cc)];
        if (p != null) {
          if (p.color == byColor &&
              (p.type == ChessPieceType.rook ||
                  p.type == ChessPieceType.queen)) {
            return true;
          }
          break;
        }
        cr += dr;
        cc += dc;
      }
    }

    // Diagonal sliders (bishop, queen).
    const diagDirs = [(-1, -1), (-1, 1), (1, -1), (1, 1)];
    for (final (dr, dc) in diagDirs) {
      var cr = r + dr;
      var cc = c + dc;
      while (inBounds(cr, cc)) {
        final p = board[squareOf(cr, cc)];
        if (p != null) {
          if (p.color == byColor &&
              (p.type == ChessPieceType.bishop ||
                  p.type == ChessPieceType.queen)) {
            return true;
          }
          break;
        }
        cr += dr;
        cc += dc;
      }
    }

    return false;
  }

  /// True when [color]'s king is currently in check.
  bool isInCheck(ChessColor color) {
    final kingSq = findKing(color);
    if (kingSq < 0) return false;
    return isSquareAttacked(kingSq, color.opposite);
  }

  /// Generates all legal moves for the side to move (optionally scoped to [fromSquare]).
  List<ChessMove> legalMoves({int? fromSquare}) {
    if (status != ChessGameStatus.playing) return const [];
    final pseudo = _pseudoLegalMoves(fromSquare: fromSquare);
    final legal = <ChessMove>[];
    final movingColor = sideToMove;

    for (final move in pseudo) {
      final snap = _applyRawMove(move);
      final leavesOwnKingInCheck = isInCheck(movingColor);
      _revertRawMove(snap);
      if (!leavesOwnKingInCheck) {
        legal.add(move);
      }
    }
    return legal;
  }

  List<ChessMove> _pseudoLegalMoves({int? fromSquare}) {
    final moves = <ChessMove>[];
    final startSq = fromSquare ?? 0;
    final endSq = fromSquare ?? 63;

    for (var sq = startSq; sq <= endSq; sq++) {
      final piece = board[sq];
      if (piece == null || piece.color != sideToMove) continue;
      final r = rowOf(sq);
      final c = colOf(sq);

      switch (piece.type) {
        case ChessPieceType.pawn:
          _addPawnMoves(moves, sq, r, c, piece.color);
        case ChessPieceType.knight:
          _addKnightMoves(moves, sq, r, c, piece.color);
        case ChessPieceType.bishop:
          _addSliderMoves(moves, sq, r, c, piece.color, const [
            (-1, -1),
            (-1, 1),
            (1, -1),
            (1, 1),
          ]);
        case ChessPieceType.rook:
          _addSliderMoves(moves, sq, r, c, piece.color, const [
            (-1, 0),
            (1, 0),
            (0, -1),
            (0, 1),
          ]);
        case ChessPieceType.queen:
          _addSliderMoves(moves, sq, r, c, piece.color, const [
            (-1, -1),
            (-1, 1),
            (1, -1),
            (1, 1),
            (-1, 0),
            (1, 0),
            (0, -1),
            (0, 1),
          ]);
        case ChessPieceType.king:
          _addKingMoves(moves, sq, r, c, piece.color);
      }
    }
    return moves;
  }

  void _addPawnMoves(
    List<ChessMove> moves,
    int sq,
    int r,
    int c,
    ChessColor color,
  ) {
    final dir = color == ChessColor.white ? -1 : 1;
    final startRow = color == ChessColor.white ? 6 : 1;
    final promoRow = color == ChessColor.white ? 0 : 7;

    void emitPawnMove(int to, {ChessPiece? captured, bool isEp = false}) {
      if (rowOf(to) == promoRow) {
        for (final promo in const [
          ChessPieceType.queen,
          ChessPieceType.rook,
          ChessPieceType.bishop,
          ChessPieceType.knight,
        ]) {
          moves.add(
            ChessMove(
              from: sq,
              to: to,
              promotion: promo,
              captured: captured,
              isEnPassant: isEp,
            ),
          );
        }
      } else {
        moves.add(
          ChessMove(from: sq, to: to, captured: captured, isEnPassant: isEp),
        );
      }
    }

    // One-step push.
    final r1 = r + dir;
    if (inBounds(r1, c)) {
      final oneSq = squareOf(r1, c);
      if (board[oneSq] == null) {
        emitPawnMove(oneSq);
        // Two-step initial push.
        if (r == startRow) {
          final twoSq = squareOf(r + dir * 2, c);
          if (board[twoSq] == null) {
            moves.add(ChessMove(from: sq, to: twoSq));
          }
        }
      }
    }

    // Captures & en passant.
    for (final dc in const [-1, 1]) {
      final nc = c + dc;
      if (!inBounds(r1, nc)) continue;
      final targetSq = squareOf(r1, nc);
      final targetPiece = board[targetSq];
      if (targetPiece != null && targetPiece.color != color) {
        emitPawnMove(targetSq, captured: targetPiece);
      } else if (enPassantSquare != null && targetSq == enPassantSquare) {
        final capturedSq = squareOf(r, nc);
        final epPawn = board[capturedSq];
        if (epPawn != null &&
            epPawn.color != color &&
            epPawn.type == ChessPieceType.pawn) {
          emitPawnMove(targetSq, captured: epPawn, isEp: true);
        }
      }
    }
  }

  void _addKnightMoves(
    List<ChessMove> moves,
    int sq,
    int r,
    int c,
    ChessColor color,
  ) {
    const deltas = [
      (-2, -1),
      (-2, 1),
      (-1, -2),
      (-1, 2),
      (1, -2),
      (1, 2),
      (2, -1),
      (2, 1),
    ];
    for (final (dr, dc) in deltas) {
      final nr = r + dr;
      final nc = c + dc;
      if (!inBounds(nr, nc)) continue;
      final to = squareOf(nr, nc);
      final occupant = board[to];
      if (occupant == null || occupant.color != color) {
        moves.add(ChessMove(from: sq, to: to, captured: occupant));
      }
    }
  }

  void _addSliderMoves(
    List<ChessMove> moves,
    int sq,
    int r,
    int c,
    ChessColor color,
    List<(int, int)> dirs,
  ) {
    for (final (dr, dc) in dirs) {
      var nr = r + dr;
      var nc = c + dc;
      while (inBounds(nr, nc)) {
        final to = squareOf(nr, nc);
        final occupant = board[to];
        if (occupant == null) {
          moves.add(ChessMove(from: sq, to: to));
        } else {
          if (occupant.color != color) {
            moves.add(ChessMove(from: sq, to: to, captured: occupant));
          }
          break;
        }
        nr += dr;
        nc += dc;
      }
    }
  }

  void _addKingMoves(
    List<ChessMove> moves,
    int sq,
    int r,
    int c,
    ChessColor color,
  ) {
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final nr = r + dr;
        final nc = c + dc;
        if (!inBounds(nr, nc)) continue;
        final to = squareOf(nr, nc);
        final occupant = board[to];
        if (occupant == null || occupant.color != color) {
          moves.add(ChessMove(from: sq, to: to, captured: occupant));
        }
      }
    }

    // Castling checks (rights, empty transit squares including b-file, safety).
    final enemy = color.opposite;
    if (color == ChessColor.white && sq == 60) {
      if (!isSquareAttacked(60, enemy)) {
        if (whiteCastleK &&
            board[61] == null &&
            board[62] == null &&
            board[63]?.type == ChessPieceType.rook &&
            board[63]?.color == ChessColor.white &&
            !isSquareAttacked(61, enemy) &&
            !isSquareAttacked(62, enemy)) {
          moves.add(const ChessMove(from: 60, to: 62, isCastleKingside: true));
        }
        if (whiteCastleQ &&
            board[59] == null &&
            board[58] == null &&
            board[57] == null &&
            board[56]?.type == ChessPieceType.rook &&
            board[56]?.color == ChessColor.white &&
            !isSquareAttacked(59, enemy) &&
            !isSquareAttacked(58, enemy)) {
          moves.add(const ChessMove(from: 60, to: 58, isCastleQueenside: true));
        }
      }
    } else if (color == ChessColor.black && sq == 4) {
      if (!isSquareAttacked(4, enemy)) {
        if (blackCastleK &&
            board[5] == null &&
            board[6] == null &&
            board[7]?.type == ChessPieceType.rook &&
            board[7]?.color == ChessColor.black &&
            !isSquareAttacked(5, enemy) &&
            !isSquareAttacked(6, enemy)) {
          moves.add(const ChessMove(from: 4, to: 6, isCastleKingside: true));
        }
        if (blackCastleQ &&
            board[3] == null &&
            board[2] == null &&
            board[1] == null &&
            board[0]?.type == ChessPieceType.rook &&
            board[0]?.color == ChessColor.black &&
            !isSquareAttacked(3, enemy) &&
            !isSquareAttacked(2, enemy)) {
          moves.add(const ChessMove(from: 4, to: 2, isCastleQueenside: true));
        }
      }
    }
  }

  _UndoSnapshot _applyRawMove(ChessMove move) {
    final movingPiece = board[move.from]!;
    final prevKey = _positionKey();
    int? capturedSq;
    ChessPiece? capturedPiece;

    if (move.isEnPassant) {
      capturedSq = squareOf(rowOf(move.from), colOf(move.to));
      capturedPiece = board[capturedSq];
      board[capturedSq] = null;
    } else if (board[move.to] != null) {
      capturedSq = move.to;
      capturedPiece = board[move.to];
    }

    final snap = _UndoSnapshot(
      move: move.copyWith(captured: capturedPiece),
      capturedSquare: capturedSq,
      capturedPiece: capturedPiece,
      prevWhiteCastleK: whiteCastleK,
      prevWhiteCastleQ: whiteCastleQ,
      prevBlackCastleK: blackCastleK,
      prevBlackCastleQ: blackCastleQ,
      prevEnPassantSquare: enPassantSquare,
      prevHalfMoveClock: halfMoveClock,
      prevFullMoveNumber: fullMoveNumber,
      prevPositionKey: prevKey,
      prevStatus: status,
      prevWinner: winner,
    );

    board[move.from] = null;
    board[move.to] = move.promotion != null
        ? ChessPiece(movingPiece.color, move.promotion!)
        : movingPiece;

    if (move.isCastleKingside) {
      if (movingPiece.color == ChessColor.white) {
        board[61] = board[63];
        board[63] = null;
      } else {
        board[5] = board[7];
        board[7] = null;
      }
    } else if (move.isCastleQueenside) {
      if (movingPiece.color == ChessColor.white) {
        board[59] = board[56];
        board[56] = null;
      } else {
        board[3] = board[0];
        board[0] = null;
      }
    }

    // Update castling rights when kings/rooks move OR rooks are captured.
    if (movingPiece.type == ChessPieceType.king) {
      if (movingPiece.color == ChessColor.white) {
        whiteCastleK = false;
        whiteCastleQ = false;
      } else {
        blackCastleK = false;
        blackCastleQ = false;
      }
    }
    if (move.from == 63 || move.to == 63) whiteCastleK = false;
    if (move.from == 56 || move.to == 56) whiteCastleQ = false;
    if (move.from == 7 || move.to == 7) blackCastleK = false;
    if (move.from == 0 || move.to == 0) blackCastleQ = false;

    // Update en passant square.
    if (movingPiece.type == ChessPieceType.pawn &&
        (rowOf(move.to) - rowOf(move.from)).abs() == 2) {
      enPassantSquare = squareOf(
        (rowOf(move.from) + rowOf(move.to)) ~/ 2,
        colOf(move.from),
      );
    } else {
      enPassantSquare = null;
    }

    if (movingPiece.type == ChessPieceType.pawn || capturedPiece != null) {
      halfMoveClock = 0;
    } else {
      halfMoveClock += 1;
    }

    if (sideToMove == ChessColor.black) {
      fullMoveNumber += 1;
    }
    sideToMove = sideToMove.opposite;
    return snap;
  }

  void _revertRawMove(_UndoSnapshot snap) {
    sideToMove = sideToMove.opposite;
    final movedNow = board[snap.move.to]!;
    final restoredMoving = snap.move.promotion != null
        ? ChessPiece(movedNow.color, ChessPieceType.pawn)
        : movedNow;

    board[snap.move.from] = restoredMoving;
    board[snap.move.to] = null;

    if (snap.capturedSquare != null && snap.capturedPiece != null) {
      board[snap.capturedSquare!] = snap.capturedPiece;
    }

    if (snap.move.isCastleKingside) {
      if (restoredMoving.color == ChessColor.white) {
        board[63] = board[61];
        board[61] = null;
      } else {
        board[7] = board[5];
        board[5] = null;
      }
    } else if (snap.move.isCastleQueenside) {
      if (restoredMoving.color == ChessColor.white) {
        board[56] = board[59];
        board[59] = null;
      } else {
        board[0] = board[3];
        board[3] = null;
      }
    }

    whiteCastleK = snap.prevWhiteCastleK;
    whiteCastleQ = snap.prevWhiteCastleQ;
    blackCastleK = snap.prevBlackCastleK;
    blackCastleQ = snap.prevBlackCastleQ;
    enPassantSquare = snap.prevEnPassantSquare;
    halfMoveClock = snap.prevHalfMoveClock;
    fullMoveNumber = snap.prevFullMoveNumber;
    status = snap.prevStatus;
    winner = snap.prevWinner;
  }

  /// Validates and plays [move], generating SAN notation and checking game end.
  bool makeMove(ChessMove move, {bool recordHistory = true}) {
    if (status != ChessGameStatus.playing) return false;
    final candidates = legalMoves(fromSquare: move.from);
    ChessMove? matched;
    for (final c in candidates) {
      if (c.from == move.from &&
          c.to == move.to &&
          c.promotion == move.promotion) {
        matched = c;
        break;
      }
    }
    if (matched == null) return false;

    String baseSan = '';
    if (recordHistory) {
      baseSan = _buildBaseSan(matched, candidates);
    }

    final snap = _applyRawMove(matched);
    final posKey = _positionKey();
    positionCounts[posKey] = (positionCounts[posKey] ?? 0) + 1;

    _refreshTerminalStatus();

    String finalSan = baseSan;
    if (recordHistory) {
      if (status == ChessGameStatus.checkmate) {
        finalSan += '#';
      } else if (isInCheck(sideToMove)) {
        finalSan += '+';
      }
      final recorded = matched.copyWith(
        captured: snap.capturedPiece,
        san: finalSan,
      );
      moveHistory.add(recorded);
    }
    _undoStack.add(snap);
    return true;
  }

  String _buildBaseSan(ChessMove move, List<ChessMove> fromCandidates) {
    if (move.isCastleKingside) return 'O-O';
    if (move.isCastleQueenside) return 'O-O-O';

    final piece = board[move.from]!;
    final isCapture = move.captured != null || move.isEnPassant;
    final buf = StringBuffer();

    if (piece.type == ChessPieceType.pawn) {
      if (isCapture) {
        buf.write(String.fromCharCode('a'.codeUnitAt(0) + colOf(move.from)));
        buf.write('x');
      }
      buf.write(algebraic(move.to));
      if (move.promotion != null) {
        buf.write('=${move.promotion!.letter}');
      }
      return buf.toString();
    }

    buf.write(piece.type.letter);
    // Disambiguate if another same-type piece can reach move.to.
    final others = legalMoves().where(
      (m) =>
          m.from != move.from &&
          m.to == move.to &&
          board[m.from]?.type == piece.type,
    );
    if (others.isNotEmpty) {
      final sameFile = others.any((m) => colOf(m.from) == colOf(move.from));
      final sameRank = others.any((m) => rowOf(m.from) == rowOf(move.from));
      if (!sameFile) {
        buf.write(String.fromCharCode('a'.codeUnitAt(0) + colOf(move.from)));
      } else if (!sameRank) {
        buf.write(8 - rowOf(move.from));
      } else {
        buf.write(algebraic(move.from));
      }
    }
    if (isCapture) buf.write('x');
    buf.write(algebraic(move.to));
    return buf.toString();
  }

  /// Undoes the most recent half-move, returning `true` if a move was reverted.
  bool undoMove() {
    if (_undoStack.isEmpty) return false;
    final currentKey = _positionKey();
    final currentCount = positionCounts[currentKey] ?? 0;
    if (currentCount <= 1) {
      positionCounts.remove(currentKey);
    } else {
      positionCounts[currentKey] = currentCount - 1;
    }

    final snap = _undoStack.removeLast();
    _revertRawMove(snap);
    if (moveHistory.isNotEmpty) {
      moveHistory.removeLast();
    }
    return true;
  }

  /// Forfeits the game on behalf of [color].
  void resign(ChessColor color) {
    if (status != ChessGameStatus.playing) return;
    status = ChessGameStatus.resigned;
    winner = color.opposite;
  }

  /// Ends the game on time expiration; draws if opponent lacks mating material.
  void flagTimeout(ChessColor flaggedColor) {
    if (status != ChessGameStatus.playing) return;
    final opponent = flaggedColor.opposite;
    if (_hasInsufficientMatingMaterialFor(opponent)) {
      status = ChessGameStatus.insufficientMaterial;
      winner = null;
      return;
    }
    status = ChessGameStatus.timeout;
    winner = opponent;
  }

  void _refreshTerminalStatus() {
    final nextMoves = legalMoves();
    if (nextMoves.isEmpty) {
      if (isInCheck(sideToMove)) {
        status = ChessGameStatus.checkmate;
        winner = sideToMove.opposite;
      } else {
        status = ChessGameStatus.stalemate;
        winner = null;
      }
      return;
    }

    if (_isInsufficientMaterial()) {
      status = ChessGameStatus.insufficientMaterial;
      winner = null;
      return;
    }
    if (halfMoveClock >= 100) {
      status = ChessGameStatus.fiftyMoveRule;
      winner = null;
      return;
    }
    if ((positionCounts[_positionKey()] ?? 0) >= 3) {
      status = ChessGameStatus.threefoldRepetition;
      winner = null;
      return;
    }
    status = ChessGameStatus.playing;
    winner = null;
  }

  bool _hasInsufficientMatingMaterialFor(ChessColor color) {
    var knights = 0;
    var bishops = 0;
    for (final p in board) {
      if (p == null || p.color != color) continue;
      if (p.type == ChessPieceType.pawn ||
          p.type == ChessPieceType.rook ||
          p.type == ChessPieceType.queen) {
        return false;
      }
      if (p.type == ChessPieceType.knight) knights++;
      if (p.type == ChessPieceType.bishop) bishops++;
    }
    return (knights + bishops) <= 1;
  }

  bool _isInsufficientMaterial() {
    final whiteNonKing = <({ChessPieceType type, int sq})>[];
    final blackNonKing = <({ChessPieceType type, int sq})>[];
    for (var sq = 0; sq < 64; sq++) {
      final p = board[sq];
      if (p == null || p.type == ChessPieceType.king) continue;
      if (p.type == ChessPieceType.pawn ||
          p.type == ChessPieceType.rook ||
          p.type == ChessPieceType.queen) {
        return false;
      }
      if (p.color == ChessColor.white) {
        whiteNonKing.add((type: p.type, sq: sq));
      } else {
        blackNonKing.add((type: p.type, sq: sq));
      }
    }

    if (whiteNonKing.isEmpty && blackNonKing.isEmpty) return true;
    if (whiteNonKing.length == 1 && blackNonKing.isEmpty) return true;
    if (blackNonKing.length == 1 && whiteNonKing.isEmpty) return true;
    if (whiteNonKing.length == 1 &&
        blackNonKing.length == 1 &&
        whiteNonKing.first.type == ChessPieceType.bishop &&
        blackNonKing.first.type == ChessPieceType.bishop) {
      final wDark =
          (rowOf(whiteNonKing.first.sq) + colOf(whiteNonKing.first.sq)) % 2;
      final bDark =
          (rowOf(blackNonKing.first.sq) + colOf(blackNonKing.first.sq)) % 2;
      return wDark == bDark;
    }
    return false;
  }

  String _positionKey() {
    final buf = StringBuffer();
    for (var i = 0; i < 64; i++) {
      buf.write(board[i]?.fenChar ?? '.');
    }
    buf.write(sideToMove == ChessColor.white ? 'w' : 'b');
    buf.write(whiteCastleK ? 'K' : '-');
    buf.write(whiteCastleQ ? 'Q' : '-');
    buf.write(blackCastleK ? 'k' : '-');
    buf.write(blackCastleQ ? 'q' : '-');
    buf.write(enPassantSquare ?? -1);
    return buf.toString();
  }

  /// Captured enemy pieces taken by White (sorted highest value first).
  List<ChessPiece> get capturedByWhite {
    final list = <ChessPiece>[];
    for (final m in moveHistory) {
      if (m.captured != null && m.captured!.color == ChessColor.black) {
        list.add(m.captured!);
      }
    }
    list.sort((a, b) => b.type.materialValue.compareTo(a.type.materialValue));
    return list;
  }

  /// Captured enemy pieces taken by Black (sorted highest value first).
  List<ChessPiece> get capturedByBlack {
    final list = <ChessPiece>[];
    for (final m in moveHistory) {
      if (m.captured != null && m.captured!.color == ChessColor.white) {
        list.add(m.captured!);
      }
    }
    list.sort((a, b) => b.type.materialValue.compareTo(a.type.materialValue));
    return list;
  }

  /// Material lead in standard points (e.g., `+3` for a minor piece up).
  int materialAdvantageFor(ChessColor color) {
    var whitePts = 0;
    var blackPts = 0;
    for (final p in board) {
      if (p == null || p.type == ChessPieceType.king) continue;
      final v = p.type.materialValue ~/ 100;
      if (p.color == ChessColor.white) {
        whitePts += v;
      } else {
        blackPts += v;
      }
    }
    return color == ChessColor.white
        ? whitePts - blackPts
        : blackPts - whitePts;
  }

  static const List<int> _pawnPst = [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    50,
    50,
    50,
    50,
    50,
    50,
    50,
    50,
    10,
    10,
    20,
    30,
    30,
    20,
    10,
    10,
    5,
    5,
    10,
    28,
    28,
    10,
    5,
    5,
    0,
    0,
    0,
    24,
    24,
    0,
    0,
    0,
    5,
    -5,
    -10,
    0,
    0,
    -10,
    -5,
    5,
    5,
    10,
    10,
    -20,
    -20,
    10,
    10,
    5,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ];

  static const List<int> _knightPst = [
    -50,
    -40,
    -30,
    -30,
    -30,
    -30,
    -40,
    -50,
    -40,
    -20,
    0,
    0,
    0,
    0,
    -20,
    -40,
    -30,
    0,
    10,
    15,
    15,
    10,
    0,
    -30,
    -30,
    5,
    15,
    20,
    20,
    15,
    5,
    -30,
    -30,
    0,
    15,
    20,
    20,
    15,
    0,
    -30,
    -30,
    5,
    10,
    15,
    15,
    10,
    5,
    -30,
    -40,
    -20,
    0,
    5,
    5,
    0,
    -20,
    -40,
    -50,
    -40,
    -30,
    -30,
    -30,
    -30,
    -40,
    -50,
  ];

  static const List<int> _bishopPst = [
    -20,
    -10,
    -10,
    -10,
    -10,
    -10,
    -10,
    -20,
    -10,
    0,
    0,
    0,
    0,
    0,
    0,
    -10,
    -10,
    0,
    8,
    12,
    12,
    8,
    0,
    -10,
    -10,
    6,
    8,
    14,
    14,
    8,
    6,
    -10,
    -10,
    0,
    10,
    14,
    14,
    10,
    0,
    -10,
    -10,
    10,
    10,
    10,
    10,
    10,
    10,
    -10,
    -10,
    5,
    0,
    0,
    0,
    0,
    5,
    -10,
    -20,
    -10,
    -10,
    -10,
    -10,
    -10,
    -10,
    -20,
  ];

  static const List<int> _rookPst = [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    5,
    12,
    12,
    12,
    12,
    12,
    12,
    5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    0,
    0,
    2,
    8,
    8,
    2,
    0,
    0,
  ];

  static const List<int> _queenPst = [
    -20,
    -10,
    -10,
    -5,
    -5,
    -10,
    -10,
    -20,
    -10,
    0,
    0,
    0,
    0,
    0,
    0,
    -10,
    -10,
    0,
    5,
    5,
    5,
    5,
    0,
    -10,
    -5,
    0,
    5,
    5,
    5,
    5,
    0,
    -5,
    0,
    0,
    5,
    5,
    5,
    5,
    0,
    -5,
    -10,
    5,
    5,
    5,
    5,
    5,
    0,
    -10,
    -10,
    0,
    5,
    0,
    0,
    0,
    0,
    -10,
    -20,
    -10,
    -10,
    -5,
    -5,
    -10,
    -10,
    -20,
  ];

  static const List<int> _kingMidPst = [
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -20,
    -30,
    -30,
    -40,
    -40,
    -30,
    -30,
    -20,
    -10,
    -20,
    -20,
    -20,
    -20,
    -20,
    -20,
    -10,
    20,
    20,
    0,
    0,
    0,
    0,
    20,
    20,
    20,
    32,
    10,
    0,
    0,
    10,
    32,
    20,
  ];

  /// Heuristic centipawn evaluation (positive favors White, negative favors Black).
  int evaluateCentipawns() {
    if (status == ChessGameStatus.checkmate) {
      return winner == ChessColor.white ? 100000 : -100000;
    }
    if (status == ChessGameStatus.stalemate ||
        status == ChessGameStatus.insufficientMaterial ||
        status == ChessGameStatus.fiftyMoveRule ||
        status == ChessGameStatus.threefoldRepetition) {
      return 0;
    }

    var score = 0;
    for (var sq = 0; sq < 64; sq++) {
      final p = board[sq];
      if (p == null) continue;
      final pstIdx = p.color == ChessColor.white
          ? sq
          : squareOf(7 - rowOf(sq), colOf(sq));
      final pstBonus = switch (p.type) {
        ChessPieceType.pawn => _pawnPst[pstIdx],
        ChessPieceType.knight => _knightPst[pstIdx],
        ChessPieceType.bishop => _bishopPst[pstIdx],
        ChessPieceType.rook => _rookPst[pstIdx],
        ChessPieceType.queen => _queenPst[pstIdx],
        ChessPieceType.king => _kingMidPst[pstIdx],
      };
      final val = p.type.materialValue + pstBonus;
      score += p.color == ChessColor.white ? val : -val;
    }

    if (isInCheck(ChessColor.white)) score -= 24;
    if (isInCheck(ChessColor.black)) score += 24;
    return score;
  }
}

// ---------------------------------------------------------------------------
// Levels, Time Controls, Board Themes, Tactics Puzzles & Local Persistence
// ---------------------------------------------------------------------------

/// One of 6 progressive Neon AI opponents.
class ChessLevel {
  const ChessLevel({
    required this.number,
    required this.name,
    required this.title,
    required this.eloLabel,
    required this.avatarId,
    required this.accentColor,
    required this.boardThemeId,
    required this.searchDepth,
    required this.maxNodes,
    required this.randomnessCp,
    required this.blunderChance,
    required this.taunt,
  });

  final int number;
  final String name;
  final String title;
  final String eloLabel;
  final String avatarId;
  final Color accentColor;
  final String boardThemeId;
  final int searchDepth;
  final int maxNodes;
  final int randomnessCp;
  final double blunderChance;
  final String taunt;
}

/// Catalog of 6 progressive Neon Chess AI levels.
abstract final class ChessLevels {
  static const List<ChessLevel> all = [
    ChessLevel(
      number: 1,
      name: 'VoltPawn',
      title: 'ROOKIE',
      eloLabel: '~500 Elo',
      avatarId: 'vibe_bot',
      accentColor: VibeColors.acidLime,
      boardThemeId: 'emerald_royale',
      searchDepth: 1,
      maxNodes: 800,
      randomnessCp: 160,
      blunderChance: 0.30,
      taunt: '⚡ VoltPawn is warming up!',
    ),
    ChessLevel(
      number: 2,
      name: 'DiscoKnight',
      title: 'CASUAL',
      eloLabel: '~850 Elo',
      avatarId: 'disco_skull',
      accentColor: VibeColors.electricCyan,
      boardThemeId: 'midnight_cyber',
      searchDepth: 1,
      maxNodes: 1500,
      randomnessCp: 85,
      blunderChance: 0.14,
      taunt: '🪩 DiscoKnight loves fork tricks!',
    ),
    ChessLevel(
      number: 3,
      name: 'NeonBishop',
      title: 'CLUB',
      eloLabel: '~1150 Elo',
      avatarId: 'astro_cat',
      accentColor: VibeColors.hotMagenta,
      boardThemeId: 'synthwave_neon',
      searchDepth: 2,
      maxNodes: 4000,
      randomnessCp: 42,
      blunderChance: 0.05,
      taunt: '😸 Watch the long diagonals!',
    ),
    ChessLevel(
      number: 4,
      name: 'LaserRook',
      title: 'TACTICIAN',
      eloLabel: '~1450 Elo',
      avatarId: 'acid_alien',
      accentColor: VibeColors.warmGold,
      boardThemeId: 'obsidian_gold',
      searchDepth: 2,
      maxNodes: 8000,
      randomnessCp: 22,
      blunderChance: 0.02,
      taunt: '👽 Open files belong to me.',
    ),
    ChessLevel(
      number: 5,
      name: 'CyberQueen',
      title: 'MASTER',
      eloLabel: '~1750 Elo',
      avatarId: 'dj_nova',
      accentColor: VibeColors.comingSoonViolet,
      boardThemeId: 'synthwave_neon',
      searchDepth: 3,
      maxNodes: 12000,
      randomnessCp: 10,
      blunderChance: 0.0,
      taunt: '🎧 CyberQueen sees 3 moves deep.',
    ),
    ChessLevel(
      number: 6,
      name: 'Grandmaster Nova',
      title: 'GRANDMASTER',
      eloLabel: '~2100 Elo',
      avatarId: 'party_king',
      accentColor: VibeColors.neonOrange,
      boardThemeId: 'obsidian_gold',
      searchDepth: 3,
      maxNodes: 20000,
      randomnessCp: 0,
      blunderChance: 0.0,
      taunt: '👑 Bring your sharpest endgame!',
    ),
  ];

  static ChessLevel byNumber(int number) =>
      all.firstWhere((l) => l.number == number, orElse: () => all.first);
}

/// Optional chess clock preset.
class ChessTimeControl {
  const ChessTimeControl({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.initialSeconds,
    this.incrementSeconds = 0,
  });

  final String id;
  final String label;
  final String shortLabel;
  final int? initialSeconds;
  final int incrementSeconds;

  bool get isTimed => initialSeconds != null;
}

/// Standard optional timer options (defaults to Untimed).
abstract final class ChessTimeControls {
  static const ChessTimeControl untimed = ChessTimeControl(
    id: 'untimed',
    label: '∞ Untimed',
    shortLabel: '∞',
    initialSeconds: null,
  );

  static const List<ChessTimeControl> all = [
    untimed,
    ChessTimeControl(
      id: 'bullet_1_0',
      label: '⚡ 1m Bullet',
      shortLabel: '1+0',
      initialSeconds: 60,
    ),
    ChessTimeControl(
      id: 'blitz_3_2',
      label: '🔥 3+2 Blitz',
      shortLabel: '3+2',
      initialSeconds: 180,
      incrementSeconds: 2,
    ),
    ChessTimeControl(
      id: 'blitz_5_0',
      label: '⏱️ 5m Blitz',
      shortLabel: '5+0',
      initialSeconds: 300,
    ),
    ChessTimeControl(
      id: 'rapid_10_5',
      label: '🏆 10+5 Rapid',
      shortLabel: '10+5',
      initialSeconds: 600,
      incrementSeconds: 5,
    ),
  ];

  static ChessTimeControl byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => untimed);
}

/// Visual theme palette for the 8×8 Neon Chessboard.
class ChessBoardTheme {
  const ChessBoardTheme({
    required this.id,
    required this.name,
    required this.lightSquare,
    required this.darkSquare,
    required this.borderColor,
    required this.highlightColor,
  });

  final String id;
  final String name;
  final Color lightSquare;
  final Color darkSquare;
  final Color borderColor;
  final Color highlightColor;
}

/// Four switchable neon chessboard colorways.
abstract final class ChessBoardThemes {
  static const List<ChessBoardTheme> all = [
    ChessBoardTheme(
      id: 'midnight_cyber',
      name: 'Midnight Cyber',
      lightSquare: Color(0xFF283457),
      darkSquare: Color(0xFF14192E),
      borderColor: VibeColors.electricCyan,
      highlightColor: VibeColors.acidLime,
    ),
    ChessBoardTheme(
      id: 'emerald_royale',
      name: 'Emerald Royale',
      lightSquare: Color(0xFF2C6A58),
      darkSquare: Color(0xFF14352C),
      borderColor: VibeColors.acidLime,
      highlightColor: VibeColors.warmGold,
    ),
    ChessBoardTheme(
      id: 'synthwave_neon',
      name: 'Synthwave Neon',
      lightSquare: Color(0xFF43235A),
      darkSquare: Color(0xFF1F1233),
      borderColor: VibeColors.hotMagenta,
      highlightColor: VibeColors.electricCyan,
    ),
    ChessBoardTheme(
      id: 'obsidian_gold',
      name: 'Obsidian Gold',
      lightSquare: Color(0xFF3E3323),
      darkSquare: Color(0xFF1A1610),
      borderColor: VibeColors.neonOrange,
      highlightColor: VibeColors.warmGold,
    ),
  ];

  static ChessBoardTheme byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);
}

/// Verified Mate-in-1 tactical chess puzzle.
class ChessTacticsPuzzle {
  const ChessTacticsPuzzle({
    required this.id,
    required this.title,
    required this.difficulty,
    required this.fen,
    required this.hint,
    required this.explanation,
    required this.accentColor,
  });

  final String id;
  final String title;
  final String difficulty;
  final String fen;
  final String hint;
  final String explanation;
  final Color accentColor;
}

/// Catalog of 6 verified Mate-in-1 puzzles.
abstract final class ChessTacticsPuzzles {
  static const List<ChessTacticsPuzzle> all = [
    ChessTacticsPuzzle(
      id: 'p1_back_rank',
      title: 'Back-Rank Blitz',
      difficulty: 'EASY',
      fen: '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1',
      hint: 'Black’s pawns trap their own king on the back rank!',
      explanation: 'Ra8# delivers an unstoppable back-rank checkmate.',
      accentColor: VibeColors.acidLime,
    ),
    ChessTacticsPuzzle(
      id: 'p2_scholars_mate',
      title: 'Queen Kiss Mate',
      difficulty: 'EASY',
      fen:
          'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4',
      hint: 'Target the weak f7 pawn supported by your bishop.',
      explanation: 'Qxf7# is protected by Bc4 — classic Scholar’s Mate!',
      accentColor: VibeColors.electricCyan,
    ),
    ChessTacticsPuzzle(
      id: 'p3_arabian_mate',
      title: 'Arabian Knight Mate',
      difficulty: 'MEDIUM',
      fen: '7k/R7/5N2/8/8/8/8/6K1 w - - 0 1',
      hint: 'Slide your rook right beside the enemy king — your knight guards it!',
      explanation: 'Rh7# uses the knight on f6 to guard h7 and cover g8.',
      accentColor: VibeColors.hotMagenta,
    ),
    ChessTacticsPuzzle(
      id: 'p4_ladder_mate',
      title: 'Neon Ladder Mate',
      difficulty: 'EASY',
      fen: '7k/1R6/8/8/8/8/8/R5K1 w - - 0 1',
      hint: 'One rook seals the 7th rank — send the other to the 8th!',
      explanation: 'Ra8# completes a crisp two-rook ladder checkmate.',
      accentColor: VibeColors.warmGold,
    ),
    ChessTacticsPuzzle(
      id: 'p5_bishop_laser',
      title: 'Bishop Laser Mate',
      difficulty: 'MEDIUM',
      fen: '6bk/R6p/3B4/8/8/8/8/6K1 w - - 0 1',
      hint: 'Line your bishop up along the a1–h8 diagonal!',
      explanation: 'Be5# fires a laser right at h8 while Ra7 seals g7.',
      accentColor: VibeColors.comingSoonViolet,
    ),
    ChessTacticsPuzzle(
      id: 'p6_promo_mate',
      title: 'Promotion Checkmate',
      difficulty: 'HARD',
      fen: '3r2k1/4Pppp/8/8/8/8/5PPP/6K1 w - - 0 1',
      hint: 'Capture the rook on d8 and crown a brand-new queen!',
      explanation: 'exd8=Q# captures the defender and delivers back-rank mate.',
      accentColor: VibeColors.neonOrange,
    ),
  ];
}

/// Strictly local offline progress store for Chess AI levels and Tactics puzzles.
abstract final class ChessLevelProgress {
  static const String storageKey = 'vibedeck_chess_levels_v1';

  static Future<({Map<int, int> levelStars, Set<String> solvedPuzzles})> load([
    SharedPreferences? preferences,
  ]) async {
    try {
      final prefs = preferences ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) {
        return (levelStars: <int, int>{}, solvedPuzzles: <String>{});
      }
      final map = jsonDecode(raw);
      if (map is! Map) {
        return (levelStars: <int, int>{}, solvedPuzzles: <String>{});
      }
      final stars = <int, int>{};
      final rawStars = map['levelStars'];
      if (rawStars is Map) {
        rawStars.forEach((k, v) {
          final lvl = int.tryParse('$k');
          final st = (v as num?)?.toInt();
          if (lvl != null && st != null && st > 0) {
            stars[lvl] = st.clamp(1, 3);
          }
        });
      }
      final solved = <String>{};
      final rawSolved = map['solvedPuzzles'];
      if (rawSolved is List) {
        for (final id in rawSolved) {
          if (id is String) solved.add(id);
        }
      }
      return (levelStars: stars, solvedPuzzles: solved);
    } catch (_) {
      return (levelStars: <int, int>{}, solvedPuzzles: <String>{});
    }
  }

  static Future<void> recordLevelWin(
    int levelNumber,
    int stars, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    final cur = await load(prefs);
    final updatedStars = Map<int, int>.from(cur.levelStars);
    final prev = updatedStars[levelNumber] ?? 0;
    updatedStars[levelNumber] = math.max(prev, stars.clamp(1, 3));
    await prefs.setString(
      storageKey,
      jsonEncode({
        'levelStars': updatedStars.map((k, v) => MapEntry('$k', v)),
        'solvedPuzzles': cur.solvedPuzzles.toList(),
      }),
    );
  }

  static Future<void> recordPuzzleSolved(
    String puzzleId, {
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    final cur = await load(prefs);
    final updatedSolved = Set<String>.from(cur.solvedPuzzles)..add(puzzleId);
    await prefs.setString(
      storageKey,
      jsonEncode({
        'levelStars': cur.levelStars.map((k, v) => MapEntry('$k', v)),
        'solvedPuzzles': updatedSolved.toList(),
      }),
    );
  }
}

// ---------------------------------------------------------------------------
// Fast Alpha-Beta Chess AI & Hint Engine
// ---------------------------------------------------------------------------

/// Alpha-beta search AI with MVV-LVA move ordering and node-budget safety.
abstract final class ChessAi {
  static ChessMove? pickBestMove(
    ChessEngine engine,
    ChessLevel level, {
    math.Random? random,
  }) {
    final legal = engine.legalMoves();
    if (legal.isEmpty) return null;
    final rng = random ?? math.Random();
    final clone = engine.clone();
    final isMaximizing = clone.sideToMove == ChessColor.white;

    // Immediate Mate-in-1 detection for Level 3+.
    if (level.number >= 3) {
      for (final move in legal) {
        final snap = clone._applyRawMove(move);
        final mate =
            clone.legalMoves().isEmpty && clone.isInCheck(clone.sideToMove);
        clone._revertRawMove(snap);
        if (mate) return move;
      }
    }

    // Small opening book for Grandmaster Nova (ply 0–2).
    if (level.number >= 6 && engine.moveHistory.length <= 2) {
      final book = _openingBookMove(engine, legal, rng);
      if (book != null) return book;
    }

    // Controlled rookie/casual blunder chance.
    if (level.blunderChance > 0 && rng.nextDouble() < level.blunderChance) {
      return legal[rng.nextInt(legal.length)];
    }

    var nodesVisited = 0;
    final maxNodes = level.maxNodes;
    final ordered = _orderMoves(clone, legal);
    final scored = <({ChessMove move, int score})>[];

    for (final move in ordered) {
      final snap = clone._applyRawMove(move);
      final score = _alphaBeta(
        clone,
        level.searchDepth - 1,
        -200000,
        200000,
        !isMaximizing,
        () => ++nodesVisited >= maxNodes,
      );
      clone._revertRawMove(snap);
      final noise = level.randomnessCp > 0
          ? rng.nextInt(level.randomnessCp * 2 + 1) - level.randomnessCp
          : 0;
      scored.add((move: move, score: score + noise));
    }

    scored.sort(
      (a, b) => isMaximizing
          ? b.score.compareTo(a.score)
          : a.score.compareTo(b.score),
    );
    return scored.first.move;
  }

  /// Suggests a strong tactical move with a brief explanation.
  static ({ChessMove move, String reason})? recommendHint(ChessEngine engine) {
    final legal = engine.legalMoves();
    if (legal.isEmpty) return null;
    final move = pickBestMove(
      engine,
      const ChessLevel(
        number: 4,
        name: 'Hint',
        title: 'HINT',
        eloLabel: '',
        avatarId: 'vibe_bot',
        accentColor: VibeColors.warmGold,
        boardThemeId: 'midnight_cyber',
        searchDepth: 2,
        maxNodes: 5000,
        randomnessCp: 0,
        blunderChance: 0,
        taunt: '',
      ),
    );
    if (move == null) return null;

    final clone = engine.clone();
    final snap = clone._applyRawMove(move);
    final givesCheck = clone.isInCheck(clone.sideToMove);
    final givesMate = givesCheck && clone.legalMoves().isEmpty;
    clone._revertRawMove(snap);

    final reason = givesMate
        ? 'Checkmate in 1!'
        : (givesCheck
              ? 'Forces check!'
              : (move.promotion != null
                    ? 'Promotes pawn!'
                    : (move.isCastleKingside || move.isCastleQueenside
                          ? 'Castles to safety!'
                          : (move.captured != null
                                ? 'Wins ${move.captured!.type.name}!'
                                : 'Strongest positional play'))));
    return (move: move, reason: reason);
  }

  static ChessMove? _openingBookMove(
    ChessEngine engine,
    List<ChessMove> legal,
    math.Random rng,
  ) {
    final candidates = <String>[];
    if (engine.moveHistory.isEmpty) {
      candidates.addAll(['e2e4', 'd2d4', 'c2c4', 'g1f3']);
    } else if (engine.moveHistory.length == 1) {
      final first = engine.moveHistory.first;
      final coord =
          '${ChessEngine.algebraic(first.from)}${ChessEngine.algebraic(first.to)}';
      if (coord == 'e2e4') {
        candidates.addAll(['c7c5', 'e7e5', 'e7e6']);
      } else if (coord == 'd2d4') {
        candidates.addAll(['d7d5', 'g8f6']);
      } else {
        candidates.addAll(['e7e5', 'd7d5', 'g8f6']);
      }
    }
    final matched = <ChessMove>[];
    for (final c in candidates) {
      final f = ChessEngine.fromAlgebraic(c.substring(0, 2));
      final t = ChessEngine.fromAlgebraic(c.substring(2, 4));
      for (final m in legal) {
        if (m.from == f && m.to == t) matched.add(m);
      }
    }
    return matched.isEmpty ? null : matched[rng.nextInt(matched.length)];
  }

  static int _alphaBeta(
    ChessEngine engine,
    int depth,
    int alpha,
    int beta,
    bool maximizing,
    bool Function() outOfNodes,
  ) {
    if (outOfNodes()) return engine.evaluateCentipawns();

    final moves = engine.legalMoves();
    if (moves.isEmpty) {
      if (engine.isInCheck(engine.sideToMove)) {
        return maximizing ? -95000 - depth : 95000 + depth;
      }
      return 0;
    }
    if (depth <= 0) {
      return engine.evaluateCentipawns();
    }

    final ordered = _orderMoves(engine, moves);
    if (maximizing) {
      var best = -200000;
      for (final m in ordered) {
        final snap = engine._applyRawMove(m);
        final val = _alphaBeta(
          engine,
          depth - 1,
          alpha,
          beta,
          false,
          outOfNodes,
        );
        engine._revertRawMove(snap);
        if (val > best) best = val;
        if (val > alpha) alpha = val;
        if (beta <= alpha) break;
      }
      return best;
    } else {
      var best = 200000;
      for (final m in ordered) {
        final snap = engine._applyRawMove(m);
        final val = _alphaBeta(
          engine,
          depth - 1,
          alpha,
          beta,
          true,
          outOfNodes,
        );
        engine._revertRawMove(snap);
        if (val < best) best = val;
        if (val < beta) beta = val;
        if (beta <= alpha) break;
      }
      return best;
    }
  }

  static List<ChessMove> _orderMoves(
    ChessEngine engine,
    List<ChessMove> moves,
  ) {
    final copy = List<ChessMove>.from(moves);
    copy.sort(
      (a, b) => _movePriority(engine, b).compareTo(_movePriority(engine, a)),
    );
    return copy;
  }

  static int _movePriority(ChessEngine engine, ChessMove m) {
    var p = 0;
    if (m.captured != null) {
      final attackerVal = engine.board[m.from]?.type.materialValue ?? 100;
      p += 10000 + m.captured!.type.materialValue * 10 - attackerVal;
    }
    if (m.promotion != null) p += 9000 + m.promotion!.materialValue;
    if (m.isCastleKingside || m.isCastleQueenside) p += 300;
    final tr = ChessEngine.rowOf(m.to);
    final tc = ChessEngine.colOf(m.to);
    if (tr >= 2 && tr <= 5 && tc >= 2 && tc <= 5) p += 35;
    return p;
  }
}

// ---------------------------------------------------------------------------
// Public VibeDeck Game Entrypoint
// ---------------------------------------------------------------------------

/// Self-contained Chess game module (6 AI levels, optional timers, tactics).
abstract final class ChessGame {
  static const String gameId = 'chess';
  static const Color accentColor = VibeColors.neonOrange;

  static VibeGameDefinition definition({VoidCallback? onOpen}) {
    return VibeGameDefinition(
      id: gameId,
      title: 'Chess',
      tagline: '6 AI Levels • Optional Timers & Tactics Puzzles!',
      accentColor: accentColor,
      icon: Icons.castle_rounded,
      isLocked: false,
      playerCountLabel: '1–2 Players',
      rulesSummary:
          'Classic 8×8 Chess with castling, en passant, promotions, 6 '
          'progressive Neon AI levels, optional Bullet/Blitz/Rapid clocks, '
          '6 Mate-in-1 puzzles, and local 2-player Pass & Play.',
      onOpen: onOpen,
    );
  }

  static Future<void> openModeSelector(
    BuildContext context, {
    required ProfileStorageService profileService,
  }) {
    return Navigator.of(context).push<void>(
      VibePageRoute(
        builder: (_) => ChessModeSelectorScreen(profileService: profileService),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chess Mode Selector Screen (Timer, 6 Levels, Puzzles, Pass & Play)
// ---------------------------------------------------------------------------

enum _SideChoice { white, black, random }

class ChessModeSelectorScreen extends StatefulWidget {
  const ChessModeSelectorScreen({super.key, required this.profileService});

  final ProfileStorageService profileService;

  @override
  State<ChessModeSelectorScreen> createState() =>
      _ChessModeSelectorScreenState();
}

class _ChessModeSelectorScreenState extends State<ChessModeSelectorScreen> {
  String _selectedTimerId = ChessTimeControls.untimed.id;
  int _selectedLevelNumber = 1;
  _SideChoice _sideChoice = _SideChoice.white;
  bool _autoFlipPassAndPlay = true;

  Map<int, int> _levelStars = {};
  Set<String> _solvedPuzzles = {};

  late final TextEditingController _whiteNameController;
  late final TextEditingController _blackNameController;

  @override
  void initState() {
    super.initState();
    _whiteNameController = TextEditingController(
      text: widget.profileService.profile.displayName,
    );
    _blackNameController = TextEditingController(text: 'Player 2');
    _refreshProgress();
  }

  Future<void> _refreshProgress() async {
    final loaded = await ChessLevelProgress.load();
    if (!mounted) return;
    setState(() {
      _levelStars = loaded.levelStars;
      _solvedPuzzles = loaded.solvedPuzzles;
    });
  }

  @override
  void dispose() {
    _whiteNameController.dispose();
    _blackNameController.dispose();
    super.dispose();
  }

  Future<void> _startVsAi() async {
    final level = ChessLevels.byNumber(_selectedLevelNumber);
    final timer = ChessTimeControls.byId(_selectedTimerId);
    final humanColor = switch (_sideChoice) {
      _SideChoice.white => ChessColor.white,
      _SideChoice.black => ChessColor.black,
      _SideChoice.random =>
        math.Random().nextBool() ? ChessColor.white : ChessColor.black,
    };
    await Navigator.of(context).push<void>(
      VibePageRoute(
        builder: (_) => ChessBoardScreen.vsAi(
          profileService: widget.profileService,
          level: level,
          humanColor: humanColor,
          timeControl: timer,
        ),
      ),
    );
    await _refreshProgress();
  }

  Future<void> _startPassAndPlay() async {
    final timer = ChessTimeControls.byId(_selectedTimerId);
    final wName = _whiteNameController.text.trim().isEmpty
        ? 'White'
        : _whiteNameController.text.trim();
    final bName = _blackNameController.text.trim().isEmpty
        ? 'Black'
        : _blackNameController.text.trim();
    await Navigator.of(context).push<void>(
      VibePageRoute(
        builder: (_) => ChessBoardScreen.passAndPlay(
          profileService: widget.profileService,
          whiteName: wName,
          blackName: bName,
          timeControl: timer,
          autoFlip: _autoFlipPassAndPlay,
        ),
      ),
    );
  }

  Future<void> _openPuzzles() async {
    await Navigator.of(context)
        .push<void>(VibePageRoute(builder: (_) => const ChessPuzzlesScreen()));
    await _refreshProgress();
  }

  @override
  Widget build(BuildContext context) {
    final selectedLevel = ChessLevels.byNumber(_selectedLevelNumber);
    final selectedTimer = ChessTimeControls.byId(_selectedTimerId);

    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Chess Mode')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _buildTimerCard(selectedTimer),
                  const SizedBox(height: 16),
                  _buildAiLevelsCard(selectedLevel),
                  const SizedBox(height: 16),
                  _buildPuzzlesCard(),
                  const SizedBox(height: 16),
                  _buildPassAndPlayCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimerCard(ChessTimeControl selectedTimer) {
    return CartoonCard(
      borderColor: VibeColors.warmGold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(Icons.timer_rounded, color: VibeColors.warmGold),
              const Text(
                'Chess Clock (Optional)',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
              ),
              NeonBadge(
                label: selectedTimer.isTimed
                    ? selectedTimer.shortLabel
                    : 'NO TIMER',
                color: VibeColors.warmGold,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Play relaxed with no clock, or turn on Bullet, Blitz, or Rapid timers.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ChessTimeControls.all.map((tc) {
              final selected = tc.id == _selectedTimerId;
              return GestureDetector(
                key: ValueKey('chess_timer_${tc.id}'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedTimerId = tc.id);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? VibeColors.warmGold : VibeColors.bgDeep,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected
                          ? VibeColors.borderDark
                          : VibeColors.surfaceLight,
                      width: 2.2,
                    ),
                  ),
                  child: Text(
                    tc.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: selected
                          ? VibeColors.bgDeep
                          : VibeColors.textPrimary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAiLevelsCard(ChessLevel selectedLevel) {
    final totalStars = _levelStars.values.fold<int>(0, (s, v) => s + v);
    return CartoonCard(
      borderColor: VibeColors.neonOrange,
      glow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(
                Icons.castle_rounded,
                color: VibeColors.neonOrange,
                size: 26,
              ),
              const Text(
                'Solo vs Neon AI Levels',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
              NeonBadge(label: '★ $totalStars/18', color: VibeColors.warmGold),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Climb 6 progressive AI opponents (offline — separate from online Party Room stats).',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 460 ? 3 : 2;
              const spacing = 8.0;
              final tileW =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: ChessLevels.all.map((lvl) {
                  final selected = lvl.number == _selectedLevelNumber;
                  final stars = _levelStars[lvl.number] ?? 0;
                  return SizedBox(
                    width: tileW,
                    child: GestureDetector(
                      key: ValueKey('chess_level_${lvl.number}'),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedLevelNumber = lvl.number);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selected
                              ? lvl.accentColor.withValues(alpha: 0.18)
                              : VibeColors.bgDeep,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? lvl.accentColor
                                : VibeColors.surfaceLight,
                            width: selected ? 2.8 : 2,
                          ),
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: lvl.accentColor.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 10,
                                  ),
                                ]
                              : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                NeonAvatarBadge(
                                  avatar: PresetAvatars.byId(lvl.avatarId),
                                  size: 28,
                                  borderColorOverride: lvl.accentColor,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'LVL ${lvl.number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: lvl.accentColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              lvl.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              '${lvl.title} • ${lvl.eloLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: VibeColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              List.generate(
                                3,
                                (i) => i < stars ? '★' : '☆',
                              ).join(),
                              style: TextStyle(
                                fontSize: 12,
                                color: stars > 0
                                    ? VibeColors.warmGold
                                    : VibeColors.surfaceLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'Play As',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: VibeColors.neonOrange,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _sideButton('♔ White', _SideChoice.white),
              const SizedBox(width: 6),
              _sideButton('♚ Black', _SideChoice.black),
              const SizedBox(width: 6),
              _sideButton('🎲 Random', _SideChoice.random),
            ],
          ),
          const SizedBox(height: 12),
          BouncyCartoonButton(
            key: const ValueKey('chess_start_ai_button'),
            backgroundColor: selectedLevel.accentColor,
            onPressed: _startVsAi,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '⚔️ PLAY LEVEL ${selectedLevel.number} (${selectedLevel.name.toUpperCase()})',
                style: const TextStyle(
                  color: VibeColors.bgDeep,
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideButton(String label, _SideChoice choice) {
    final selected = _sideChoice == choice;
    return Expanded(
      child: BouncyCartoonButton(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        borderRadius: 11,
        borderWidth: 2,
        backgroundColor: selected ? VibeColors.electricCyan : VibeColors.bgDeep,
        borderColor: selected ? VibeColors.borderDark : VibeColors.surfaceLight,
        onPressed: () => setState(() => _sideChoice = choice),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: selected ? VibeColors.bgDeep : VibeColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPuzzlesCard() {
    return CartoonCard(
      borderColor: VibeColors.electricCyan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(
                Icons.psychology_rounded,
                color: VibeColors.electricCyan,
              ),
              const Text(
                'Neon Chess Tactics',
                style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900),
              ),
              NeonBadge(
                label:
                    '${_solvedPuzzles.length}/${ChessTacticsPuzzles.all.length} SOLVED',
                color: VibeColors.electricCyan,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Sharpen your vision with 6 handcrafted Mate-in-1 tactical brainteasers.',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: VibeColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          BouncyCartoonButton(
            key: const ValueKey('chess_open_puzzles_button'),
            height: 44,
            backgroundColor: VibeColors.electricCyan,
            onPressed: _openPuzzles,
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '🧠 PLAY CHESS PUZZLES',
                style: TextStyle(
                  color: VibeColors.bgDeep,
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPassAndPlayCard() {
    return CartoonCard(
      borderColor: VibeColors.hotMagenta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.phone_android_rounded, color: VibeColors.hotMagenta),
              Text(
                'Pass & Play (1 Phone)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              NeonBadge(label: '2 PLAYERS', color: VibeColors.hotMagenta),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _whiteNameController,
            maxLength: 18,
            decoration: const InputDecoration(
              counterText: '',
              labelText: 'White Player',
              prefixIcon: Icon(
                Icons.person_rounded,
                color: VibeColors.electricCyan,
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _blackNameController,
            maxLength: 18,
            decoration: const InputDecoration(
              counterText: '',
              labelText: 'Black Player',
              prefixIcon: Icon(
                Icons.person_rounded,
                color: VibeColors.hotMagenta,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeThumbColor: VibeColors.hotMagenta,
              title: const Text(
                '🔄 Auto-Flip Board Each Turn',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text(
                'Rotates the board so the active player sits at the bottom.',
                style: TextStyle(fontSize: 11.5, color: VibeColors.textMuted),
              ),
              value: _autoFlipPassAndPlay,
              onChanged: (v) => setState(() => _autoFlipPassAndPlay = v),
            ),
          ),
          const SizedBox(height: 10),
          BouncyCartoonButton(
            key: const ValueKey('chess_start_pnp_button'),
            backgroundColor: VibeColors.hotMagenta,
            onPressed: _startPassAndPlay,
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'START PASS & PLAY CHESS',
                style: TextStyle(
                  color: VibeColors.textPrimary,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Custom 2D Neon-Cartoon Vector Piece Painter
// ---------------------------------------------------------------------------

class _NeonChessPiece extends StatelessWidget {
  const _NeonChessPiece({required this.piece, required this.size});

  final ChessPiece piece;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: piece.label,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _NeonChessPiecePainter(piece)),
      ),
    );
  }
}

class _NeonChessPiecePainter extends CustomPainter {
  const _NeonChessPiecePainter(this.piece);

  final ChessPiece piece;

  @override
  void paint(Canvas canvas, Size size) {
    final isWhite = piece.color == ChessColor.white;
    final fill = isWhite ? const Color(0xFFF3F6FF) : const Color(0xFF1A142D);
    final rim = isWhite ? VibeColors.electricCyan : VibeColors.hotMagenta;
    final outline = VibeColors.borderDark;

    final sx = size.width / 100.0;
    final sy = size.height / 100.0;
    canvas.save();
    canvas.scale(sx, sy);

    final path = _buildSilhouette(piece.type);

    // Subtle hard offset cartoon shadow.
    canvas.save();
    canvas.translate(0, 4.5);
    canvas.drawPath(
      path,
      Paint()
        ..color = outline.withValues(alpha: 0.6)
        ..style = PaintingStyle.fill,
    );
    canvas.restore();

    // Neon rim glow.
    canvas.drawPath(
      path,
      Paint()
        ..color = rim.withValues(alpha: isWhite ? 0.35 : 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.5
        ..strokeJoin = StrokeJoin.round,
    );

    // Solid cartoon fill.
    canvas.drawPath(
      path,
      Paint()
        ..color = fill
        ..style = PaintingStyle.fill,
    );

    // Thick inner neon highlight rim.
    canvas.drawPath(
      path,
      Paint()
        ..color = rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round,
    );

    // Crisp outer dark border.
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round,
    );

    // Interior cartoon detail lines.
    final detail = Paint()
      ..color = rim.withValues(alpha: isWhite ? 0.72 : 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    switch (piece.type) {
      case ChessPieceType.king:
        canvas.drawLine(const Offset(50, 9), const Offset(50, 27), detail);
        canvas.drawLine(const Offset(41, 17), const Offset(59, 17), detail);
        canvas.drawLine(const Offset(30, 74), const Offset(70, 74), detail);
      case ChessPieceType.queen:
        canvas.drawLine(const Offset(29, 73), const Offset(71, 73), detail);
        for (final x in const [20.0, 38.0, 50.0, 62.0, 80.0]) {
          canvas.drawCircle(Offset(x, 22), 4.0, Paint()..color = rim);
        }
      case ChessPieceType.rook:
        canvas.drawLine(const Offset(30, 34), const Offset(70, 34), detail);
        canvas.drawLine(const Offset(28, 74), const Offset(72, 74), detail);
      case ChessPieceType.bishop:
        canvas.drawLine(const Offset(50, 35), const Offset(58, 49), detail);
        canvas.drawLine(const Offset(32, 74), const Offset(68, 74), detail);
      case ChessPieceType.knight:
        canvas.drawCircle(const Offset(57, 34), 3.4, Paint()..color = rim);
        canvas.drawLine(const Offset(32, 76), const Offset(68, 76), detail);
      case ChessPieceType.pawn:
        canvas.drawLine(const Offset(36, 42), const Offset(64, 42), detail);
    }

    canvas.restore();
  }

  Path _buildSilhouette(ChessPieceType type) {
    final p = Path();
    switch (type) {
      case ChessPieceType.pawn:
        p.addOval(Rect.fromCircle(center: const Offset(50, 29), radius: 13));
        p.moveTo(39, 43);
        p.quadraticBezierTo(34, 62, 26, 76);
        p.lineTo(24, 86);
        p.lineTo(76, 86);
        p.lineTo(74, 76);
        p.quadraticBezierTo(66, 62, 61, 43);
        p.close();
      case ChessPieceType.rook:
        p.moveTo(26, 18);
        p.lineTo(36, 18);
        p.lineTo(36, 26);
        p.lineTo(44, 26);
        p.lineTo(44, 18);
        p.lineTo(56, 18);
        p.lineTo(56, 26);
        p.lineTo(64, 26);
        p.lineTo(64, 18);
        p.lineTo(74, 18);
        p.lineTo(74, 34);
        p.lineTo(66, 40);
        p.lineTo(69, 73);
        p.lineTo(78, 81);
        p.lineTo(78, 88);
        p.lineTo(22, 88);
        p.lineTo(22, 81);
        p.lineTo(31, 73);
        p.lineTo(34, 40);
        p.lineTo(26, 34);
        p.close();
      case ChessPieceType.knight:
        p.moveTo(24, 88);
        p.lineTo(78, 88);
        p.lineTo(76, 75);
        p.quadraticBezierTo(68, 60, 74, 42);
        p.quadraticBezierTo(78, 25, 58, 17);
        p.lineTo(49, 10);
        p.lineTo(44, 20);
        p.quadraticBezierTo(30, 26, 24, 44);
        p.lineTo(36, 49);
        p.quadraticBezierTo(44, 44, 46, 51);
        p.quadraticBezierTo(36, 62, 26, 75);
        p.close();
      case ChessPieceType.bishop:
        p.addOval(Rect.fromCircle(center: const Offset(50, 15), radius: 5.5));
        p.moveTo(50, 22);
        p.quadraticBezierTo(70, 34, 62, 54);
        p.lineTo(68, 72);
        p.lineTo(77, 81);
        p.lineTo(77, 88);
        p.lineTo(23, 88);
        p.lineTo(23, 81);
        p.lineTo(32, 72);
        p.lineTo(38, 54);
        p.quadraticBezierTo(30, 34, 50, 22);
        p.close();
      case ChessPieceType.queen:
        p.moveTo(20, 24);
        p.lineTo(33, 46);
        p.lineTo(38, 24);
        p.lineTo(47, 45);
        p.lineTo(50, 24);
        p.lineTo(53, 45);
        p.lineTo(62, 24);
        p.lineTo(67, 46);
        p.lineTo(80, 24);
        p.lineTo(70, 72);
        p.lineTo(79, 81);
        p.lineTo(79, 88);
        p.lineTo(21, 88);
        p.lineTo(21, 81);
        p.lineTo(30, 72);
        p.close();
      case ChessPieceType.king:
        p.moveTo(27, 42);
        p.quadraticBezierTo(26, 26, 44, 28);
        p.lineTo(50, 24);
        p.lineTo(56, 28);
        p.quadraticBezierTo(74, 26, 73, 42);
        p.lineTo(66, 72);
        p.lineTo(77, 81);
        p.lineTo(77, 88);
        p.lineTo(23, 88);
        p.lineTo(23, 81);
        p.lineTo(34, 72);
        p.close();
    }
    return p;
  }

  @override
  bool shouldRepaint(covariant _NeonChessPiecePainter oldDelegate) =>
      oldDelegate.piece != piece;
}

// ---------------------------------------------------------------------------
// Interactive 8×8 Chess Board Screen
// ---------------------------------------------------------------------------

class ChessBoardScreen extends StatefulWidget {
  const ChessBoardScreen.vsAi({
    super.key,
    required this.profileService,
    required this.level,
    required this.humanColor,
    required this.timeControl,
    this.initialEngine,
  }) : isVsAi = true,
       whiteName = 'Player',
       blackName = 'AI',
       autoFlip = false;

  const ChessBoardScreen.passAndPlay({
    super.key,
    required this.profileService,
    required this.whiteName,
    required this.blackName,
    required this.timeControl,
    this.autoFlip = false,
    this.initialEngine,
  }) : isVsAi = false,
       level = null,
       humanColor = ChessColor.white;

  final ProfileStorageService profileService;
  final bool isVsAi;
  final ChessLevel? level;
  final ChessColor humanColor;
  final String whiteName;
  final String blackName;
  final ChessTimeControl timeControl;
  final bool autoFlip;
  final ChessEngine? initialEngine;

  @override
  State<ChessBoardScreen> createState() => _ChessBoardScreenState();
}

class _ChessBoardScreenState extends State<ChessBoardScreen>
    with TickerProviderStateMixin {
  late ChessEngine _engine;
  late ChessBoardTheme _theme;

  late final AnimationController _moveAnimController;
  late final AnimationController _captureRippleController;
  late final AnimationController _shakeController;
  late final AnimationController _calloutController;

  Timer? _clockTimer;
  Timer? _aiTimer;

  int? _selectedSquare;
  List<ChessMove> _selectedLegalMoves = const [];
  ({ChessMove move, String reason})? _hint;
  bool _boardFlipped = false;
  bool _showEvalBar = true;
  bool _isPaused = false;
  bool _clockStarted = false;
  bool _endModalShown = false;
  bool _confettiActive = false;
  int _confettiKey = 0;

  int _whiteSecondsLeft = 0;
  int _blackSecondsLeft = 0;

  // Bounded piece glide animation state.
  ChessPiece? _glidingPiece;
  int? _glideFrom;
  int? _glideTo;
  int? _captureRippleSq;
  String? _calloutText;
  Color _calloutColor = VibeColors.warmGold;

  @override
  void initState() {
    super.initState();
    _engine = widget.initialEngine ?? ChessEngine();
    _theme = widget.level != null
        ? ChessBoardThemes.byId(widget.level!.boardThemeId)
        : ChessBoardThemes.all.first;
    _boardFlipped = widget.isVsAi && widget.humanColor == ChessColor.black;
    _resetClocks();

    _moveAnimController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) {
            setState(() {
              _glidingPiece = null;
              _glideFrom = null;
              _glideTo = null;
            });
          }
        });
    _captureRippleController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 340),
        )..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) {
            setState(() => _captureRippleSq = null);
          }
        });
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _calloutController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 900),
        )..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) {
            setState(() => _calloutText = null);
          }
        });

    _scheduleAiIfNeeded();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _aiTimer?.cancel();
    _moveAnimController.dispose();
    _captureRippleController.dispose();
    _shakeController.dispose();
    _calloutController.dispose();
    super.dispose();
  }

  void _resetClocks() {
    _clockTimer?.cancel();
    _clockStarted = false;
    _isPaused = false;
    final initial = widget.timeControl.initialSeconds ?? 0;
    _whiteSecondsLeft = initial;
    _blackSecondsLeft = initial;
  }

  void _ensureClockTicking() {
    if (!widget.timeControl.isTimed || _isPaused || _engine.isGameOver) return;
    _clockStarted = true;
    if (_clockTimer != null && _clockTimer!.isActive) return;
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isPaused || _engine.isGameOver) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_engine.sideToMove == ChessColor.white) {
          _whiteSecondsLeft = math.max(0, _whiteSecondsLeft - 1);
          if (_whiteSecondsLeft == 0) {
            _engine.flagTimeout(ChessColor.white);
          }
        } else {
          _blackSecondsLeft = math.max(0, _blackSecondsLeft - 1);
          if (_blackSecondsLeft == 0) {
            _engine.flagTimeout(ChessColor.black);
          }
        }
      });
      if (_engine.isGameOver) {
        timer.cancel();
        _handleGameOver();
      }
    });
  }

  void _togglePause() {
    if (!widget.timeControl.isTimed || _engine.isGameOver) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isPaused = !_isPaused;
      if (_isPaused) {
        _clockTimer?.cancel();
      } else if (_clockStarted) {
        _ensureClockTicking();
      }
    });
  }

  bool get _isAiTurn =>
      widget.isVsAi &&
      !_engine.isGameOver &&
      _engine.sideToMove != widget.humanColor;

  String _nameFor(ChessColor color) {
    if (widget.isVsAi) {
      return color == widget.humanColor
          ? widget.profileService.profile.displayName
          : widget.level!.name;
    }
    return color == ChessColor.white ? widget.whiteName : widget.blackName;
  }

  String _avatarFor(ChessColor color) {
    if (widget.isVsAi) {
      return color == widget.humanColor
          ? widget.profileService.profile.avatarId
          : widget.level!.avatarId;
    }
    return color == ChessColor.white ? 'cyber_fox' : 'disco_skull';
  }

  String _formatClock(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  void _spawnCallout(String text, Color color) {
    if (!mounted) return;
    setState(() {
      _calloutText = text;
      _calloutColor = color;
    });
    _calloutController.forward(from: 0);
  }

  void _scheduleAiIfNeeded() {
    _aiTimer?.cancel();
    if (!_isAiTurn || _isPaused) return;
    _aiTimer = Timer(const Duration(milliseconds: 340), () {
      if (!mounted || !_isAiTurn || _isPaused) return;
      final move = ChessAi.pickBestMove(_engine, widget.level!);
      if (move != null) {
        _executeMove(move);
      }
    });
  }

  Future<void> _onSquareTap(int sq) async {
    if (_engine.isGameOver || _isAiTurn || _isPaused) return;

    // If a move target was tapped, commit it (prompting promotion if needed).
    final matchingMoves = _selectedLegalMoves.where((m) => m.to == sq).toList();
    if (matchingMoves.isNotEmpty) {
      if (matchingMoves.length > 1 && matchingMoves.first.promotion != null) {
        final picked = await _pickPromotionPiece(_engine.sideToMove);
        if (picked == null || !mounted) return;
        final chosen = matchingMoves.firstWhere(
          (m) => m.promotion == picked,
          orElse: () => matchingMoves.first,
        );
        _executeMove(chosen);
      } else {
        _executeMove(matchingMoves.first);
      }
      return;
    }

    final piece = _engine.board[sq];
    if (piece != null && piece.color == _engine.sideToMove) {
      HapticFeedback.selectionClick();
      setState(() {
        _selectedSquare = sq;
        _selectedLegalMoves = _engine.legalMoves(fromSquare: sq);
      });
    } else {
      setState(() {
        _selectedSquare = null;
        _selectedLegalMoves = const [];
      });
    }
  }

  Future<void> _onPieceDropped(int fromSq, int toSq) async {
    if (_engine.isGameOver || _isAiTurn || _isPaused) return;
    final candidates = _engine
        .legalMoves(fromSquare: fromSq)
        .where((m) => m.to == toSq)
        .toList();
    if (candidates.isEmpty) return;
    if (candidates.length > 1 && candidates.first.promotion != null) {
      final picked = await _pickPromotionPiece(_engine.sideToMove);
      if (picked == null || !mounted) return;
      final chosen = candidates.firstWhere(
        (m) => m.promotion == picked,
        orElse: () => candidates.first,
      );
      _executeMove(chosen);
    } else {
      _executeMove(candidates.first);
    }
  }

  void _executeMove(ChessMove move) {
    final movingColor = _engine.sideToMove;
    final movingPiece = _engine.board[move.from];
    final wasCapture = move.captured != null || move.isEnPassant;

    final ok = _engine.makeMove(move);
    if (!ok) return;

    // Apply time increment to the player who just moved, then start/keep ticking.
    if (widget.timeControl.isTimed) {
      final inc = widget.timeControl.incrementSeconds;
      if (inc > 0 && _clockStarted) {
        if (movingColor == ChessColor.white) {
          _whiteSecondsLeft += inc;
        } else {
          _blackSecondsLeft += inc;
        }
      }
      _ensureClockTicking();
    }

    setState(() {
      _selectedSquare = null;
      _selectedLegalMoves = const [];
      _hint = null;
      _glidingPiece = movingPiece;
      _glideFrom = move.from;
      _glideTo = move.to;
      if (wasCapture) {
        _captureRippleSq = move.to;
      }
      if (!widget.isVsAi && widget.autoFlip && !_engine.isGameOver) {
        _boardFlipped = _engine.sideToMove == ChessColor.black;
      }
    });

    _moveAnimController.forward(from: 0);
    if (wasCapture) {
      HapticFeedback.mediumImpact();
      _captureRippleController.forward(from: 0);
    } else {
      HapticFeedback.lightImpact();
    }

    if (_engine.status == ChessGameStatus.checkmate) {
      _shakeController.forward(from: 0);
      _spawnCallout('♛ CHECKMATE!', VibeColors.warmGold);
      _handleGameOver();
      return;
    }
    if (_engine.isGameOver) {
      _spawnCallout('🤝 DRAW!', VibeColors.electricCyan);
      _handleGameOver();
      return;
    }

    if (_engine.isInCheck(_engine.sideToMove)) {
      _shakeController.forward(from: 0);
      _spawnCallout('⚠️ CHECK!', VibeColors.danger);
    } else if (move.isCastleKingside || move.isCastleQueenside) {
      _spawnCallout('🏰 CASTLE!', VibeColors.acidLime);
    } else if (move.promotion != null) {
      _spawnCallout('👑 PROMOTION!', VibeColors.warmGold);
    }

    _scheduleAiIfNeeded();
  }

  void _handleGameOver() {
    _clockTimer?.cancel();
    _aiTimer?.cancel();
    if (_endModalShown) return;
    _endModalShown = true;

    final humanWonAi = widget.isVsAi && _engine.winner == widget.humanColor;
    if (humanWonAi) {
      final stars = _engine.moveHistory.length <= 50
          ? 3
          : (_engine.moveHistory.length <= 90 ? 2 : 1);
      ChessLevelProgress.recordLevelWin(widget.level!.number, stars);
    }

    if (_engine.winner != null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _confettiActive = true;
        _confettiKey += 1;
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showGameOverModal();
    });
  }

  void _undo() {
    if (_engine.moveHistory.isEmpty || _engine.isGameOver) return;
    HapticFeedback.selectionClick();
    _aiTimer?.cancel();
    setState(() {
      _engine.undoMove();
      if (widget.isVsAi && _isAiTurn && _engine.moveHistory.isNotEmpty) {
        _engine.undoMove();
      }
      _selectedSquare = null;
      _selectedLegalMoves = const [];
      _hint = null;
      if (!widget.isVsAi && widget.autoFlip) {
        _boardFlipped = _engine.sideToMove == ChessColor.black;
      }
    });
  }

  void _requestHint() {
    if (_engine.isGameOver || _isAiTurn || _isPaused) return;
    final rec = ChessAi.recommendHint(_engine);
    if (rec == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _hint = rec;
      _selectedSquare = rec.move.from;
      _selectedLegalMoves = _engine.legalMoves(fromSquare: rec.move.from);
    });
    _spawnCallout('💡 ${rec.reason}', VibeColors.warmGold);
  }

  void _resign() {
    if (_engine.isGameOver) return;
    final resigning = widget.isVsAi ? widget.humanColor : _engine.sideToMove;
    setState(() => _engine.resign(resigning));
    _handleGameOver();
  }

  void _rematch() {
    setState(() {
      _engine = ChessEngine();
      _selectedSquare = null;
      _selectedLegalMoves = const [];
      _hint = null;
      _endModalShown = false;
      _confettiActive = false;
      _glidingPiece = null;
      _captureRippleSq = null;
      _calloutText = null;
      _boardFlipped = widget.isVsAi && widget.humanColor == ChessColor.black;
      _resetClocks();
    });
    _scheduleAiIfNeeded();
  }

  void _cycleTheme() {
    HapticFeedback.selectionClick();
    final idx = ChessBoardThemes.all.indexWhere((t) => t.id == _theme.id);
    setState(() {
      _theme = ChessBoardThemes.all[(idx + 1) % ChessBoardThemes.all.length];
    });
  }

  Future<ChessPieceType?> _pickPromotionPiece(ChessColor color) {
    final choices = const [
      (type: ChessPieceType.queen, label: 'Queen', key: 'promote_queen'),
      (type: ChessPieceType.rook, label: 'Rook', key: 'promote_rook'),
      (type: ChessPieceType.bishop, label: 'Bishop', key: 'promote_bishop'),
      (type: ChessPieceType.knight, label: 'Knight', key: 'promote_knight'),
    ];
    return showDialog<ChessPieceType>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Promote Pawn',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: choices.map((c) {
                  return GestureDetector(
                    key: ValueKey(c.key),
                    onTap: () => Navigator.of(dialogCtx).pop(c.type),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: VibeColors.bgDeep,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: VibeColors.warmGold,
                          width: 2.2,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _NeonChessPiece(
                            piece: ChessPiece(color, c.type),
                            size: 38,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            c.label,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMoveLogSheet() {
    final pairs = <String>[];
    for (var i = 0; i < _engine.moveHistory.length; i += 2) {
      final moveNum = (i ~/ 2) + 1;
      final w = _engine.moveHistory[i].san;
      final b = (i + 1 < _engine.moveHistory.length)
          ? _engine.moveHistory[i + 1].san
          : '';
      pairs.add('$moveNum. $w${b.isEmpty ? '' : '  $b'}');
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: CartoonCard(
            borderColor: VibeColors.neonOrange,
            glow: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        color: VibeColors.neonOrange,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Chess Move Log (SAN)',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      NeonBadge(
                        label: '${_engine.moveHistory.length} PLY',
                        color: VibeColors.warmGold,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (pairs.isEmpty)
                    const Text(
                      'No moves played yet.',
                      style: TextStyle(
                        color: VibeColors.textMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: pairs.length,
                        itemBuilder: (_, idx) => Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: VibeColors.bgDeep,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: VibeColors.surfaceLight,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              pairs[idx],
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showGameOverModal() {
    final winColor = _engine.winner;
    final statusLabel = switch (_engine.status) {
      ChessGameStatus.checkmate => '♛ CHECKMATE!',
      ChessGameStatus.stalemate => 'STALEMATE',
      ChessGameStatus.insufficientMaterial => 'INSUFFICIENT MATERIAL',
      ChessGameStatus.fiftyMoveRule => '50-MOVE DRAW',
      ChessGameStatus.threefoldRepetition => '3-FOLD REPETITION',
      ChessGameStatus.timeout => '⏰ TIME OUT!',
      ChessGameStatus.resigned => '🏳️ RESIGNED',
      ChessGameStatus.playing => 'GAME OVER',
    };
    final humanWonAi = widget.isVsAi && winColor == widget.humanColor;
    final hasNextLevel =
        humanWonAi && widget.level!.number < ChessLevels.all.length;
    final starsEarned = humanWonAi
        ? (_engine.moveHistory.length <= 50
              ? 3
              : (_engine.moveHistory.length <= 90 ? 2 : 1))
        : 0;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => Dialog(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NeonBadge(
                label: statusLabel,
                color: winColor == null
                    ? VibeColors.electricCyan
                    : VibeColors.warmGold,
                filled: true,
                glow: true,
              ),
              const SizedBox(height: 12),
              Text(
                winColor == null
                    ? "It's a Draw!"
                    : '${_nameFor(winColor)} Wins!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (starsEarned > 0) ...[
                const SizedBox(height: 8),
                Text(
                  List.generate(
                    3,
                    (i) => i < starsEarned ? '★' : '☆',
                  ).join(' '),
                  style: const TextStyle(
                    fontSize: 26,
                    color: VibeColors.warmGold,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              const NeonBadge(
                label: 'OFFLINE • PARTY STATS UNCHANGED',
                color: VibeColors.hotMagenta,
              ),
              const SizedBox(height: 12),
              BouncyCartoonButton(
                key: const ValueKey('chess_forfeit_button'),
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                borderRadius: 12,
                borderWidth: 2,
                backgroundColor: VibeColors.surfaceLight,
                borderColor: VibeColors.hotMagenta,
                onPressed: () =>
                    PartyBountiesSheet.show(dialogCtx, initialTab: 1),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    "🔥 DRAW LOSER'S FORFEIT",
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: VibeColors.hotMagenta,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: BouncyCartoonButton(
                      height: 44,
                      padding: EdgeInsets.zero,
                      backgroundColor: VibeColors.surfaceLight,
                      borderColor: VibeColors.electricCyan,
                      onPressed: () async {
                        Navigator.of(dialogCtx).pop();
                        await AdManager.instance.showInterstitialOnMatchBreak();
                        if (mounted) Navigator.of(context).pop();
                      },
                      child: const Text(
                        'FINISH',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: VibeColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BouncyCartoonButton(
                      height: 44,
                      padding: EdgeInsets.zero,
                      backgroundColor: hasNextLevel
                          ? VibeColors.neonOrange
                          : VibeColors.acidLime,
                      onPressed: () {
                        Navigator.of(dialogCtx).pop();
                        if (hasNextLevel) {
                          final next = ChessLevels.byNumber(
                            widget.level!.number + 1,
                          );
                          Navigator.of(context).pushReplacement(
                            VibePageRoute(
                              builder: (_) => ChessBoardScreen.vsAi(
                                profileService: widget.profileService,
                                level: next,
                                humanColor: widget.humanColor,
                                timeControl: widget.timeControl,
                              ),
                            ),
                          );
                        } else {
                          _rematch();
                        }
                      },
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          hasNextLevel ? 'NEXT LEVEL ➡' : 'REMATCH',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: VibeColors.bgDeep,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topColor = _boardFlipped ? ChessColor.white : ChessColor.black;
    final bottomColor = topColor.opposite;
    final modeBadge = widget.isVsAi ? 'LVL ${widget.level!.number}' : '2P';

    return VibeScaffoldBackground(
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              titleSpacing: 4,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Flexible(
                    child: Text(
                      'Chess',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: NeonBadge(
                        label: modeBadge,
                        color: widget.isVsAi
                            ? widget.level!.accentColor
                            : VibeColors.hotMagenta,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (widget.timeControl.isTimed)
                  IconButton(
                    key: const ValueKey('chess_clock_pause'),
                    tooltip: _isPaused ? 'Resume clock' : 'Pause clock',
                    onPressed: _togglePause,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    icon: Icon(
                      _isPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      size: 20,
                      color: VibeColors.warmGold,
                    ),
                  ),
                IconButton(
                  key: const ValueKey('chess_theme_button'),
                  tooltip: 'Switch board theme',
                  onPressed: _cycleTheme,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  icon: Icon(
                    Icons.palette_outlined,
                    size: 20,
                    color: _theme.borderColor,
                  ),
                ),
                IconButton(
                  key: const ValueKey('chess_eval_toggle'),
                  tooltip: 'Toggle eval bar',
                  onPressed: () => setState(() => _showEvalBar = !_showEvalBar),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  icon: Icon(
                    Icons.analytics_outlined,
                    size: 20,
                    color: _showEvalBar
                        ? VibeColors.electricCyan
                        : VibeColors.textMuted,
                  ),
                ),
                IconButton(
                  key: const ValueKey('chess_log_button'),
                  tooltip: 'Move log',
                  onPressed: _showMoveLogSheet,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  icon: const Icon(
                    Icons.history_rounded,
                    size: 20,
                    color: VibeColors.warmGold,
                  ),
                ),
                IconButton(
                  key: const ValueKey('chess_flip_button'),
                  tooltip: 'Flip board',
                  onPressed: () =>
                      setState(() => _boardFlipped = !_boardFlipped),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  icon: const Icon(
                    Icons.flip_camera_android_rounded,
                    size: 20,
                    color: VibeColors.acidLime,
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: SafeArea(
              child: AnimatedBuilder(
                animation: _shakeController,
                builder: (context, child) {
                  final t = _shakeController.value;
                  final dx = (t == 0 || t == 1)
                      ? 0.0
                      : math.sin(t * math.pi * 6) * 5.0 * (1.0 - t);
                  return Transform.translate(
                    offset: Offset(dx, 0),
                    child: child,
                  );
                },
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: _buildPlayerHud(topColor),
                    ),
                    if (_showEvalBar)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                        child: _buildEvalBar(),
                      ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Stack(
                              children: [
                                _buildBoardGrid(),
                                if (_calloutText != null)
                                  _buildFloatingCallout(),
                                if (_isPaused) _buildPauseOverlay(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: _buildPlayerHud(bottomColor),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: BouncyCartoonButton(
                              key: const ValueKey('chess_hint_button'),
                              height: 38,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              borderRadius: 12,
                              borderWidth: 2,
                              backgroundColor: VibeColors.surfaceLight,
                              borderColor: VibeColors.warmGold,
                              enabled: !_isAiTurn && !_engine.isGameOver,
                              onPressed: _requestHint,
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '💡 HINT',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: VibeColors.warmGold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BouncyCartoonButton(
                              key: const ValueKey('chess_undo_button'),
                              height: 38,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              borderRadius: 12,
                              borderWidth: 2,
                              backgroundColor: VibeColors.surfaceLight,
                              borderColor: VibeColors.electricCyan,
                              enabled:
                                  _engine.moveHistory.isNotEmpty &&
                                  !_engine.isGameOver,
                              onPressed: _undo,
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '↩️ UNDO',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: VibeColors.electricCyan,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BouncyCartoonButton(
                              key: const ValueKey('chess_resign_button'),
                              height: 38,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              borderRadius: 12,
                              borderWidth: 2,
                              backgroundColor: VibeColors.surfaceLight,
                              borderColor: VibeColors.danger,
                              enabled: !_engine.isGameOver,
                              onPressed: _resign,
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '🏳️ RESIGN',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: VibeColors.danger,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          NeonConfettiOverlay(
            isPlaying: _confettiActive,
            triggerKey: _confettiKey,
            accentColor: VibeColors.neonOrange,
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerHud(ChessColor color) {
    final isActive = !_engine.isGameOver && _engine.sideToMove == color;
    final captured = color == ChessColor.white
        ? _engine.capturedByWhite
        : _engine.capturedByBlack;
    final advantage = _engine.materialAdvantageFor(color);
    final clockSec = color == ChessColor.white
        ? _whiteSecondsLeft
        : _blackSecondsLeft;
    final isLowTime = widget.timeControl.isTimed && clockSec <= 15;
    final borderColor = isActive
        ? (color == ChessColor.white
              ? VibeColors.electricCyan
              : VibeColors.hotMagenta)
        : VibeColors.surfaceLight;

    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: VibeColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: isActive ? 2.8 : 2),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: borderColor.withValues(alpha: 0.4),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          NeonAvatarBadge(
            avatar: PresetAvatars.byId(_avatarFor(color)),
            size: 32,
            isActiveTurn: isActive,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _nameFor(color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        captured.isEmpty
                            ? (color == ChessColor.white ? 'White' : 'Black')
                            : captured.take(7).map((p) => p.symbol).join(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: VibeColors.textMuted,
                          height: 1.1,
                        ),
                      ),
                    ),
                    if (advantage > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '+$advantage',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: VibeColors.acidLime,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (widget.timeControl.isTimed)
            Container(
              key: ValueKey('chess_clock_${color.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isLowTime
                    ? VibeColors.danger.withValues(alpha: 0.24)
                    : VibeColors.bgDeep,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isLowTime ? VibeColors.danger : borderColor,
                  width: 2,
                ),
              ),
              child: Text(
                _formatClock(clockSec),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: isLowTime ? VibeColors.danger : VibeColors.textPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEvalBar() {
    final cp = _engine.evaluateCentipawns().clamp(-900, 900);
    final whiteRatio = ((cp + 900) / 1800.0).clamp(0.08, 0.92);
    return ClipRRect(
      key: const ValueKey('chess_eval_bar'),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 8,
        color: VibeColors.hotMagenta.withValues(alpha: 0.65),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: whiteRatio,
          child: Container(color: VibeColors.electricCyan),
        ),
      ),
    );
  }

  Widget _buildBoardGrid() {
    final lastMove = _engine.moveHistory.isEmpty
        ? null
        : _engine.moveHistory.last;
    final checkedKingSq = _engine.isInCheck(_engine.sideToMove)
        ? _engine.findKing(_engine.sideToMove)
        : -1;
    final targetSquares = {for (final m in _selectedLegalMoves) m.to};

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _theme.borderColor, width: 3),
        boxShadow: [
          const BoxShadow(
            color: VibeColors.borderDark,
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
          BoxShadow(
            color: _theme.borderColor.withValues(alpha: 0.3),
            blurRadius: 14,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sqSize = constraints.maxWidth / 8.0;
            return Stack(
              children: [
                Column(
                  children: List.generate(8, (visualRow) {
                    final boardRow = _boardFlipped ? 7 - visualRow : visualRow;
                    return Expanded(
                      child: Row(
                        children: List.generate(8, (visualCol) {
                          final boardCol = _boardFlipped
                              ? 7 - visualCol
                              : visualCol;
                          final sq = ChessEngine.squareOf(boardRow, boardCol);
                          final isLight = (boardRow + boardCol).isEven;
                          final piece = _engine.board[sq];
                          final isSelected = _selectedSquare == sq;
                          final isLastMove =
                              lastMove != null &&
                              (lastMove.from == sq || lastMove.to == sq);
                          final isHintSq =
                              _hint != null &&
                              (_hint!.move.from == sq || _hint!.move.to == sq);
                          final isLegalTarget = targetSquares.contains(sq);
                          final isChecked = sq == checkedKingSq;
                          final hideGliding =
                              _glidingPiece != null && _glideTo == sq;

                          Color bg = isLight
                              ? _theme.lightSquare
                              : _theme.darkSquare;
                          if (isSelected) {
                            bg = _theme.highlightColor.withValues(alpha: 0.45);
                          } else if (isHintSq) {
                            bg = VibeColors.warmGold.withValues(alpha: 0.42);
                          } else if (isLastMove) {
                            bg = _theme.borderColor.withValues(alpha: 0.25);
                          }

                          final pieceWidget = (piece == null || hideGliding)
                              ? null
                              : _NeonChessPiece(
                                  piece: piece,
                                  size: sqSize * 0.84,
                                );

                          final draggablePiece =
                              (pieceWidget != null &&
                                  !_isAiTurn &&
                                  !_isPaused &&
                                  !_engine.isGameOver &&
                                  piece!.color == _engine.sideToMove)
                              ? Draggable<int>(
                                  data: sq,
                                  feedback: Material(
                                    color: Colors.transparent,
                                    child: _NeonChessPiece(
                                      piece: piece,
                                      size: sqSize * 1.05,
                                    ),
                                  ),
                                  childWhenDragging: Opacity(
                                    opacity: 0.25,
                                    child: pieceWidget,
                                  ),
                                  child: pieceWidget,
                                )
                              : pieceWidget;

                          return Expanded(
                            child: DragTarget<int>(
                              onWillAcceptWithDetails: (d) =>
                                  d.data != sq && !_isAiTurn && !_isPaused,
                              onAcceptWithDetails: (d) =>
                                  _onPieceDropped(d.data, sq),
                              builder: (ctx, _, _) {
                                return GestureDetector(
                                  key: ValueKey(
                                    'chess_sq_${ChessEngine.algebraic(sq)}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _onSquareTap(sq),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: bg,
                                      boxShadow: isChecked
                                          ? [
                                              BoxShadow(
                                                color: VibeColors.danger
                                                    .withValues(alpha: 0.85),
                                                blurRadius: 12,
                                                spreadRadius: 1,
                                              ),
                                            ]
                                          : null,
                                      border: isChecked
                                          ? Border.all(
                                              color: VibeColors.danger,
                                              width: 2.5,
                                            )
                                          : null,
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        if (visualCol == 0)
                                          Positioned(
                                            top: 1,
                                            left: 2,
                                            child: Text(
                                              '${8 - boardRow}',
                                              style: TextStyle(
                                                fontSize: 7.5,
                                                fontWeight: FontWeight.w900,
                                                color: VibeColors.textMuted
                                                    .withValues(alpha: 0.72),
                                              ),
                                            ),
                                          ),
                                        if (visualRow == 7)
                                          Positioned(
                                            bottom: 1,
                                            right: 2,
                                            child: Text(
                                              String.fromCharCode(
                                                'a'.codeUnitAt(0) + boardCol,
                                              ),
                                              style: TextStyle(
                                                fontSize: 7.5,
                                                fontWeight: FontWeight.w900,
                                                color: VibeColors.textMuted
                                                    .withValues(alpha: 0.72),
                                              ),
                                            ),
                                          ),
                                        if (isLegalTarget && piece == null)
                                          Container(
                                            width: sqSize * 0.28,
                                            height: sqSize * 0.28,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: _theme.highlightColor
                                                  .withValues(alpha: 0.72),
                                            ),
                                          ),
                                        if (isLegalTarget && piece != null)
                                          Container(
                                            width: sqSize * 0.86,
                                            height: sqSize * 0.86,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: VibeColors.danger
                                                    .withValues(alpha: 0.85),
                                                width: 3,
                                              ),
                                            ),
                                          ),
                                        ?draggablePiece,
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        }),
                      ),
                    );
                  }),
                ),
                if (_glidingPiece != null &&
                    _glideFrom != null &&
                    _glideTo != null)
                  _buildGlidingPieceOverlay(sqSize),
                if (_captureRippleSq != null)
                  _buildCaptureRippleOverlay(sqSize),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildGlidingPieceOverlay(double sqSize) {
    final fr = _boardFlipped
        ? 7 - ChessEngine.rowOf(_glideFrom!)
        : ChessEngine.rowOf(_glideFrom!);
    final fc = _boardFlipped
        ? 7 - ChessEngine.colOf(_glideFrom!)
        : ChessEngine.colOf(_glideFrom!);
    final tr = _boardFlipped
        ? 7 - ChessEngine.rowOf(_glideTo!)
        : ChessEngine.rowOf(_glideTo!);
    final tc = _boardFlipped
        ? 7 - ChessEngine.colOf(_glideTo!)
        : ChessEngine.colOf(_glideTo!);

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _moveAnimController,
        builder: (_, _) {
          final t = Curves.easeOutCubic.transform(_moveAnimController.value);
          final left = (fc + (tc - fc) * t) * sqSize + sqSize * 0.08;
          final top = (fr + (tr - fr) * t) * sqSize + sqSize * 0.08;
          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                child: _NeonChessPiece(
                  piece: _glidingPiece!,
                  size: sqSize * 0.84,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCaptureRippleOverlay(double sqSize) {
    final vr = _boardFlipped
        ? 7 - ChessEngine.rowOf(_captureRippleSq!)
        : ChessEngine.rowOf(_captureRippleSq!);
    final vc = _boardFlipped
        ? 7 - ChessEngine.colOf(_captureRippleSq!)
        : ChessEngine.colOf(_captureRippleSq!);
    final cx = (vc + 0.5) * sqSize;
    final cy = (vr + 0.5) * sqSize;

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _captureRippleController,
        builder: (_, _) {
          final t = Curves.easeOutCubic.transform(
            _captureRippleController.value,
          );
          final r = sqSize * (0.28 + 0.48 * t);
          return Stack(
            children: [
              Positioned(
                left: cx - r,
                top: cy - r,
                child: Container(
                  width: r * 2,
                  height: r * 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: VibeColors.hotMagenta.withValues(
                        alpha: (1 - t) * 0.9,
                      ),
                      width: 3.5 * (1 - t * 0.4),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFloatingCallout() {
    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _calloutController,
          builder: (_, _) {
            final raw = _calloutController.value;
            if (raw <= 0 || raw >= 1) return const SizedBox.shrink();
            final pop = Curves.easeOutBack.transform(
              (raw / 0.25).clamp(0.0, 1.0),
            );
            final fade = raw > 0.65
                ? (1.0 - (raw - 0.65) / 0.35).clamp(0.0, 1.0)
                : 1.0;
            return Opacity(
              opacity: fade,
              child: Transform.scale(
                scale: 0.7 + 0.3 * pop,
                child: CartoonCalloutChip(
                  key: const ValueKey('chess_callout'),
                  label: _calloutText!,
                  accentColor: _calloutColor,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPauseOverlay() {
    return Container(
      color: VibeColors.bgDeep.withValues(alpha: 0.88),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.pause_circle_filled_rounded,
            size: 56,
            color: VibeColors.warmGold,
          ),
          const SizedBox(height: 8),
          const Text(
            'CLOCK PAUSED',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 160,
            child: BouncyCartoonButton(
              height: 40,
              padding: EdgeInsets.zero,
              backgroundColor: VibeColors.acidLime,
              onPressed: _togglePause,
              child: const Text(
                'RESUME',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: VibeColors.bgDeep,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chess Tactics Puzzles Screen (6 Mate-in-1 Brainteasers)
// ---------------------------------------------------------------------------

class ChessPuzzlesScreen extends StatefulWidget {
  const ChessPuzzlesScreen({super.key, this.preferences});

  final SharedPreferences? preferences;

  @override
  State<ChessPuzzlesScreen> createState() => _ChessPuzzlesScreenState();
}

class _ChessPuzzlesScreenState extends State<ChessPuzzlesScreen> {
  int _puzzleIndex = 0;
  late ChessEngine _engine;
  int? _selectedSq;
  List<ChessMove> _legalFromSelected = const [];
  Set<String> _solvedIds = {};
  bool _showHint = false;
  bool _solvedCurrent = false;
  String? _feedback;
  Color _feedbackColor = VibeColors.acidLime;

  @override
  void initState() {
    super.initState();
    _loadPuzzle(0);
    _loadSolved();
  }

  Future<void> _loadSolved() async {
    final data = await ChessLevelProgress.load(widget.preferences);
    if (!mounted) return;
    setState(() => _solvedIds = data.solvedPuzzles);
  }

  void _loadPuzzle(int idx) {
    final puzzle = ChessTacticsPuzzles.all[idx];
    _puzzleIndex = idx;
    _engine = ChessEngine(fen: puzzle.fen);
    _selectedSq = null;
    _legalFromSelected = const [];
    _showHint = false;
    _solvedCurrent = false;
    _feedback = null;
  }

  Future<void> _onSquareTap(int sq) async {
    if (_solvedCurrent) return;
    final matching = _legalFromSelected.where((m) => m.to == sq).toList();
    if (matching.isNotEmpty) {
      final move = matching.firstWhere(
        (m) => m.promotion == ChessPieceType.queen,
        orElse: () => matching.first,
      );
      final puzzle = ChessTacticsPuzzles.all[_puzzleIndex];
      final clone = _engine.clone();
      clone.makeMove(move);
      if (clone.status == ChessGameStatus.checkmate) {
        HapticFeedback.heavyImpact();
        _engine.makeMove(move);
        await ChessLevelProgress.recordPuzzleSolved(
          puzzle.id,
          preferences: widget.preferences,
        );
        if (!mounted) return;
        setState(() {
          _solvedCurrent = true;
          _solvedIds = Set<String>.from(_solvedIds)..add(puzzle.id);
          _selectedSq = null;
          _legalFromSelected = const [];
          _feedback = '✅ ${puzzle.explanation}';
          _feedbackColor = VibeColors.acidLime;
        });
      } else {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedSq = null;
          _legalFromSelected = const [];
          _feedback = 'Not checkmate — try a sharper move!';
          _feedbackColor = VibeColors.danger;
        });
      }
      return;
    }

    final p = _engine.board[sq];
    if (p != null && p.color == _engine.sideToMove) {
      setState(() {
        _selectedSq = sq;
        _legalFromSelected = _engine.legalMoves(fromSquare: sq);
      });
    } else {
      setState(() {
        _selectedSq = null;
        _legalFromSelected = const [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final puzzle = ChessTacticsPuzzles.all[_puzzleIndex];
    final targetSquares = {for (final m in _legalFromSelected) m.to};
    const boardTheme = ChessBoardTheme(
      id: 'puzzle',
      name: 'Puzzle',
      lightSquare: Color(0xFF283457),
      darkSquare: Color(0xFF14192E),
      borderColor: VibeColors.electricCyan,
      highlightColor: VibeColors.acidLime,
    );

    return VibeScaffoldBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Chess Tactics')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(ChessTacticsPuzzles.all.length, (
                        idx,
                      ) {
                        final item = ChessTacticsPuzzles.all[idx];
                        final active = idx == _puzzleIndex;
                        final solved = _solvedIds.contains(item.id);
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            key: ValueKey('chess_puzzle_chip_${idx + 1}'),
                            onTap: () => setState(() => _loadPuzzle(idx)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? item.accentColor
                                    : VibeColors.surfaceCard,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: solved
                                      ? VibeColors.acidLime
                                      : item.accentColor,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                '${solved ? '✓ ' : ''}#${idx + 1}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: active
                                      ? VibeColors.bgDeep
                                      : VibeColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 10),
                  CartoonCard(
                    borderColor: puzzle.accentColor,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              puzzle.title,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            NeonBadge(
                              label: '${puzzle.difficulty} • MATE IN 1',
                              color: puzzle.accentColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_engine.sideToMove.label} to move — find checkmate!',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: VibeColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: boardTheme.borderColor,
                              width: 3,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: LayoutBuilder(
                              builder: (_, constraints) {
                                final sqSize = constraints.maxWidth / 8.0;
                                return Column(
                                  children: List.generate(8, (r) {
                                    return Expanded(
                                      child: Row(
                                        children: List.generate(8, (c) {
                                          final sq = ChessEngine.squareOf(r, c);
                                          final isLight = (r + c).isEven;
                                          final piece = _engine.board[sq];
                                          final isSelected = _selectedSq == sq;
                                          final isTarget = targetSquares
                                              .contains(sq);
                                          final bg = isSelected
                                              ? boardTheme.highlightColor
                                                    .withValues(alpha: 0.45)
                                              : (isLight
                                                    ? boardTheme.lightSquare
                                                    : boardTheme.darkSquare);
                                          return Expanded(
                                            child: GestureDetector(
                                              key: ValueKey(
                                                'puzzle_sq_${ChessEngine.algebraic(sq)}',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () => _onSquareTap(sq),
                                              child: Container(
                                                color: bg,
                                                child: Stack(
                                                  alignment: Alignment.center,
                                                  children: [
                                                    if (isTarget &&
                                                        piece == null)
                                                      Container(
                                                        width: sqSize * 0.28,
                                                        height: sqSize * 0.28,
                                                        decoration:
                                                            BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              color: boardTheme
                                                                  .highlightColor
                                                                  .withValues(
                                                                    alpha: 0.72,
                                                                  ),
                                                            ),
                                                      ),
                                                    if (isTarget &&
                                                        piece != null)
                                                      Container(
                                                        width: sqSize * 0.86,
                                                        height: sqSize * 0.86,
                                                        decoration:
                                                            BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              border: Border.all(
                                                                color:
                                                                    VibeColors
                                                                        .danger,
                                                                width: 3,
                                                              ),
                                                            ),
                                                      ),
                                                    if (piece != null)
                                                      _NeonChessPiece(
                                                        piece: piece,
                                                        size: sqSize * 0.84,
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ),
                                    );
                                  }),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_feedback != null) ...[
                    const SizedBox(height: 10),
                    CartoonCard(
                      borderColor: _feedbackColor,
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _feedback!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _feedbackColor,
                        ),
                      ),
                    ),
                  ],
                  if (_showHint && !_solvedCurrent) ...[
                    const SizedBox(height: 8),
                    CartoonCard(
                      borderColor: VibeColors.warmGold,
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        '💡 ${puzzle.hint}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: VibeColors.warmGold,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: BouncyCartoonButton(
                          height: 42,
                          padding: EdgeInsets.zero,
                          backgroundColor: VibeColors.surfaceLight,
                          borderColor: VibeColors.warmGold,
                          onPressed: () =>
                              setState(() => _showHint = !_showHint),
                          child: const Text(
                            '💡 HINT',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: VibeColors.warmGold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BouncyCartoonButton(
                          key: const ValueKey('chess_next_puzzle_button'),
                          height: 42,
                          padding: EdgeInsets.zero,
                          backgroundColor: VibeColors.acidLime,
                          onPressed: () => setState(() {
                            _loadPuzzle(
                              (_puzzleIndex + 1) %
                                  ChessTacticsPuzzles.all.length,
                            );
                          }),
                          child: const Text(
                            'NEXT PUZZLE ➡',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: VibeColors.bgDeep,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
