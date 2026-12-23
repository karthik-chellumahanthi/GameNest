import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const tubeSortSpec = GameSpec(
  'tube_sort',
  'Tube Sort',
  '🧪',
  'Pour matching liquid layers between glass tubes until every color stands alone.',
  {
    'Mode': ['Easy (4 colours)', 'Medium (6 colours)', 'Hard (8 colours)'],
  },
  TubeSort.new,
);

class _PourMove {
  const _PourMove(this.from, this.to, this.count);

  final int from;
  final int to;
  final int count;
}

class TubeSort extends Session with SavedRound {
  @override
  RoundData snapshot() => {
    'initial': _initialTubes, 'tubes': _tubes, 'extra': _extraTubeAdded,
    'undoUsed': _undoUsed, 'history': [for (final m in _history) [m.from, m.to, m.count]],
  };

  @override
  void restoreSnapshot(RoundData data) {
    _extraTubeAdded = data['extra'] as bool;
    _undoUsed = data['undoUsed'] as bool;
    List<List<int>> tubes(String key, int count) {
      final result = [for (final tube in data[key] as List)
          savedInts(tube, max: _colorCount - 1)];
      requireSave(result.length == count && result.every((t) => t.length <= _capacity));
      for (int i = 0; i < _colorCount; i++) {
        requireSave(result.expand((t) => t).where((c) => c == i).length == _capacity);
      }
      return result;
    }
    _initialTubes = tubes('initial', _colorCount + 2);
    _tubes = tubes('tubes', _initialTubes.length + (_extraTubeAdded ? 1 : 0));
    final scratch = _tubes.map(List<int>.of).toList();
    for (final item in data['history'] as List) {
      final v = savedInts(item, length: 3, max: _tubes.length - 1);
      requireSave(v[0] != v[1] && v[2] > 0 && v[2] <= _capacity);
      _history.add(_PourMove(v[0], v[1], v[2]));
    }
    for (final m in _history.reversed) {
      for (int i = 0; i < m.count; i++) {
        scratch[m.from].add(scratch[m.to].removeLast());
      }
      requireSave(scratch[m.from].length <= _capacity);
    }
    _moves = _history.length;
  }

  TubeSort(super.options, super.prefs) : super(id: 'tube_sort') {
    replay();
  }

  static const int _capacity = 4;
  static const _pourDuration = .22;

  static const List<Color> _liquids = [
    Color(0xFFEF476F), // 0 crimson coral
    Color(0xFF3A86FF), // 1 cobalt blue
    Color(0xFF06D6A0), // 2 mint emerald
    Color(0xFFFFBE0B), // 3 marigold gold
    Color(0xFF9B5DE5), // 4 royal purple
    Color(0xFFFB5607), // 5 tangerine
    Color(0xFF00BBF9), // 6 cyan
    Color(0xFFF15BB5), // 7 flamingo pink
  ];

  late List<List<int>> _initialTubes;
  late List<List<int>> _tubes;
  final _history = <_PourMove>[];
  static const rewardedUndoLabel = 'Undo (ad or coins)';
  bool _undoUsed = false;
  bool get canUndo => !finished && _history.isNotEmpty;
  int? _selectedTube;
  int _moves = 0;
  bool _extraTubeAdded = false;
  int? _justPouredTo;
  double _pourAnim = 0.0;

  int get _colorCount {
    if (mode.startsWith('Easy')) return 4;
    if (mode.startsWith('Hard')) return 8;
    return 6;
  }

  @override
  int get columns => 8;

  @override
  int get rows => 9;

  @override
  double get aspect => columns / rows;

  @override
  bool get continuous => !finished && _pourAnim > 0;

  @override
  String get status => 'Moves $_moves';

  @override
  String get detail {
    final completed = _tubes.where(_isTubeComplete).length;
    final b = best == 0 ? '—' : '$best';
    return '$completed/$_colorCount tubes sorted · Best $b';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        (_undoUsed ? rewardedUndoLabel : 'Undo (1)', undo),
        if (!_extraTubeAdded) ('+1 Tube', addExtraTube),
        ('Reset', resetPuzzle),
      ];

