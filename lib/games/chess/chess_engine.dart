import 'chess_models.dart';

class ChessEngine {
  late List<List<ChessPiece?>> board;
  PieceColor turn = PieceColor.white;
  CastlingRights castling = CastlingRights();
  BoardPos? enPassantTarget;
  int halfMoveClock = 0;
  int fullMoveNumber = 1;
  ChessMove? lastMove;
  ChessGameStatus status = ChessGameStatus.playing;

  final List<ChessPiece> capturedWhite = [];
  final List<ChessPiece> capturedBlack = [];
  final List<ChessSnapshot> _history = [];
  final Map<String, int> _positionCounts = {};

  ChessEngine() {
    reset();
  }

  ChessEngine._empty();

  /// Creates an independent copy for AI search without mutating UI state.
  ChessEngine clone() {
    final copy = ChessEngine._empty()
      ..board = _copyBoard(board)
      ..turn = turn
      ..castling = castling.copy()
      ..enPassantTarget = enPassantTarget
      ..halfMoveClock = halfMoveClock
      ..fullMoveNumber = fullMoveNumber
      ..lastMove = lastMove
      ..status = status;
    copy.capturedWhite.addAll(capturedWhite);
    copy.capturedBlack.addAll(capturedBlack);
    copy._positionCounts.addAll(_positionCounts);
    return copy;
  }

  bool get canUndo => _history.isNotEmpty;

  int get moveCount => _history.length;

  /// Includes the live position, so a bot can recognize a draw after resume.
  Map<String, int> get positionCounts => Map.unmodifiable(_positionCounts);

  String get positionKey => _computePositionKey();

  // Snapshots hold the position *before* each move. Replaying this sequence
  // rebuilds castling, captures, en passant, repetition counts and Undo.
  Iterable<ChessMove> get moveHistory sync* {
    for (final position in _history.skip(1)) {
      yield position.lastMove!;
    }
    if (lastMove != null) yield lastMove!;
  }

  PieceColor? get winner =>
      status == ChessGameStatus.checkmate ? turn.opponent : null;

