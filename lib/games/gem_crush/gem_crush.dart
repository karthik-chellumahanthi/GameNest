import 'dart:collection';
import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const gemCrushSpec = GameSpec(
  'gem_crush',
  'Gem Crush',
  '💎',
  'Swap adjacent gems to match 3 or more, craft power gems, and trigger cascades.',
  {
    'Mode': ['30 Moves', 'Endless'],
  },
  GemCrush.new,
);

enum _GemKind { normal, rowBlaster, colBlaster, prism }

enum _CrushPhase { idle, dropping }

class _Gem {
  _Gem(this.color, {this.kind = _GemKind.normal, this.dropRows = 0});

  int color; // 0..5 for normal/blaster, 6 for prism
  _GemKind kind;
  double dropRows;
}

class _Burst {
  _Burst(this.cell, this.color);

  final int cell;
  final Color color;
  double life = 0.22;
}

class GemCrush extends Session with SavedRound {
  @override
  bool get savesProgress => mode == 'Endless';

  @override
  RoundData snapshot() => {
    'grid': [for (final gem in _grid) [gem!.color, gem.kind.index, gem.dropRows]],
    'dropping': _phase == _CrushPhase.dropping,
    if (_phase == _CrushPhase.dropping) 'timer': _phaseTimer,
    if (_hintPair != null) 'hintTime': _hintTimer,
    'score': _score, 'moves': _movesUsed, 'cascade': _cascade, 'best': _bestCascade,
    'target': _lastSwapTarget,
  };

  @override
  void restoreSnapshot(RoundData data) {
    final grid = data['grid'] as List;
    requireSave(grid.length == _grid.length);
    for (int i = 0; i < grid.length; i++) {
      final g = grid[i] as List;
      final color = savedInt(g[0], max: _prismColor);
      final kind = _GemKind.values[g[1] as int];
      requireSave((color == _prismColor) == (kind == _GemKind.prism));
      _grid[i] = _Gem(color, kind: kind, dropRows: savedTime(g[2]));
    }
    _phase = data['dropping'] as bool ? _CrushPhase.dropping : _CrushPhase.idle;
    _phaseTimer = _phase == _CrushPhase.dropping ? savedTime(data['timer']) : 0;
    _score = savedInt(data['score']);
    _movesUsed = savedInt(data['moves']);
    _cascade = savedInt(data['cascade']);
    _bestCascade = savedInt(data['best']);
    _lastSwapTarget = data['target'] == null ? null : savedInt(data['target'], max: 63);
    if (_phase == _CrushPhase.idle && data['hintTime'] != null) {
      _hintTimer = savedTime(data['hintTime']);
      if (_hintTimer > 0) _hintPair = _findFirstValidMove();
    }
  }

  GemCrush(super.options, super.prefs) : super(id: 'gem_crush') {
    _resetState();
  }

  static const int _n = 8;
  static const int _colorCount = 6;
  static const int _prismColor = 6;

  static const List<Color> _colors = [
    Color(0xFFEF476F), // 0 ruby
    Color(0xFF3A86FF), // 1 sapphire
    Color(0xFF06D6A0), // 2 emerald
    Color(0xFFFFBE0B), // 3 amber
    Color(0xFF9B5DE5), // 4 amethyst
    Color(0xFFFB5607), // 5 topaz
    Color(0xFFFFFFFF), // 6 prism
  ];

  final List<_Gem?> _grid = List.filled(_n * _n, null);
  final List<_Burst> _bursts = [];

  _CrushPhase _phase = _CrushPhase.idle;
  double _phaseTimer = 0.0;

  int _score = 0;
  int _movesLeft = 30;
  int _movesUsed = 0;
  int _cascade = 0;
  int _bestCascade = 0;

  int? _selectedCell;
  int? _dragOriginCell;
  (int, int)? _hintPair;
  double _hintTimer = 0.0;
  int? _lastSwapTarget;

  bool get _isThirtyMoves => mode == '30 Moves';

  @override
  int get columns => _n;

  @override
  bool get continuous =>
      !finished && (_phase != _CrushPhase.idle || _bursts.isNotEmpty || _hintTimer > 0);

  @override
  String get status {
    if (_isThirtyMoves) {
      return '$_movesLeft moves left · Score $_score';
    }
    return 'Score $_score · Moves $_movesUsed';
  }