  int get moves => _moves;
  int get tubeCount => _tubes.length;
  int? get selectedTube => _selectedTube;
  List<List<int>> get tubesSnapshot =>
      _tubes.map((t) => List<int>.from(t)).toList(growable: false);

  /// Loads a fixed puzzle state for deterministic testing.
  void loadTestTubes(List<List<int>> tubes) {
    _initialTubes = tubes.map((t) => List<int>.from(t)).toList();
    _tubes = tubes.map((t) => List<int>.from(t)).toList();
    _history.clear();
    _undoUsed = false;
    _selectedTube = null;
    _moves = 0;
    _extraTubeAdded = false;
    _justPouredTo = null;
    _pourAnim = 0.0;
    result = '';
  }

  @override
  void replay() {
    _initialTubes = _generatePuzzle(_colorCount);
    _tubes = _initialTubes.map((t) => List<int>.from(t)).toList();
    _history.clear();
    _undoUsed = false;
    _selectedTube = null;
    _moves = 0;
    _extraTubeAdded = false;
    _justPouredTo = null;
    _pourAnim = 0.0;
    result = '';
  }

  void resetPuzzle() {
    if (finished) return;
    _tubes = _initialTubes.map((t) => List<int>.from(t)).toList();
    _history.clear();
    _undoUsed = false;
    _selectedTube = null;
    _moves = 0;
    _extraTubeAdded = false;
    _justPouredTo = null;
    _pourAnim = 0.0;
    result = '';
  }

  void addExtraTube() {
    if (finished || _extraTubeAdded) return;
    _tubes.add([]);
    _extraTubeAdded = true;
    _selectedTube = null;
  }

  void undo() {
    if (!canUndo) return;
    final last = _history.removeLast();
    _undoUsed = true;
    for (int i = 0; i < last.count; i++) {
      _tubes[last.from].add(_tubes[last.to].removeLast());
    }
    _moves = max(0, _moves - 1);
    _selectedTube = null;
    _justPouredTo = null;
    _pourAnim = 0;
  }

  List<List<int>> _generatePuzzle(int colors) {
    for (int attempt = 0; attempt < 25; attempt++) {
      final pool = <int>[
        for (int c = 0; c < colors; c++)
          for (int k = 0; k < _capacity; k++) c,
      ];
      pool.shuffle(random);
      final tubes = <List<int>>[
        for (int i = 0; i < colors; i++)
          pool.sublist(i * _capacity, (i + 1) * _capacity),
        [],
        [],
      ];
      if (tubes.any((t) => t.isNotEmpty && _isTubeComplete(t))) {
        continue;
      }
      if (_isSolvable(tubes)) {
        return tubes;
      }
    }
    // Rotate the top layer. Park the first layer in a spare tube, then
    // unwind the cycle from the final tube back to the first.
    return [
      for (int c = 0; c < colors; c++)
        [for (int i = 1; i < _capacity; i++) c, (c + 1) % colors],
      [],
      [],
    ];
  }

  bool _isSolvable(List<List<int>> start) {
    final visited = <String>{};
    int nodes = 0;

    bool dfs(List<List<int>> state) {
      if (_allSorted(state)) return true;
      if (++nodes > 1200) return false;
      final keyParts = [for (final t in state) t.join(',')]..sort();
      final key = keyParts.join('|');
      if (!visited.add(key)) return false;

      final moves = <(int score, int from, int to)>[];
      for (int i = 0; i < state.length; i++) {
        final src = state[i];
        if (src.isEmpty || _isTubeComplete(src)) continue;
        final top = src.last;
        final isMono = src.every((c) => c == top);
        for (int j = 0; j < state.length; j++) {
          if (i == j) continue;
          final dst = state[j];
          if (dst.length >= _capacity) continue;
          if (dst.isNotEmpty && dst.last != top) continue;
          if (dst.isEmpty && isMono) continue;
          final priority = dst.isNotEmpty ? 2 : 1;
          moves.add((priority, i, j));
        }
      }
      moves.sort((a, b) => b.$1.compareTo(a.$1));

      for (final (_, from, to) in moves) {
        final next = [for (final t in state) List<int>.from(t)];
        final color = next[from].last;
        while (next[from].isNotEmpty &&
            next[from].last == color &&
            next[to].length < _capacity) {
          next[to].add(next[from].removeLast());
        }
        if (dfs(next)) return true;
      }
      return false;
    }

    return dfs(start);
  }