  int get materialAdvantageWhite {
    int whiteSum = 0;
    int blackSum = 0;
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = board[r][c];
        if (p == null || p.type == PieceType.king) continue;
        if (p.color == PieceColor.white) {
          whiteSum += p.type.value;
        } else {
          blackSum += p.type.value;
        }
      }
    }
    return (whiteSum - blackSum) ~/ 100;
  }

  void reset() {
    board = List.generate(8, (_) => List<ChessPiece?>.filled(8, null));

    const backRank = [
      PieceType.rook,
      PieceType.knight,
      PieceType.bishop,
      PieceType.queen,
      PieceType.king,
      PieceType.bishop,
      PieceType.knight,
      PieceType.rook,
    ];

    for (var c = 0; c < 8; c++) {
      board[0][c] = ChessPiece(color: PieceColor.black, type: backRank[c]);
      board[1][c] = const ChessPiece(
        color: PieceColor.black,
        type: PieceType.pawn,
      );
      board[6][c] = const ChessPiece(
        color: PieceColor.white,
        type: PieceType.pawn,
      );
      board[7][c] = ChessPiece(color: PieceColor.white, type: backRank[c]);
    }

    turn = PieceColor.white;
    castling = CastlingRights();
    enPassantTarget = null;
    halfMoveClock = 0;
    fullMoveNumber = 1;
    lastMove = null;
    capturedWhite.clear();
    capturedBlack.clear();
    _history.clear();
    _positionCounts.clear();

    final key = _computePositionKey();
    _positionCounts[key] = 1;
    status = ChessGameStatus.playing;
  }

  ChessPiece? pieceAt(BoardPos pos) =>
      pos.isValid ? board[pos.row][pos.col] : null;

  BoardPos? findKing(PieceColor color) {
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = board[r][c];
        if (p != null && p.color == color && p.type == PieceType.king) {
          return BoardPos(r, c);
        }
      }
    }
    return null;
  }

  bool isInCheck(PieceColor color) {
    final kingPos = findKing(color);
    if (kingPos == null) return false;
    return isSquareAttacked(kingPos, color.opponent);
  }

  bool isSquareAttacked(BoardPos pos, PieceColor byColor) {
    // Pawns
    final pawnRow = byColor == PieceColor.white ? pos.row + 1 : pos.row - 1;
    for (final dc in const [-1, 1]) {
      final pPos = BoardPos(pawnRow, pos.col + dc);
      final p = pieceAt(pPos);
      if (p != null && p.color == byColor && p.type == PieceType.pawn) {
        return true;
      }
    }

    // Knights
    const knightOffsets = [
      [-2, -1], [-2, 1], [-1, -2], [-1, 2],
      [1, -2], [1, 2], [2, -1], [2, 1],
    ];
    for (final d in knightOffsets) {
      final p = pieceAt(BoardPos(pos.row + d[0], pos.col + d[1]));
      if (p != null && p.color == byColor && p.type == PieceType.knight) {
        return true;
      }
    }

    // King
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final p = pieceAt(BoardPos(pos.row + dr, pos.col + dc));
        if (p != null && p.color == byColor && p.type == PieceType.king) {
          return true;
        }
      }
    }

    // Diagonal rays (bishop / queen)
    const diagDirs = [
      [-1, -1], [-1, 1], [1, -1], [1, 1],
    ];
    for (final d in diagDirs) {
      var r = pos.row + d[0];
      var c = pos.col + d[1];
      while (r >= 0 && r < 8 && c >= 0 && c < 8) {
        final p = board[r][c];
        if (p != null) {
          if (p.color == byColor &&
              (p.type == PieceType.bishop || p.type == PieceType.queen)) {
            return true;
          }
          break;
        }
        r += d[0];
        c += d[1];
      }
    }

    // Orthogonal rays (rook / queen)
    const orthoDirs = [
      [-1, 0], [1, 0], [0, -1], [0, 1],
    ];
    for (final d in orthoDirs) {
      var r = pos.row + d[0];
      var c = pos.col + d[1];
      while (r >= 0 && r < 8 && c >= 0 && c < 8) {
        final p = board[r][c];
        if (p != null) {
          if (p.color == byColor &&
              (p.type == PieceType.rook || p.type == PieceType.queen)) {
            return true;
          }
          break;
        }
        r += d[0];
        c += d[1];
      }
    }

    return false;
  }

  List<ChessMove> legalMovesFor(BoardPos from) {
    final piece = pieceAt(from);
    if (piece == null || piece.color != turn) return const [];
    final pseudo = _pseudoMovesFor(from, piece);
    return pseudo.where(_leavesKingSafe).toList();
  }

  List<ChessMove> allLegalMoves([PieceColor? color]) {
    final targetColor = color ?? turn;
    final moves = <ChessMove>[];
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = board[r][c];
        if (p == null || p.color != targetColor) continue;
        final from = BoardPos(r, c);
        for (final move in _pseudoMovesFor(from, p)) {
          if (_leavesKingSafe(move)) {
            moves.add(move);
          }
        }
      }
    }
    return moves;
  }

  bool _leavesKingSafe(ChessMove move) {
    final moving = board[move.from.row][move.from.col]!;
    final savedTo = board[move.to.row][move.to.col];
    ChessPiece? savedEp;
    if (move.isEnPassant) {
      savedEp = board[move.from.row][move.to.col];
      board[move.from.row][move.to.col] = null;
    }

    board[move.from.row][move.from.col] = null;
    board[move.to.row][move.to.col] = move.promotion != null
        ? ChessPiece(color: moving.color, type: move.promotion!)
        : moving;

    // Note: castling squares are already checked for attacks in _pseudoMovesFor,
    // and moving king from->to checks final king safety here.
    final safe = !isInCheck(moving.color);

    board[move.from.row][move.from.col] = moving;
    board[move.to.row][move.to.col] = savedTo;
    if (move.isEnPassant) {
      board[move.from.row][move.to.col] = savedEp;
    }
    return safe;
  }

  List<ChessMove> _pseudoMovesFor(BoardPos from, ChessPiece piece) {
    switch (piece.type) {
      case PieceType.pawn:
        return _pawnMoves(from, piece.color);
      case PieceType.knight:
        return _stepMoves(from, piece.color, const [
          [-2, -1], [-2, 1], [-1, -2], [-1, 2],
          [1, -2], [1, 2], [2, -1], [2, 1],
        ]);
      case PieceType.bishop:
        return _slideMoves(from, piece.color, const [
          [-1, -1], [-1, 1], [1, -1], [1, 1],
        ]);
      case PieceType.rook:
        return _slideMoves(from, piece.color, const [
          [-1, 0], [1, 0], [0, -1], [0, 1],
        ]);
      case PieceType.queen:
        return _slideMoves(from, piece.color, const [
          [-1, -1], [-1, 1], [1, -1], [1, 1],
          [-1, 0], [1, 0], [0, -1], [0, 1],
        ]);
      case PieceType.king:
        return _kingMoves(from, piece.color);
    }
  }

  List<ChessMove> _pawnMoves(BoardPos from, PieceColor color) {
    final moves = <ChessMove>[];
    final dir = color == PieceColor.white ? -1 : 1;
    final startRow = color == PieceColor.white ? 6 : 1;
    final promoRow = color == PieceColor.white ? 0 : 7;

    void addWithPromotion(
      BoardPos to, {
      ChessPiece? captured,
      bool isEp = false,
    }) {
      if (to.row == promoRow) {
        for (final promo in const [
          PieceType.queen,
          PieceType.rook,
          PieceType.bishop,
          PieceType.knight,
        ]) {
          moves.add(ChessMove(
            from: from,
            to: to,
            promotion: promo,
            capturedPiece: captured,
          ));
        }
      } else {
        moves.add(ChessMove(
          from: from,
          to: to,
          isEnPassant: isEp,
          capturedPiece: captured,
        ));
      }
    }

    // Forward 1 & 2
    final oneAhead = BoardPos(from.row + dir, from.col);
    if (oneAhead.isValid && pieceAt(oneAhead) == null) {
      addWithPromotion(oneAhead);
      if (from.row == startRow) {
        final twoAhead = BoardPos(from.row + dir * 2, from.col);
        if (twoAhead.isValid && pieceAt(twoAhead) == null) {
          moves.add(ChessMove(from: from, to: twoAhead));
        }
      }
    }

    // Diagonal captures & en passant
    for (final dc in const [-1, 1]) {
      final diag = BoardPos(from.row + dir, from.col + dc);
      if (!diag.isValid) continue;
      final target = pieceAt(diag);
      if (target != null && target.color != color) {
        addWithPromotion(diag, captured: target);
      } else if (enPassantTarget != null && diag == enPassantTarget) {
        final epPawn = pieceAt(BoardPos(from.row, diag.col));
        if (epPawn != null &&
            epPawn.color != color &&
            epPawn.type == PieceType.pawn) {
          addWithPromotion(diag, captured: epPawn, isEp: true);
        }
      }
    }

    return moves;
  }

  List<ChessMove> _stepMoves(
    BoardPos from,
    PieceColor color,
    List<List<int>> offsets,
  ) {
    final moves = <ChessMove>[];
    for (final d in offsets) {
      final to = BoardPos(from.row + d[0], from.col + d[1]);
      if (!to.isValid) continue;
      final target = pieceAt(to);
      if (target == null || target.color != color) {
        moves.add(ChessMove(from: from, to: to, capturedPiece: target));
      }
    }
    return moves;
  }

  List<ChessMove> _slideMoves(
    BoardPos from,
    PieceColor color,
    List<List<int>> dirs,
  ) {
    final moves = <ChessMove>[];
    for (final d in dirs) {
      var r = from.row + d[0];
      var c = from.col + d[1];
      while (r >= 0 && r < 8 && c >= 0 && c < 8) {
        final to = BoardPos(r, c);
        final target = board[r][c];
        if (target == null) {
          moves.add(ChessMove(from: from, to: to));
        } else {
          if (target.color != color) {
            moves.add(ChessMove(from: from, to: to, capturedPiece: target));
          }
          break;
        }
        r += d[0];
        c += d[1];
      }
    }
    return moves;
  }

  List<ChessMove> _kingMoves(BoardPos from, PieceColor color) {
    final moves = _stepMoves(from, color, const [
      [-1, -1], [-1, 0], [-1, 1],
      [0, -1], [0, 1],
      [1, -1], [1, 0], [1, 1],
    ]);

    final homeRow = color == PieceColor.white ? 7 : 0;
    if (from.row != homeRow || from.col != 4) return moves;
    if (isInCheck(color)) return moves;

    final enemy = color.opponent;
    final canKingSide = color == PieceColor.white
        ? castling.whiteKingSide
        : castling.blackKingSide;
    final canQueenSide = color == PieceColor.white
        ? castling.whiteQueenSide
        : castling.blackQueenSide;

    // King-side castling
    if (canKingSide) {
      final rook = board[homeRow][7];
      if (rook != null &&
          rook.color == color &&
          rook.type == PieceType.rook &&
          board[homeRow][5] == null &&
          board[homeRow][6] == null &&
          !isSquareAttacked(BoardPos(homeRow, 5), enemy) &&
          !isSquareAttacked(BoardPos(homeRow, 6), enemy)) {
        moves.add(ChessMove(
          from: from,
          to: BoardPos(homeRow, 6),
          isCastleKingSide: true,
        ));
      }
    }

    // Queen-side castling
    if (canQueenSide) {
      final rook = board[homeRow][0];
      if (rook != null &&
          rook.color == color &&
          rook.type == PieceType.rook &&
          board[homeRow][1] == null &&
          board[homeRow][2] == null &&
          board[homeRow][3] == null &&
          !isSquareAttacked(BoardPos(homeRow, 3), enemy) &&
          !isSquareAttacked(BoardPos(homeRow, 2), enemy)) {
        moves.add(ChessMove(
          from: from,
          to: BoardPos(homeRow, 2),
          isCastleQueenSide: true,
        ));
      }
    }

    return moves;
  }

  /// Applies [move] cleanly without saving undo history (used during search).
  void applyMoveFast(ChessMove move) {
    final moving = board[move.from.row][move.from.col]!;
    final captured = move.isEnPassant
        ? board[move.from.row][move.to.col]
        : board[move.to.row][move.to.col];

    board[move.from.row][move.from.col] = null;
    if (move.isEnPassant) {
      board[move.from.row][move.to.col] = null;
    }

    board[move.to.row][move.to.col] = move.promotion != null
        ? ChessPiece(color: moving.color, type: move.promotion!)
        : moving;

    // Handle castling rook movement
    if (move.isCastleKingSide) {
      board[move.from.row][5] = board[move.from.row][7];
      board[move.from.row][7] = null;
    } else if (move.isCastleQueenSide) {
      board[move.from.row][3] = board[move.from.row][0];
      board[move.from.row][0] = null;
    }

    // Update castling rights when king/rook moves or rook is captured
    _updateCastlingRights(moving, move);

    // Update en passant square
    if (moving.type == PieceType.pawn &&
        (move.to.row - move.from.row).abs() == 2) {
      enPassantTarget = BoardPos(
        (move.from.row + move.to.row) ~/ 2,
        move.from.col,
      );
    } else {
      enPassantTarget = null;
    }

    if (moving.type == PieceType.pawn || captured != null) {
      halfMoveClock = 0;
    } else {
      halfMoveClock++;
    }

    if (turn == PieceColor.black) {
      fullMoveNumber++;
    }

    lastMove = move;
    turn = turn.opponent;
  }

  /// Makes [move] on the live game board, recording undo history & game status.
  bool makeMove(ChessMove move) {
    if (status.isGameOver) return false;
    final moving = pieceAt(move.from);
    if (moving == null || moving.color != turn) return false;

    _history.add(ChessSnapshot(
      board: _copyBoard(board),
      turn: turn,
      castling: castling.copy(),
      enPassantTarget: enPassantTarget,
      halfMoveClock: halfMoveClock,
      fullMoveNumber: fullMoveNumber,
      lastMove: lastMove,
      capturedWhite: List<ChessPiece>.from(capturedWhite),
      capturedBlack: List<ChessPiece>.from(capturedBlack),
      positionKey: _computePositionKey(),
    ));

    final captured = move.isEnPassant
        ? board[move.from.row][move.to.col]
        : board[move.to.row][move.to.col];

    if (captured != null) {
      if (captured.color == PieceColor.white) {
        capturedWhite.add(captured);
      } else {
        capturedBlack.add(captured);
      }
    }

    applyMoveFast(move);

    final newKey = _computePositionKey();
    _positionCounts[newKey] = (_positionCounts[newKey] ?? 0) + 1;
    _refreshStatus(newKey);
    return true;
  }

  bool undoMove() {
    if (_history.isEmpty) return false;

    final currentKey = _computePositionKey();
    final count = _positionCounts[currentKey] ?? 0;
    if (count <= 1) {
      _positionCounts.remove(currentKey);
    } else {
      _positionCounts[currentKey] = count - 1;
    }

    final prev = _history.removeLast();
    board = prev.board;
    turn = prev.turn;
    castling = prev.castling;
    enPassantTarget = prev.enPassantTarget;
    halfMoveClock = prev.halfMoveClock;
    fullMoveNumber = prev.fullMoveNumber;
    lastMove = prev.lastMove;
    capturedWhite
      ..clear()
      ..addAll(prev.capturedWhite);
    capturedBlack
      ..clear()
      ..addAll(prev.capturedBlack);

    _refreshStatus(prev.positionKey);
    return true;
  }

  void _updateCastlingRights(ChessPiece moving, ChessMove move) {
    if (moving.type == PieceType.king) {
      if (moving.color == PieceColor.white) {
        castling.whiteKingSide = false;
        castling.whiteQueenSide = false;
      } else {
        castling.blackKingSide = false;
        castling.blackQueenSide = false;
      }
    } else if (moving.type == PieceType.rook) {
      if (move.from == const BoardPos(7, 7)) castling.whiteKingSide = false;
      if (move.from == const BoardPos(7, 0)) castling.whiteQueenSide = false;
      if (move.from == const BoardPos(0, 7)) castling.blackKingSide = false;
      if (move.from == const BoardPos(0, 0)) castling.blackQueenSide = false;
    }

    if (move.to == const BoardPos(7, 7)) castling.whiteKingSide = false;
    if (move.to == const BoardPos(7, 0)) castling.whiteQueenSide = false;
    if (move.to == const BoardPos(0, 7)) castling.blackKingSide = false;
    if (move.to == const BoardPos(0, 0)) castling.blackQueenSide = false;
  }

  void _refreshStatus(String positionKey) {
    final legal = allLegalMoves(turn);
    final checked = isInCheck(turn);

    if (legal.isEmpty) {
      status = checked ? ChessGameStatus.checkmate : ChessGameStatus.stalemate;
      return;
    }
    if (halfMoveClock >= 100) {
      status = ChessGameStatus.drawFiftyMove;
      return;
    }
    if ((_positionCounts[positionKey] ?? 0) >= 3) {
      status = ChessGameStatus.drawThreefold;
      return;
    }
    if (_isInsufficientMaterial()) {
      status = ChessGameStatus.drawInsufficientMaterial;
      return;
    }
    status = checked ? ChessGameStatus.check : ChessGameStatus.playing;
  }

  bool _isInsufficientMaterial() {
    final whitePieces = <(PieceType, BoardPos)>[];
    final blackPieces = <(PieceType, BoardPos)>[];

    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = board[r][c];
        if (p == null || p.type == PieceType.king) continue;
        final pos = BoardPos(r, c);
        if (p.color == PieceColor.white) {
          whitePieces.add((p.type, pos));
        } else {
          blackPieces.add((p.type, pos));
        }
      }
    }

    if (whitePieces.isEmpty && blackPieces.isEmpty) return true;

    if (whitePieces.isEmpty &&
        blackPieces.length == 1 &&
        (blackPieces.first.$1 == PieceType.bishop ||
            blackPieces.first.$1 == PieceType.knight)) {
      return true;
    }

    if (blackPieces.isEmpty &&
        whitePieces.length == 1 &&
        (whitePieces.first.$1 == PieceType.bishop ||
            whitePieces.first.$1 == PieceType.knight)) {
      return true;
    }

    if (whitePieces.length == 1 &&
        blackPieces.length == 1 &&
        whitePieces.first.$1 == PieceType.bishop &&
        blackPieces.first.$1 == PieceType.bishop) {
      final wColor = (whitePieces.first.$2.row + whitePieces.first.$2.col) % 2;
      final bColor = (blackPieces.first.$2.row + blackPieces.first.$2.col) % 2;
      return wColor == bColor;
    }

    return false;
  }

  String _computePositionKey() {
    final buf = StringBuffer();
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = board[r][c];
        if (p == null) {
          buf.write('.');
        } else {
          final code = switch (p.type) {
            PieceType.pawn => 'p',
            PieceType.knight => 'n',
            PieceType.bishop => 'b',
            PieceType.rook => 'r',
            PieceType.queen => 'q',
            PieceType.king => 'k',
          };
          buf.write(p.color == PieceColor.white ? code.toUpperCase() : code);
        }
      }
    }
    // An unusable en passant target does not distinguish repeated positions.
    final ep = enPassantTarget;
    var target = '-';
    if (ep != null) {
      for (final offset in const [-1, 1]) {
        final from = BoardPos(
          ep.row + (turn == PieceColor.white ? 1 : -1),
          ep.col + offset,
        );
        if (pieceAt(from)?.type == PieceType.pawn &&
            legalMovesFor(from).any((m) => m.isEnPassant)) {
          target = ep.algebraic;
          break;
        }
      }
    }
    buf.write('|${turn.name}|${castling.encode()}|$target');
    return buf.toString();
  }

  static List<List<ChessPiece?>> _copyBoard(List<List<ChessPiece?>> src) =>
      List.generate(8, (r) => List<ChessPiece?>.from(src[r]));
}