  @override
  String get detail {
    final peak = max(best, _score);
    final cascadeNote = _bestCascade >= 2 ? ' · Max Chain ×$_bestCascade' : '';
    return 'Best $peak$cascadeNote';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        ('Hint', showHint),
        ('Restart', replay),
      ];

  int get score => _score;
  int get movesLeft => _movesLeft;

  /// Returns cell `(color, kindName)` snapshot for testing.
  List<(int, String)> get boardSnapshot => _grid
      .map((g) => g == null ? (-1, 'empty') : (g.color, g.kind.name))
      .toList(growable: false);

  /// Loads a deterministic 64-element list of color indices (`0..5`) for tests.
  void loadTestBoard(List<int> colors) {
    assert(colors.length == _n * _n);
    for (int i = 0; i < _n * _n; i++) {
      _grid[i] = _Gem(colors[i]);
    }
    _phase = _CrushPhase.idle;
    _bursts.clear();
    _selectedCell = null;
    _hintPair = null;
    result = '';
  }

  void _resetState() {
    _score = 0;
    _movesLeft = 30;
    _movesUsed = 0;
    _cascade = 0;
    _bestCascade = 0;
    _selectedCell = null;
    _dragOriginCell = null;
    _hintPair = null;
    _hintTimer = 0.0;
    _lastSwapTarget = null;
    _phase = _CrushPhase.idle;
    _phaseTimer = 0.0;
    _bursts.clear();
    result = '';
    _fillInitialBoard();
  }

  @override
  void replay() => _resetState();

