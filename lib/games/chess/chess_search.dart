part of 'chess_bot.dart';

const _mate = 30000, _infinity = 32000;
const _exact = 0, _upper = 1, _lower = 2;

// 524288 slots x 16 bytes = 8 MiB. No object allocation per stored position.
class _Table {
  static const slots = 1 << 19;
  final keys = Int64List(slots);
  final info = Int32List(slots);
  final scores = Int32List(slots);

  void store(int key, int depth, int score, int bound, int move, int ply) {
    final i = key & (slots - 1);
    if (keys[i] == key && (info[i] >> 21) > depth) return;
    keys[i] = key;
    info[i] = (depth << 21) | (bound << 19) | move;
    // Mate distances are stored relative to this position.
    scores[i] = score.abs() > _mate - _maxPly
        ? score + score.sign * ply
        : score;
  }
}

class _TimeUp implements Exception {
  const _TimeUp();
}

class _Search {
  _Search(this.p, this.table, this.budget, this.depthLimit);
  final _Position p;
  final _Table? table;
  final Duration budget;
  final int depthLimit;
  bool get expert => table != null;
  final _eval = _Evaluation();
  final _clock = Stopwatch();
  final _moves = List.generate(_maxPly, (_) => <int>[]);
  final _order = List.generate(_maxPly, (_) => Int32List(256));
  final _killers = Int32List(2 * _maxPly);
  final _history = Int32List(2 * 16384);
  int nodes = 0, depthReached = 0, _rootMove = 0;
  late int _deadline;

  int find(List<ChessMove> legal) {
    var chosen = _encode(legal.first);
    _clock.start();
    _deadline = budget.inMicroseconds;
    // Previous game positions and previous hints can have a different
    // repetition history. Share storage, not bounds, between requests.
    table?.info.fillRange(0, _Table.slots, 0);
    try {
      for (var depth = 1; depth <= depthLimit; depth++) {
        _rootMove = chosen;
        final score = _search(depth, -_infinity, _infinity, expert ? 8 : 2);
        chosen = _rootMove;
        depthReached = depth;
        if (score.abs() > _mate - _maxPly ||
            _clock.elapsedMicroseconds * 2 >= _deadline) {
          break;
        }
      }
    } on _TimeUp {
      // The search position is private and discarded. Never use a partial result.
    }
    return chosen;
  }

  int _historyIndex(int m) => (p.side == 1 ? 0 : 16384) + (m & 16383);

  int _priority(int m, int preferred) {
    if (m == preferred) return 2000000;
    final victim = p.victim(m), promotion = _promotion(m);
    if (victim != 0 || promotion != 0) {
      return 1000000 +
          16 * (_values[victim] + _values[promotion]) -
          _values[p.board[_from(m)].abs()];
    }
    if (m == _killers[p.ply * 2]) return 800000;
    if (m == _killers[p.ply * 2 + 1]) return 700000;
    return _history[_historyIndex(m)] + (m & _castleFlag == 0 ? 0 : 60);
  }

  bool _hasLegalMove(List<int> moves) {
    p.generate(moves);
    for (final m in moves) {
      p.make(m);
      final legal = !p.checked(-p.side);
      p.unmake(m);
      if (legal) return true;
    }
    return false;
  }

  int _search(int depth, int alpha, int beta, int qLeft) {
    final ply = p.ply;
    if ((nodes++ & 127) == 0 && _clock.elapsedMicroseconds >= _deadline) {
      throw const _TimeUp();
    }
    if (ply >= _maxPly - 1) return _eval.score(p, expert);
    final check = p.checked(p.side);
    final moves = _moves[ply];
    final repetitions = p.repetitions();
    if (ply != 0 && (p.clock >= 100 || repetitions >= 2 || p.insufficient())) {
      return check && !_hasLegalMove(moves) ? -_mate + ply : 0;
    }
    final quiescent = depth <= 0;
    final capturesOnly = quiescent && !check;
    final originalAlpha = alpha;
    var best = -_infinity, bestMove = 0;
    var preferred = ply == 0 ? _rootMove : 0;
    final cache = table;
    final key = p.hash ^ (p.clock * 0x5bd1e995);
    final useCache = cache != null && !quiescent && repetitions == 0;
    if (useCache && ply > 0) {
      final index = key & (_Table.slots - 1);
      final info = cache.info[index];
      if (info != 0 && cache.keys[index] == key) {
        preferred = info & 0x7ffff;
        if ((info >> 21) >= depth) {
          var value = cache.scores[index];
          if (value.abs() > _mate - _maxPly) value -= value.sign * ply;
          final bound = (info >> 19) & 3;
          if (bound == _exact ||
              (bound == _lower && value >= beta) ||
              (bound == _upper && value <= alpha)) {
            return value;
          }
        }
      }
    }
    if (capturesOnly) {
      best = _eval.score(p, expert);
      if (best >= beta || qLeft <= 0) {
        return _hasLegalMove(moves) ? best : 0;
      }
      if (best > alpha) alpha = best;
    }

    p.generate(moves, tactical: capturesOnly);
    final order = _order[ply];
    for (var i = 0; i < moves.length; i++) {
      order[i] = _priority(moves[i], preferred);
    }
    var played = 0;
    for (var i = 0; i < moves.length; i++) {
      // Select the next best move only if the previous one didn't cut off.
      var next = i;
      for (var j = i + 1; j < moves.length; j++) {
        if (order[j] > order[next]) next = j;
      }
      final m = moves[next];
      moves[next] = moves[i];
      order[next] = order[i];
      final quiet = p.victim(m) == 0 && _promotion(m) == 0;
      p.make(m);
      if (p.checked(-p.side)) {
        p.unmake(m);
        continue;
      }
      played++;
      final newDepth = depth - 1;
      final q = quiescent ? qLeft - 1 : qLeft;
      int score;
      if (expert && played > 1 && !quiescent) {
        // Reduce late quiet moves, then re-search any promising line at full
        // depth and with a full window before accepting it.
        final reduce =
            depth >= 3 &&
            played > 4 &&
            quiet &&
            !check &&
            !p.checked(p.side) &&
            m & _castleFlag == 0;
        score = -_search(newDepth - (reduce ? 1 : 0), -alpha - 1, -alpha, q);
        if (reduce && score > alpha) {
          score = -_search(newDepth, -alpha - 1, -alpha, q);
        }
        if (score > alpha && score < beta) {
          score = -_search(newDepth, -beta, -alpha, q);
        }
      } else {
        score = -_search(newDepth, -beta, -alpha, q);
      }
      p.unmake(m);
      if (score > best) {
        best = score;
        bestMove = m;
        if (ply == 0) _rootMove = m;
      }
      if (score > alpha) alpha = score;
      if (alpha >= beta) {
        if (quiet && !quiescent) {
          final k = ply * 2;
          if (_killers[k] != m) {
            _killers[k + 1] = _killers[k];
            _killers[k] = m;
          }
          final h = _historyIndex(m);
          _history[h] = min(_history[h] + depth * depth, 600000);
        }
        break;
      }
    }
    if (played == 0) {
      if (check) return -_mate + ply;
      if (!capturesOnly || !_hasLegalMove(moves)) return 0;
    }
    if (useCache) {
      final bound = best >= beta
          ? _lower
          : best <= originalAlpha
          ? _upper
          : _exact;
      cache.store(key, depth, best, bound, bestMove, ply);
    }
    return best;
  }
}
