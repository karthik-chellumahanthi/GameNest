part of 'chess_bot.dart';

// 0x88 board: ranks are 16 apart, so one mask detects an off-board step.
// Positive pieces are White, negative pieces Black, a8 = 0 and h1 = 119.
const _pawn = 1, _knight = 2, _bishop = 3, _rook = 4, _queen = 5, _king = 6;
const _knightSteps = [-33, -31, -18, -14, 14, 18, 31, 33];
const _diagonals = [-17, -15, 15, 17];
const _straight = [-16, -1, 1, 16];
const _kingSteps = [..._diagonals, ..._straight];
const _values = [0, 100, 320, 330, 500, 900, 20000];
const _epFlag = 1 << 17, _castleFlag = 1 << 18;
const _maxPly = 64;

int _from(int move) => move & 127;
int _to(int move) => (move >> 7) & 127;
int _promotion(int move) => (move >> 14) & 7;
int _square(BoardPos pos) => pos.row * 16 + pos.col;
int _encode(ChessMove move) =>
    _square(move.from) |
    (_square(move.to) << 7) |
    ((move.promotion == null ? 0 : move.promotion!.index + 1) << 14) |
    (move.isEnPassant ? _epFlag : 0) |
    (move.isCastleKingSide || move.isCastleQueenSide ? _castleFlag : 0);

// Independent, repeatable Zobrist keys for pieces, rights, turn and EP file.
final _keys = () {
  final random = Random(74219);
  return Int64List.fromList(
    List.generate(
      13 * 128 + 26,
      (_) => (random.nextInt(1 << 31) << 32) | random.nextInt(1 << 32),
    ),
  );
}();
int _pieceKey(int piece, int square) => _keys[(piece + 6) * 128 + square];
int _stateKey(int side, int rights, int ep) =>
    _keys[13 * 128 + rights] ^
    (side < 0 ? _keys[13 * 128 + 16] : 0) ^
    (ep < 0 ? 0 : _keys[13 * 128 + 17 + (ep & 7)]);

int _rights(String s) =>
    (s.contains('K') ? 1 : 0) |
    (s.contains('Q') ? 2 : 0) |
    (s.contains('k') ? 4 : 0) |
    (s.contains('q') ? 8 : 0);

int _historyKey(String key) {
  final fields = key.split('|');
  var hash = _stateKey(
    fields[1] == 'white' ? 1 : -1,
    _rights(fields[2]),
    fields[3] == '-' ? -1 : fields[3].codeUnitAt(0) - 97,
  );
  for (var i = 0; i < 64; i++) {
    final piece = 'kqrbnp.PNBRQK'.indexOf(fields[0][i]) - 6;
    if (piece != 0) hash ^= _pieceKey(piece, (i >> 3) * 16 + (i & 7));
  }
  return hash;
}

final _castleMasks = Int32List(128)
  ..fillRange(0, 128, 15)
  ..[0] = 7
  ..[4] = 3
  ..[7] = 11
  ..[112] = 13
  ..[116] = 12
  ..[119] = 14;

class _Position {
  final board = Int8List(128);
  final _kings = Int32List(3);
  final _prior = <int, int>{};
  final _hashes = Int64List(_maxPly);
  final _captures = Int8List(_maxPly);
  final _eps = Int32List(_maxPly);
  final _castles = Int32List(_maxPly);
  final _clocks = Int32List(_maxPly);
  int side, rights, ep, clock;
  int hash = 0, pieces = 0, ply = 0;

