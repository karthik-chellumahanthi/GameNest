part of 'chess_bot.dart';

int _distance(int a, int b) =>
    max(((a & 7) - (b & 7)).abs(), ((a >> 4) - (b >> 4)).abs());
int _centerDistance(int square) =>
    ((square & 7) * 2 - 7).abs() + ((square >> 4) * 2 - 7).abs();

// Reuse scratch arrays within a single search. Scores are in hundredths of a pawn.
class _Evaluation {
  final files = Int32List(20);
  final pawns = Int32List(20);
  final attacks = Int32List(256);
  final cheapest = Int32List(256);

  int score(_Position p, bool expert) {
    final board = p.board;
    files.fillRange(0, 20, 0);
    pawns.fillRange(0, 20, 0);
    if (expert) {
      attacks.fillRange(0, 256, 0);
      cheapest.fillRange(0, 256, 30000);
    }
    var material = 0, phase = 0, bishops = 0, pawnCount = 0;
    var whitePieces = 0, blackPieces = 0;
    for (var s = 0; s < 120; s++) {
      final piece = board[s];
      if (piece == 0 || piece.abs() == _king) continue;
      final kind = piece.abs(), color = piece.sign;
      final file = (s & 7) + 1 + (color == 1 ? 0 : 10);
      final rank = color == 1 ? s >> 4 : 7 - (s >> 4);
      if (color > 0) {
        whitePieces++;
      } else {
        blackPieces++;
      }
      material +=
          color *
          (_values[kind] +
              ChessBot._pstScore(PieceType.values[kind - 1], rank, s & 7));
      if (kind == _pawn) {
        pawnCount++;
        files[file]++;
        pawns[file] |= 1 << (7 - rank);
      } else {
        phase += kind == _queen
            ? 4
            : kind == _rook
            ? 2
            : 1;
        if (kind == _bishop) bishops += color > 0 ? 1 : 16;
      }
    }
    if (pawnCount == 0 && (whitePieces == 0 || blackPieces == 0)) {
      // In a bare-king ending drive the defender to the edge, bring our
      // king closer, and cut off the remaining escape squares.
      final winning = whitePieces == 0 ? -1 : 1;
      final weak = p.king(-winning), strong = p.king(winning);
      var escapes = 0;
      for (final step in _kingSteps) {
        final to = weak + step;
        if (to & 0x88 == 0 && !p.attacked(to, winning)) escapes++;
      }
      return p.side *
          (material +
              winning *
                  (18 * _centerDistance(weak) -
                      24 * _distance(strong, weak) -
                      14 * escapes));
    }
    var total = material;
    if (bishops & 15 >= 2) total += 32;
    if (bishops >> 4 >= 2) total -= 32;
    final end = 24 - min(24, phase);
    for (var s = 0; s < 120; s++) {
      final piece = board[s];
      if (piece == 0) continue;
      final kind = piece.abs(), color = piece.sign;
      final file = (s & 7) + 1;
      final us = color > 0 ? file : file + 10;
      final them = color > 0 ? file + 10 : file;
      final row = color > 0 ? s >> 4 : 7 - (s >> 4);
      var bonus = 0;
      if (kind == _king) {
        var safety = ChessBot._pstScore(PieceType.king, row, s & 7);
        if (expert) {
          for (var df = -1; df <= 1; df++) {
            final shield = s - 16 * color + df;
            if (shield & 0x88 == 0 && board[shield] == color) safety += 12;
          }
        }
        bonus +=
            (safety * (24 - end) + (42 - 6 * _centerDistance(s)) * end) ~/ 24;
      } else if (kind == _pawn) {
        if (files[us] > 1) bonus -= 11;
        if (files[us - 1] + files[us + 1] == 0) bonus -= 12;
        final enemies = pawns[them - 1] | pawns[them] | pawns[them + 1];
        if (enemies & ((1 << row) - 1) == 0) {
          bonus += const [0, 95, 58, 32, 17, 10, 5, 0][row] * (24 + end) ~/ 24;
          if (end >= 16) {
            final goal = (s & 7) + (color == 1 ? 0 : 112);
            bonus +=
                6 *
                (_distance(goal, p.king(-color)) -
                    _distance(goal, p.king(color)));
            if (phase == 0 &&
                _distance(goal, p.king(-color)) >
                    min(5, row) - (p.side == color ? 1 : 0)) {
              bonus += 140;
            }
          }
        }
        if (expert && row > 0 && row < 7) {
          final behind = s + 16 * color;
          if ((file > 1 && board[behind - 1] == color) ||
              (file < 8 && board[behind + 1] == color)) {
            bonus += 9;
          }
        }
      } else if (kind == _rook && files[us] == 0) {
        bonus += files[them] == 0 ? 25 : 12;
      }
      if (expert) {
        final steps = switch (kind) {
          _pawn => color == 1 ? const [-17, -15] : const [15, 17],
          _knight => _knightSteps,
          _bishop => _diagonals,
          _rook => _straight,
          _ => _kingSteps,
        };
        final base = color == 1 ? 0 : 128;
        final slides = kind >= _bishop && kind <= _queen;
        var mobility = 0;
        for (final step in steps) {
          for (var t = s + step; t & 0x88 == 0; t += step) {
            attacks[base + t]++;
            cheapest[base + t] = min(cheapest[base + t], _values[kind]);
            if (board[t] * color <= 0) mobility++;
            if (!slides || board[t] != 0) break;
          }
        }
        bonus += mobility * const [0, 0, 4, 4, 2, 1, 0][kind];
      }
      total += color * bonus;
    }
    if (expert) {
      for (var s = 0; s < 120; s++) {
        final piece = board[s];
        if (piece == 0) continue;
        final own = piece > 0 ? 0 : 128, other = 128 - own;
        if (piece.abs() == _king) {
          var pressure = 0;
          for (final step in _kingSteps) {
            final t = s + step;
            if (t & 0x88 == 0) pressure += attacks[other + t];
          }
          total -=
              piece.sign * min(180, pressure * pressure * (24 - end) ~/ 16);
        } else if (attacks[other + s] != 0) {
          final value = _values[piece.abs()];
          final exposed = attacks[own + s] == 0
              ? value
              : max(0, value - cheapest[other + s]);
          total -= piece.sign * (exposed ~/ (piece.sign == p.side ? 14 : 7));
        }
      }
    }
    return total * p.side;
  }
}