  void _fillInitialBoard() {
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        final forbidden = <int>{};
        if (c >= 2) {
          final c1 = _grid[r * _n + c - 1]!.color;
          final c2 = _grid[r * _n + c - 2]!.color;
          if (c1 == c2) forbidden.add(c1);
        }
        if (r >= 2) {
          final c1 = _grid[(r - 1) * _n + c]!.color;
          final c2 = _grid[(r - 2) * _n + c]!.color;
          if (c1 == c2) forbidden.add(c1);
        }
        final choices = [
          for (int k = 0; k < _colorCount; k++)
            if (!forbidden.contains(k)) k,
        ];
        _grid[r * _n + c] = _Gem(choices[random.nextInt(choices.length)]);
      }
    }
    _ensurePlayableMove();
  }

  @override
  bool get canOfferHint => !finished && _phase == _CrushPhase.idle && _findFirstValidMove() != null;

  void showHint() {
    if (finished || _phase != _CrushPhase.idle) return;
    final found = _findFirstValidMove();
    if (found != null) {
      _hintPair = found;
      _hintTimer = 2.0;
    }
  }

  (int, int)? _findFirstValidMove() {
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        final a = r * _n + c;
        if (c + 1 < _n) {
          final b = a + 1;
          if (_wouldBeValidSwap(a, b)) return (a, b);
        }
        if (r + 1 < _n) {
          final b = a + _n;
          if (_wouldBeValidSwap(a, b)) return (a, b);
        }
      }
    }
    return null;
  }

  bool _wouldBeValidSwap(int a, int b) {
    final ga = _grid[a];
    final gb = _grid[b];
    if (ga == null || gb == null) return false;
    if (ga.kind == _GemKind.prism || gb.kind == _GemKind.prism) return true;
    if ((ga.kind == _GemKind.rowBlaster || ga.kind == _GemKind.colBlaster) &&
        (gb.kind == _GemKind.rowBlaster || gb.kind == _GemKind.colBlaster)) {
      return true;
    }
    if (ga.color == gb.color) return false;
    _grid[a] = gb;
    _grid[b] = ga;
    final hasMatch = _findRunMatches().isNotEmpty;
    _grid[a] = ga;
    _grid[b] = gb;
    return hasMatch;
  }

  void _ensurePlayableMove() {
    if (_findFirstValidMove() != null) return;
    // Reshuffle until no initial matches AND at least one valid swap exists.
    for (int attempt = 0; attempt < 40; attempt++) {
      _fillFreshNoMatches();
      if (_findFirstValidMove() != null) return;
    }
  }

  void _fillFreshNoMatches() {
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        final idx = r * _n + c;
        final existing = _grid[idx];
        if (existing != null && existing.kind != _GemKind.normal) continue;
        final forbidden = <int>{};
        if (c >= 2 &&
            _grid[r * _n + c - 1] != null &&
            _grid[r * _n + c - 2] != null) {
          final c1 = _grid[r * _n + c - 1]!.color;
          final c2 = _grid[r * _n + c - 2]!.color;
          if (c1 == c2 && c1 < _colorCount) forbidden.add(c1);
        }
        if (r >= 2 &&
            _grid[(r - 1) * _n + c] != null &&
            _grid[(r - 2) * _n + c] != null) {
          final c1 = _grid[(r - 1) * _n + c]!.color;
          final c2 = _grid[(r - 2) * _n + c]!.color;
          if (c1 == c2 && c1 < _colorCount) forbidden.add(c1);
        }
        final choices = [
          for (int k = 0; k < _colorCount; k++)
            if (!forbidden.contains(k)) k,
        ];
        _grid[idx] = _Gem(choices[random.nextInt(choices.length)]);
      }
    }
  }

  /// Finds all horizontal & vertical runs >= 3.
  List<(List<int> cells, bool horizontal)> _findRunMatches() {
    final runs = <(List<int>, bool)>[];
    for (int r = 0; r < _n; r++) {
      int c = 0;
      while (c < _n) {
        final gem = _grid[r * _n + c];
        if (gem == null || gem.color >= _colorCount) {
          c++;
          continue;
        }
        int end = c + 1;
        while (end < _n &&
            _grid[r * _n + end] != null &&
            _grid[r * _n + end]!.color == gem.color) {
          end++;
        }
        if (end - c >= 3) {
          runs.add(([for (int k = c; k < end; k++) r * _n + k], true));
        }
        c = end;
      }
    }
    for (int c = 0; c < _n; c++) {
      int r = 0;
      while (r < _n) {
        final gem = _grid[r * _n + c];
        if (gem == null || gem.color >= _colorCount) {
          r++;
          continue;
        }
        int end = r + 1;
        while (end < _n &&
            _grid[end * _n + c] != null &&
            _grid[end * _n + c]!.color == gem.color) {
          end++;
        }
        if (end - r >= 3) {
          runs.add(([for (int k = r; k < end; k++) k * _n + c], false));
        }
        r = end;
      }
    }
    return runs;
  }

  /// Attempts to swap adjacent cells [a] and [b]. Returns true if swap was valid.
  bool swapCells(int a, int b, {bool instant = false}) {
    if (finished || _phase != _CrushPhase.idle) return false;
    if (a < 0 || a >= _n * _n || b < 0 || b >= _n * _n) return false;
    if (distance(a, b) != 1) return false;
    final ga = _grid[a];
    final gb = _grid[b];
    if (ga == null || gb == null) return false;

    _hintPair = null;
    _hintTimer = 0.0;
    _selectedCell = null;

    // Perform swap
    _grid[a] = gb;
    _grid[b] = ga;

    final isPrismSwap = ga.kind == _GemKind.prism || gb.kind == _GemKind.prism;
    final isDoubleBlaster =
        (ga.kind == _GemKind.rowBlaster || ga.kind == _GemKind.colBlaster) &&
            (gb.kind == _GemKind.rowBlaster || gb.kind == _GemKind.colBlaster);

    final runs = _findRunMatches();
    if (!isPrismSwap && !isDoubleBlaster && runs.isEmpty) {
      // Revert invalid swap
      _grid[a] = ga;
      _grid[b] = gb;
      return false;
    }

    _movesUsed += 1;
    if (_isThirtyMoves) {
      _movesLeft = max(0, _movesLeft - 1);
    }
    _cascade = 0;
    _lastSwapTarget = b;

    if (isPrismSwap) {
      final toClear = <int>{a, b};
      if (ga.kind == _GemKind.prism && gb.kind == _GemKind.prism) {
        for (int i = 0; i < _n * _n; i++) {
          toClear.add(i);
        }
      } else {
        final targetColor = ga.kind == _GemKind.prism ? gb.color : ga.color;
        for (int i = 0; i < _n * _n; i++) {
          if (_grid[i]?.color == targetColor) {
            toClear.add(i);
          }
        }
      }
      _clearSetAndAdvance(toClear, const {}, instant: instant);
      return true;
    }

    if (isDoubleBlaster) {
      final br = b ~/ _n;
      final bc = b % _n;
      final toClear = <int>{a, b};
      for (int k = 0; k < _n; k++) {
        toClear.add(br * _n + k);
        toClear.add(k * _n + bc);
      }
      _clearSetAndAdvance(toClear, const {}, instant: instant);
      return true;
    }

    _resolveRuns(runs, instant: instant);
    if (instant) {
      while (!finished && _phase != _CrushPhase.idle) {
        tick(0.25);
      }
    }
    return true;
  }

  void _resolveRuns(
    List<(List<int>, bool)> runs, {
    bool instant = false,
  }) {
    final hRuns = runs.where((r) => r.$2).toList();
    final vRuns = runs.where((r) => !r.$2).toList();

    final toClear = <int>{};
    final spawns = <int, _Gem>{};

    // Detect L/T intersections -> spawn prism
    final hCellsByColor = <int, Set<int>>{};
    for (final (cells, _) in hRuns) {
      final color = _grid[cells.first]!.color;
      hCellsByColor.putIfAbsent(color, () => <int>{}).addAll(cells);
      toClear.addAll(cells);
    }
    for (final (cells, _) in vRuns) {
      final color = _grid[cells.first]!.color;
      toClear.addAll(cells);
      final hSet = hCellsByColor[color];
      if (hSet != null) {
        for (final cell in cells) {
          if (hSet.contains(cell)) {
            spawns[cell] = _Gem(_prismColor, kind: _GemKind.prism);
            break;
          }
        }
      }
    }

    // 5+ in a row -> Prism; 4 in a row -> Blaster
    for (final (cells, horizontal) in runs) {
      final color = _grid[cells.first]!.color;
      if (cells.length >= 5) {
        final anchor =
            (_lastSwapTarget != null && cells.contains(_lastSwapTarget))
                ? _lastSwapTarget!
                : cells[cells.length ~/ 2];
        spawns[anchor] = _Gem(_prismColor, kind: _GemKind.prism);
      } else if (cells.length == 4) {
        final anchor =
            (_lastSwapTarget != null && cells.contains(_lastSwapTarget))
                ? _lastSwapTarget!
                : cells[1];
        spawns.putIfAbsent(
          anchor,
          () => _Gem(
            color,
            kind: horizontal ? _GemKind.rowBlaster : _GemKind.colBlaster,
          ),
        );
      }
    }

    _lastSwapTarget = null;
    _clearSetAndAdvance(toClear, spawns, instant: instant);
  }

  void _clearSetAndAdvance(
    Set<int> initialClear,
    Map<int, _Gem> spawns, {
    bool instant = false,
  }) {
    final finalClear = <int>{};
    final queue = Queue<int>()..addAll(initialClear);

    while (queue.isNotEmpty) {
      final idx = queue.removeFirst();
      if (!finalClear.add(idx)) continue;
      final gem = _grid[idx];
      if (gem == null) continue;
      final r = idx ~/ _n;
      final c = idx % _n;
      if (gem.kind == _GemKind.rowBlaster) {
        for (int k = 0; k < _n; k++) {
          queue.add(r * _n + k);
        }
      } else if (gem.kind == _GemKind.colBlaster) {
        for (int k = 0; k < _n; k++) {
          queue.add(k * _n + c);
        }
      } else if (gem.kind == _GemKind.prism && !initialClear.contains(idx)) {
        // Chain-detonated prism clears a random active color.
        final pick = random.nextInt(_colorCount);
        for (int k = 0; k < _n * _n; k++) {
          if (_grid[k]?.color == pick) queue.add(k);
        }
      }
    }

    _cascade += 1;
    _bestCascade = max(_bestCascade, _cascade);

    final gained = finalClear.length * 25 * _cascade + spawns.length * 50;
    _score += gained;
    record(_score);

    for (final idx in finalClear) {
      final g = _grid[idx];
      if (g != null && !instant) {
        _bursts.add(_Burst(idx, _colors[g.color.clamp(0, _colors.length - 1)]));
      }
      if (spawns.containsKey(idx)) {
        _grid[idx] = spawns[idx];
      } else {
        _grid[idx] = null;
      }
    }

    _applyGravity();
    if (instant) {
      for (final g in _grid) {
        if (g != null) g.dropRows = 0;
      }
      _finishDropCycle(instant: true);
    } else {
      _phase = _CrushPhase.dropping;
      _phaseTimer = 0.16;
    }
  }

  void _applyGravity() {
    for (int c = 0; c < _n; c++) {
      int writeRow = _n - 1;
      for (int r = _n - 1; r >= 0; r--) {
        final gem = _grid[r * _n + c];
        if (gem != null) {
          final dist = writeRow - r;
          _grid[writeRow * _n + c] = gem;
          if (dist > 0) {
            _grid[r * _n + c] = null;
            gem.dropRows = dist.toDouble();
          }
          writeRow--;
        }
      }
      int spawnStep = 1;
      for (int r = writeRow; r >= 0; r--) {
        _grid[r * _n + c] = _Gem(
          random.nextInt(_colorCount),
          dropRows: (writeRow + 1).toDouble() + spawnStep * 0.25,
        );
        spawnStep++;
      }
    }
  }

  void _finishDropCycle({bool instant = false}) {
    for (final g in _grid) {
      if (g != null) g.dropRows = 0;
    }
    final nextRuns = _findRunMatches();
    if (nextRuns.isNotEmpty) {
      _resolveRuns(nextRuns, instant: instant);
      return;
    }
    _phase = _CrushPhase.idle;
    _ensurePlayableMove();
    if (_isThirtyMoves && _movesLeft <= 0) {
      result = '30 moves finished';
      record(_score);
    }
  }

  @override
  void tick(double dt) {
    if (finished) return;
    if (_hintTimer > 0) {
      _hintTimer = max(0.0, _hintTimer - dt);
      if (_hintTimer == 0) _hintPair = null;
    }
    for (int i = _bursts.length - 1; i >= 0; i--) {
      _bursts[i].life -= dt;
      if (_bursts[i].life <= 0) {
        _bursts.removeAt(i);
      }
    }
    if (_phase == _CrushPhase.dropping) {
      _phaseTimer -= dt;
      final t = (_phaseTimer / 0.16).clamp(0.0, 1.0);
      for (final g in _grid) {
        if (g != null && g.dropRows > 0) {
          g.dropRows = g.dropRows * (0.4 + 0.6 * t);
        }
      }
      if (_phaseTimer <= 0) {
        _finishDropCycle();
      }
    }
  }

  @override
  void down(Offset p) {
    if (finished || _phase != _CrushPhase.idle) return;
    final c = cell(p);
    _dragOriginCell = c;
  }

  @override
  void drag(Offset p) {
    if (finished || _phase != _CrushPhase.idle || _dragOriginCell == null) {
      return;
    }
    final target = cell(p);
    if (target != _dragOriginCell && distance(_dragOriginCell!, target) == 1) {
      final a = _dragOriginCell!;
      _dragOriginCell = null;
      swapCells(a, target);
    }
  }

  @override
  void up(Offset p, Offset d) {
    if (finished || _phase != _CrushPhase.idle) return;
    final origin = _dragOriginCell;
    _dragOriginCell = null;
    if (origin == null) return;

    final dir = swipe(d);
    if (dir != null) {
      final nr = origin ~/ _n + dir.$2;
      final nc = origin % _n + dir.$1;
      if (nr >= 0 && nr < _n && nc >= 0 && nc < _n) {
        swapCells(origin, nr * _n + nc);
      }
      return;
    }

    // Tap logic
    final tapped = cell(p);
    if (_selectedCell == null) {
      _selectedCell = tapped;
    } else if (_selectedCell == tapped) {
      _selectedCell = null;
    } else if (distance(_selectedCell!, tapped) == 1) {
      final prev = _selectedCell!;
      _selectedCell = null;
      swapCells(prev, tapped);
    } else {
      _selectedCell = tapped;
    }
  }

  @override
  void cancel() {
    _dragOriginCell = null;
  }

  @override
  void draw(Canvas c, Size s) {
    final bg = Paint()..color = const Color(0xFF141829);
    c.drawRect(Offset.zero & s, bg);

    // Draw subtle checkerboard tiles
    for (int i = 0; i < _n * _n; i++) {
      final r = i ~/ _n;
      final col = i % _n;
      final rect = tile(i, s).deflate(s.width * 0.003);
      final even = (r + col).isEven;
      c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.width * 0.14)),
        Paint()
          ..color = even ? const Color(0xFF1E243B) : const Color(0xFF191E33),
      );
    }

    // Hint glow
    if (_hintPair != null) {
      final (a, b) = _hintPair!;
      final glowPaint = Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * 0.009;
      for (final idx in [a, b]) {
        final rect = tile(idx, s).deflate(s.width * 0.005);
        c.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(rect.width * 0.16)),
          glowPaint,
        );
      }
    }

    // Selection ring
    if (_selectedCell != null) {
      final rect = tile(_selectedCell!, s).deflate(s.width * 0.004);
      c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.width * 0.16)),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * 0.009,
      );
    }

    // Draw gems
    final cellH = s.height / _n;
    for (int i = 0; i < _n * _n; i++) {
      final gem = _grid[i];
      if (gem == null) continue;
      final baseRect = tile(i, s);
      final rect = baseRect
          .shift(Offset(0, -gem.dropRows * cellH))
          .deflate(baseRect.width * 0.13);
      _drawGem(c, rect, gem);
    }

    // Draw clear bursts
    for (final burst in _bursts) {
      final alpha = (burst.life / 0.22).clamp(0.0, 1.0);
      final centerPt = center(burst.cell);
      final p = Offset(centerPt.dx * s.width, centerPt.dy * s.height);
      final radius = (s.width / _n) * 0.48 * (1.2 - alpha * 0.5);
      c.drawCircle(
        p,
        radius,
        Paint()
          ..color = burst.color.withValues(alpha: alpha * 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * 0.008,
      );
    }
  }

  void _drawGem(Canvas c, Rect r, _Gem gem) {
    final center = r.center;
    final rad = min(r.width, r.height) / 2;

    if (gem.kind == _GemKind.prism) {
      const rainbow = [
        Color(0xFFEF476F),
        Color(0xFFFFBE0B),
        Color(0xFF06D6A0),
        Color(0xFF3A86FF),
        Color(0xFF9B5DE5),
      ];
      c.drawCircle(center, rad, Paint()..color = const Color(0xFF2B2D42));
      for (int k = 0; k < rainbow.length; k++) {
        final angle = k * (2 * pi / rainbow.length) - pi / 2;
        final pt = center + Offset(cos(angle), sin(angle)) * (rad * 0.48);
        c.drawCircle(pt, rad * 0.26, Paint()..color = rainbow[k]);
      }
      c.drawCircle(center, rad * 0.24, Paint()..color = Colors.white);
      return;
    }

    final base = _colors[gem.color.clamp(0, _colorCount - 1)];
    final paint = Paint()..color = base;

    switch (gem.color % 6) {
      case 0: // Ruby diamond
        final path = Path()
          ..moveTo(center.dx, r.top)
          ..lineTo(r.right, center.dy)
          ..lineTo(center.dx, r.bottom)
          ..lineTo(r.left, center.dy)
          ..close();
        c.drawPath(path, paint);
      case 1: // Sapphire hexagon
        _drawPolygon(c, center, rad, 6, paint, rotation: 0);
      case 2: // Emerald upright rounded shield/triangle
        _drawPolygon(c, center, rad * 1.02, 3, paint, rotation: -pi / 2);
      case 3: // Amber octagon
        _drawPolygon(c, center, rad, 8, paint, rotation: pi / 8);
      case 4: // Amethyst 4-point star
        final path = Path();
        for (int k = 0; k < 8; k++) {
          final len = k.isEven ? rad : rad * 0.48;
          final a = k * pi / 4 - pi / 2;
          final pt = center + Offset(cos(a) * len, sin(a) * len);
          if (k == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        c.drawPath(path, paint);
      default: // Topaz circle
        c.drawCircle(center, rad * 0.92, paint);
    }

    // Specular shine
    c.drawCircle(
      Offset(center.dx - rad * 0.25, center.dy - rad * 0.28),
      rad * 0.2,
      Paint()..color = Colors.white.withValues(alpha: 0.42),
    );

    // Blaster stripes
    if (gem.kind == _GemKind.rowBlaster) {
      final linePaint = Paint()
        ..color = Colors.white
        ..strokeWidth = rad * 0.24
        ..strokeCap = StrokeCap.round;
      c.drawLine(
        Offset(r.left + rad * 0.15, center.dy),
        Offset(r.right - rad * 0.15, center.dy),
        linePaint,
      );
    } else if (gem.kind == _GemKind.colBlaster) {
      final linePaint = Paint()
        ..color = Colors.white
        ..strokeWidth = rad * 0.24
        ..strokeCap = StrokeCap.round;
      c.drawLine(
        Offset(center.dx, r.top + rad * 0.15),
        Offset(center.dx, r.bottom - rad * 0.15),
        linePaint,
      );
    }
  }

  void _drawPolygon(
    Canvas c,
    Offset center,
    double radius,
    int sides,
    Paint paint, {
    double rotation = 0,
  }) {
    final path = Path();
    for (int i = 0; i < sides; i++) {
      final a = rotation + i * (2 * pi / sides);
      final pt = center + Offset(cos(a) * radius, sin(a) * radius);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    c.drawPath(path, paint);
  }
}