  _Position(ChessEngine engine)
    : side = engine.turn == PieceColor.white ? 1 : -1,
      rights = _rights(engine.castling.encode()),
      ep = engine.enPassantTarget == null
          ? -1
          : _square(engine.enPassantTarget!),
      clock = engine.halfMoveClock {
    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = engine.board[r][c];
        if (p == null) continue;
        final square = r * 16 + c;
        final color = p.color == PieceColor.white ? 1 : -1;
        final code = color * (p.type.index + 1);
        if (p.type == PieceType.king) _kings[1 + color] = square;
        board[square] = code;
        hash ^= _pieceKey(code, square);
        pieces++;
      }
    }
    hash ^= _stateKey(side, rights, _effectiveEp());
    if (clock > 0) {
      for (final entry in engine.positionCounts.entries) {
        _prior[_historyKey(entry.key)] = entry.value;
      }
      // The current position will enter the path at ply zero.
      _prior[hash] = (_prior[hash] ?? 1) - 1;
    }
  }

  int king(int color) => _kings[color + 1];
  bool checked(int color) => attacked(king(color), -color);

  int _effectiveEp() {
    if (ep < 0) return -1;
    final taken = ep + side * 16;
    for (final offset in const [-1, 1]) {
      final from = taken + offset;
      if (from & 0x88 != 0 || board[from] != side) continue;
      board[from] = board[taken] = 0;
      board[ep] = side;
      final legal = !checked(side);
      board[ep] = 0;
      board[taken] = -side;
      board[from] = side;
      if (legal) return ep;
    }
    return -1;
  }

  bool attacked(int square, int color) {
    final pawn = square + color * 16;
    if ((pawn - 1) & 0x88 == 0 && board[pawn - 1] == color) return true;
    if ((pawn + 1) & 0x88 == 0 && board[pawn + 1] == color) return true;
    for (final step in _knightSteps) {
      final s = square + step;
      if (s & 0x88 == 0 && board[s] == color * _knight) return true;
    }
    for (final step in _kingSteps) {
      for (var s = square + step; s & 0x88 == 0; s += step) {
        if (board[s] == 0) continue;
        final kind = board[s] * color;
        final diagonal = step.abs() == 15 || step.abs() == 17;
        if (kind == _queen ||
            kind == (diagonal ? _bishop : _rook) ||
            (kind == _king && s == square + step)) {
          return true;
        }
        break;
      }
    }
    return false;
  }

  // Count previous occurrences on this path and in the saved match.
  int repetitions() {
    if (clock < 4) return 0;
    var n = clock >= ply ? _prior[hash] ?? 0 : 0;
    for (var i = ply - 4; i >= 0 && i >= ply - clock; i -= 2) {
      if (_hashes[i] == hash) n++;
    }
    return n;
  }

  bool insufficient() {
    if (pieces > 4) return false;
    int? bishopColor;
    for (var s = 0; s < 120; s++) {
      if (s & 8 != 0 || board[s] == 0) continue;
      final kind = board[s].abs();
      if (kind == _king) continue;
      if (kind == _knight) return pieces == 3;
      if (kind != _bishop) return false;
      final color = ((s >> 4) + s) & 1;
      if (bishopColor != null && color != bishopColor) return false;
      bishopColor = color;
    }
    return true;
  }

  int victim(int m) => m & _epFlag != 0 ? _pawn : board[_to(m)].abs();

  void _addPawn(List<int> moves, int from, int to, bool tactical) {
    final move = from | (to << 7);
    if (to < 8 || to >= 112) {
      for (final kind in const [_queen, _knight, _rook, _bishop]) {
        moves.add(move | (kind << 14));
      }
    } else if (!tactical || board[to] != 0) {
      moves.add(move);
    }
  }

  // Pseudo-legal moves. The search checks king safety after making each move.
  void generate(List<int> moves, {bool tactical = false}) {
    moves.clear();
    for (var from = 0; from < 120; from++) {
      if (from & 8 != 0) continue;
      final kind = board[from] * side;
      if (kind <= 0) continue;
      if (kind == _pawn) {
        final next = from - side * 16;
        if (board[next] == 0) {
          _addPawn(moves, from, next, tactical);
          if (!tactical &&
              from >> 4 == (side == 1 ? 6 : 1) &&
              board[next - side * 16] == 0) {
            moves.add(from | ((next - side * 16) << 7));
          }
        }
        for (final step in const [-1, 1]) {
          final to = next + step;
          if (to & 0x88 != 0) continue;
          if (board[to] * side < 0) {
            _addPawn(moves, from, to, tactical);
          } else if (to == ep) {
            moves.add(from | (to << 7) | _epFlag);
          }
        }
        continue;
      }
      final steps = switch (kind) {
        _knight => _knightSteps,
        _bishop => _diagonals,
        _rook => _straight,
        _ => _kingSteps,
      };
      final slides = kind != _knight && kind != _king;
      for (final step in steps) {
        for (var to = from + step; to & 0x88 == 0; to += step) {
          final target = board[to] * side;
          if (target > 0) break;
          if (!tactical || target < 0) moves.add(from | (to << 7));
          if (!slides || target != 0) break;
        }
      }
      if (kind != _king ||
          tactical ||
          rights == 0 ||
          from != (side == 1 ? 116 : 4) ||
          checked(side)) {
        continue;
      }
      final flags = side == 1 ? rights : rights >> 2;
      if (flags & 1 != 0 &&
          board[from + 3] == side * _rook &&
          board[from + 1] == 0 &&
          board[from + 2] == 0 &&
          !attacked(from + 1, -side)) {
        moves.add(from | ((from + 2) << 7) | _castleFlag);
      }
      if (flags & 2 != 0 &&
          board[from - 4] == side * _rook &&
          board[from - 1] == 0 &&
          board[from - 2] == 0 &&
          board[from - 3] == 0 &&
          !attacked(from - 1, -side)) {
        moves.add(from | ((from - 2) << 7) | _castleFlag);
      }
    }
  }

  void make(int move) {
    final from = _from(move), to = _to(move), piece = board[from];
    final capture = move & _epFlag == 0 ? to : to + 16 * side;
    final taken = board[capture];
    _hashes[ply] = hash;
    _captures[ply] = taken;
    _eps[ply] = ep;
    _castles[ply] = rights;
    _clocks[ply++] = clock;
    hash ^= _stateKey(side, rights, _effectiveEp()) ^ _pieceKey(piece, from);
    if (taken != 0) {
      pieces--;
      hash ^= _pieceKey(taken, capture);
      board[capture] = 0;
    }
    board[from] = 0;
    final promoted = _promotion(move);
    board[to] = promoted == 0 ? piece : side * promoted;
    hash ^= _pieceKey(board[to], to);
    if (piece.abs() == _king) _kings[1 + side] = to;
    if (move & _castleFlag != 0) {
      final a = to > from ? to + 1 : to - 2, b = (from + to) >> 1;
      board[a] = 0;
      board[b] = side * _rook;
      hash ^= _pieceKey(board[b], a) ^ _pieceKey(board[b], b);
    }
    rights &= _castleMasks[from] & _castleMasks[to];
    ep = piece.abs() == _pawn && (to - from).abs() == 32
        ? (from + to) >> 1
        : -1;
    clock = taken != 0 || piece.abs() == _pawn ? 0 : clock + 1;
    side = -side;
    hash ^= _stateKey(side, rights, _effectiveEp());
  }

  void unmake(int move) {
    side = -side;
    final from = _from(move), to = _to(move);
    final capture = move & _epFlag == 0 ? to : to + 16 * side;
    board[from] = _promotion(move) == 0 ? board[to] : side;
    if (board[from].abs() == _king) _kings[1 + side] = from;
    board[to] = 0;
    board[capture] = _captures[--ply];
    if (board[capture] != 0) pieces++;
    if (move & _castleFlag != 0) {
      board[to > from ? to + 1 : to - 2] = side * _rook;
      board[(from + to) >> 1] = 0;
    }
    hash = _hashes[ply];
    rights = _castles[ply];
    ep = _eps[ply];
    clock = _clocks[ply];
  }
}