  bool _isTubeComplete(List<int> tube) {
    if (tube.length != _capacity) return false;
    final first = tube.first;
    return tube.every((c) => c == first);
  }

  bool _allSorted(List<List<int>> state) {
    for (final t in state) {
      if (t.isNotEmpty && !_isTubeComplete(t)) return false;
    }
    return true;
  }

  bool canPour(int from, int to) {
    if (from == to) return false;
    if (from < 0 ||
        to < 0 ||
        from >= _tubes.length ||
        to >= _tubes.length) {
      return false;
    }
    final src = _tubes[from];
    final dst = _tubes[to];
    if (src.isEmpty || dst.length >= _capacity) return false;
    return dst.isEmpty || dst.last == src.last;
  }

  /// Pours contiguous top matching liquid from [from] to [to]. Returns layer count poured.
  int pour(int from, int to) {
    if (finished || !canPour(from, to)) return 0;
    final src = _tubes[from];
    final dst = _tubes[to];
    final color = src.last;
    int moved = 0;
    while (src.isNotEmpty &&
        src.last == color &&
        dst.length < _capacity) {
      dst.add(src.removeLast());
      moved++;
    }
    _history.add(_PourMove(from, to, moved));
    _moves += 1;
    _selectedTube = null;
    _justPouredTo = to;
    _pourAnim = _pourDuration;

    if (_allSorted(_tubes)) {
      result = 'Puzzle solved!';
      record(_moves, lowest: true);
    }
    return moved;
  }

  List<Rect> _tubeRects(Size s) {
    final total = _tubes.length;
    final topCount = (total / 2).ceil();
    final bottomCount = total - topCount;
    final rects = <Rect>[];

    final topRowY = s.height * 0.11;
    final bottomRowY = s.height * 0.56;
    final tubeH = s.height * 0.34;
    final maxCols = max(topCount, 4);
    final slotW = s.width / (maxCols + 0.6);
    final tubeW = min(slotW * 0.62, tubeH * 0.42);

    void addRow(int count, int offset, double y) {
      final totalSpan = count * tubeW + (count - 1) * (tubeW * 0.48);
      final startX = (s.width - totalSpan) / 2;
      for (int i = 0; i < count; i++) {
        rects.add(
          Rect.fromLTWH(
            startX + i * (tubeW * 1.48),
            y,
            tubeW,
            tubeH,
          ),
        );
      }
    }

    addRow(topCount, 0, topRowY);
    if (bottomCount > 0) {
      addRow(bottomCount, topCount, bottomRowY);
    }
    return rects;
  }

  int? _hitTube(Offset p) {
    const unitSize = Size(1.0, 9.0 / 8.0);
    final scaled = Offset(p.dx * unitSize.width, p.dy * unitSize.height);
    final rects = _tubeRects(unitSize);
    for (int i = 0; i < rects.length; i++) {
      if (rects[i].inflate(0.035).contains(scaled)) {
        return i;
      }
    }
    return null;
  }

  @override
  void tick(double dt) {
    if (_pourAnim > 0) {
      _pourAnim = max(0.0, _pourAnim - dt);
      if (_pourAnim == 0) _justPouredTo = null;
    }
  }

  @override
  void down(Offset p) {
    if (finished) return;
    final hit = _hitTube(p);
    if (hit == null) {
      _selectedTube = null;
      return;
    }
    if (_selectedTube == null) {
      if (_tubes[hit].isNotEmpty) {
        _selectedTube = hit;
      }
      return;
    }
    if (_selectedTube == hit) {
      _selectedTube = null;
      return;
    }
    if (canPour(_selectedTube!, hit)) {
      pour(_selectedTube!, hit);
    } else if (_tubes[hit].isNotEmpty) {
      _selectedTube = hit;
    } else {
      _selectedTube = null;
    }
  }

  @override
  void draw(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0F172A));

    final rects = _tubeRects(s);
    for (int i = 0; i < _tubes.length; i++) {
      final isSelected = _selectedTube == i;
      final baseRect = rects[i];
      final rect = isSelected
          ? baseRect.shift(Offset(0, -s.height * 0.032))
          : baseRect;
      _drawTube(c, rect, _tubes[i], isSelected, _justPouredTo == i);
    }
  }

  void _drawTube(
    Canvas c,
    Rect rect,
    List<int> layers,
    bool selected,
    bool justPoured,
  ) {
    final radius = rect.width * 0.48;
    final body = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(rect.width * 0.14),
      topRight: Radius.circular(rect.width * 0.14),
      bottomLeft: Radius.circular(radius),
      bottomRight: Radius.circular(radius),
    );

    // Tube interior backing
    c.drawRRect(body, Paint()..color = const Color(0xFF1E293B));

    // Clip to tube body and render liquid layers from bottom up
    c.save();
    c.clipRRect(body);
    final pad = rect.width * 0.07;
    final usableHeight = rect.height - pad * 1.5;
    final layerH = usableHeight / _capacity;

    for (int idx = 0; idx < layers.length; idx++) {
      final color = _liquids[layers[idx] % _liquids.length];
      final topY = rect.bottom - pad * 0.4 - (idx + 1) * layerH;
      final bottomY = rect.bottom - pad * 0.4 - idx * layerH + 0.8;
      final seg = Rect.fromLTRB(
        rect.left + pad,
        topY,
        rect.right - pad,
        idx == 0 ? rect.bottom : bottomY,
      );
      c.drawRect(seg, Paint()..color = color);
      // Subtle top meniscus highlight
      if (idx == layers.length - 1) {
        c.drawRect(
          Rect.fromLTWH(
            seg.left,
            seg.top,
            seg.width,
            min(layerH * 0.18, 4.0),
          ),
          Paint()..color = Colors.white.withValues(alpha: 0.35),
        );
      }
    }

    // Glass reflection stripe
    c.drawRect(
      Rect.fromLTWH(
        rect.left + rect.width * 0.16,
        rect.top + rect.height * 0.06,
        rect.width * 0.11,
        rect.height * 0.84,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.14),
    );
    c.restore();

    // Rim & glass outline
    final complete = _isTubeComplete(layers);
    final glow = justPoured ? _pourAnim / _pourDuration : 0.0;
    final borderColor = selected
        ? const Color(0xFFFFD166)
        : complete
        ? const Color(0xFF06D6A0)
        : Colors.white.withValues(alpha: .42 + .28 * glow);
    c.drawRRect(
      body,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected || complete ? 2.6 : 1.6,
    );

    // Flared top lip
    final lip = Rect.fromLTWH(
      rect.left - rect.width * 0.08,
      rect.top - rect.height * 0.02,
      rect.width * 1.16,
      rect.height * 0.045,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(lip, Radius.circular(lip.height / 2)),
      Paint()..color = borderColor.withValues(alpha: 0.9),
    );

    // Completed check badge above tube
    if (complete) {
      final tp = TextPainter(
        text: TextSpan(
          text: '✓',
          style: TextStyle(
            color: const Color(0xFF06D6A0),
            fontSize: rect.width * 0.34,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        c,
        Offset(rect.center.dx - tp.width / 2, rect.top - tp.height - 2),
      );
    }
  }
}

