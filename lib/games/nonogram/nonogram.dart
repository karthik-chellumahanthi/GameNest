import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const nonogramSpec = GameSpec(
  'nonogram',
  'Nonogram',
  '🖼️',
  'Follow row and column number clues to shade squares and uncover pixel pictures.',
  {
    'Size': ['5 × 5', '8 × 8', '10 × 10'],
    'Mode': ['3 Lives', 'Free Logic'],
  },
  Nonogram.new,
  iconAsset: 'assets/arcade/nonogram_icon.webp',
);

enum _CellMark { blank, filled, crossed }

class _PuzzleDef {
  const _PuzzleDef(this.name, this.rows);

  final String name;
  final List<String> rows;
}

class Nonogram extends Session with RewardedContinue, SavedRound {
  @override
  RoundData snapshot() => {
    'solution': _solution, 'marks': _marks.map((m) => m.index).toList(),
    'name': _puzzleName, 'cross': _crossTool, 'lives': _lives, 'time': _elapsed,
  };

  @override
  void restoreSnapshot(RoundData data) {
    _solution = List<bool>.from(data['solution'] as List);
    requireSave(_solution.length == _size * _size);
    _marks = savedInts(data['marks'], length: _solution.length, max: _CellMark.values.length - 1)
        .map((i) => _CellMark.values[i]).toList();
    _puzzleName = data['name'] as String;
    _crossTool = data['cross'] as bool;
    _lives = savedInt(data['lives'], min: 1, max: 3);
    _elapsed = savedTime(data['time']);
    _computeClues();
  }

  Nonogram(super.options, super.prefs) : super(id: 'nonogram') {
    replay();
  }

  // All dimensions are measured in grid cells.
  static const _padding = 0.12;
  late double _left, _top;
  double get _width => _left + _size + _padding;
  double get _height => _top + _size + _padding;
  double get _font => min(0.42, _size * 0.045);
  @override
  double get aspect => _width / _height;

  static const Map<int, List<_PuzzleDef>> _library = {
    5: [
      _PuzzleDef('Heart', [
        '.#.#.',
        '#####',
        '#####',
        '.###.',
        '..#..',
      ]),
      _PuzzleDef('Crown', [
        '#.#.#',
        '#####',
        '#####',
        '.###.',
        '#####',
      ]),
      _PuzzleDef('Note', [
        '..###',
        '..#.#',
        '..#..',
        '###..',
        '##...',
      ]),
      _PuzzleDef('House', [
        '..#..',
        '.###.',
        '#####',
        '.###.',
        '.#.#.',
      ]),
    ],
    8: [
      _PuzzleDef('Rocket', [
        '...##...',
        '..####..',
        '..####..',
        '.##..##.',
        '.######.',
        '########',
        '#.####.#',
        '..#..#..',
      ]),
      _PuzzleDef('Cat', [
        '#......#',
        '##....##',
        '########',
        '##.##.##',
        '########',
        '.##..##.',
        '..####..',
        '.##..##.',
      ]),
      _PuzzleDef('Anchor', [
        '...##...',
        '..#..#..',
        '...##...',
        '.######.',
        '...##...',
        '#..##..#',
        '.######.',
        '..####..',
      ]),
    ],
    10: [
      _PuzzleDef('Gem', [
        '..######..',
        '.########.',
        '##########',
        '##.####.##',
        '##########',
        '.########.',
        '..######..',
        '...####...',
        '....##....',
        '...####...',
      ]),
      _PuzzleDef('Smiley', [
        '..######..',
        '.########.',
        '##.#..#.##',
        '##.#..#.##',
        '##########',
        '##.####.##',
        '##.#..#.##',
        '.#.####.#.',
        '..######..',
        '...####...',
      ]),
      _PuzzleDef('Tree', [
        '....##....',
        '...####...',
        '..######..',
        '...####...',
        '.########.',
        '##########',
        '..######..',
        '....##....',
        '....##....',
        '..######..',
      ]),
    ],
  };

  late int _size;
  late List<bool> _solution;
  late List<_CellMark> _marks;
  late List<List<int>> _rowClues;
  late List<List<int>> _colClues;

  String _puzzleName = 'Pattern';
  bool _crossTool = false;
  int _lives = 3;
  double _elapsed = 0.0;
  double _mistakeFlash = 0.0;
  int? _mistakeCell;
  int _dragVisitedLast = -1;
  _CellMark? _dragTargetMark;

  @override
  bool get eligibleForContinue => _hasLives && _lives == 0;

  @override
  String get continueDescription => 'Restore one life and keep your puzzle progress.';

  @override
  void restoreForContinue() {
    _lives = 1;
    _mistakeFlash = 0;
    _mistakeCell = null;
    _dragVisitedLast = -1;
    _dragTargetMark = null;
  }

  bool get _hasLives => mode == '3 Lives';

  @override
  int get columns => _size;

  @override
  bool get continuous => !finished;

  @override
  String get status {
    if (_hasLives) {
      final hearts = '♥' * _lives + '♡' * (3 - _lives);
      return '$hearts · ${_elapsed.floor()}s';
    }
    final filledCount = _marks.where((m) => m == _CellMark.filled).length;
    final targetCount = _solution.where((v) => v).length;
    return '$filledCount/$targetCount filled · ${_elapsed.floor()}s';
  }

  @override
  String get detail {
    final bestSec = best == 0 ? '—' : '${best}s';
    final toolName = _crossTool ? 'Tool: Mark ×' : 'Tool: Fill ■';
    return '$toolName · Best $bestSec';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        (_crossTool ? 'Mark ×' : 'Fill ■', toggleTool),
        ('Clear', _clearBoard),
      ];

  int get gridSize => _size;
  int get lives => _lives;
  bool get isCrossTool => _crossTool;
  List<List<int>> get rowClues => _rowClues;
  List<List<int>> get colClues => _colClues;
  List<bool> get solutionSnapshot => List.unmodifiable(_solution);

  /// Loads a deterministic puzzle matrix (`true` = filled cell) for tests.
  void loadTestPuzzle(List<bool> pattern, {String name = 'Test'}) {
    _size = sqrt(pattern.length).round();
    _solution = List<bool>.from(pattern);
    _marks = List.filled(_size * _size, _CellMark.blank);
    _puzzleName = name;
    _computeClues();
    _lives = 3;
    _elapsed = 0.0;
    _mistakeFlash = 0.0;
    _mistakeCell = null;
    result = '';
  }

  @override
  void replay() {
    resetContinue();
    final sText = options['Size'] ?? '5 × 5';
    if (sText.startsWith('10')) {
      _size = 10;
    } else if (sText.startsWith('8')) {
      _size = 8;
    } else {
      _size = 5;
    }

    _solution = List.filled(_size * _size, false);
    final bank = _library[_size] ?? const [];
    if (bank.isNotEmpty && random.nextDouble() < 0.7) {
      final pick = bank[random.nextInt(bank.length)];
      _puzzleName = pick.name;
      for (int r = 0; r < _size; r++) {
        for (int c = 0; c < _size; c++) {
          _solution[r * _size + c] = pick.rows[r][c] == '#';
        }
      }
    } else {
      _puzzleName = 'Logic #${random.nextInt(900) + 100}';
      for (int i = 0; i < _size * _size; i++) {
        _solution[i] = random.nextDouble() < 0.56;
      }
      // Guarantee at least one filled cell per row & column.
      for (int k = 0; k < _size; k++) {
        bool rowHas = false;
        bool colHas = false;
        for (int m = 0; m < _size; m++) {
          if (_solution[k * _size + m]) rowHas = true;
          if (_solution[m * _size + k]) colHas = true;
        }
        if (!rowHas) _solution[k * _size + random.nextInt(_size)] = true;
        if (!colHas) _solution[random.nextInt(_size) * _size + k] = true;
      }
    }

    _marks = List.filled(_size * _size, _CellMark.blank);
    _computeClues();
    _lives = 3;
    _elapsed = 0.0;
    _mistakeFlash = 0.0;
    _mistakeCell = null;
    _crossTool = false;
    result = '';
  }

  void _clearBoard() {
    if (finished) return;
    _marks.fillRange(0, _marks.length, _CellMark.blank);
  }

  void toggleTool() {
    _crossTool = !_crossTool;
  }

  void _computeClues() {
    _rowClues = List.generate(_size, (r) {
      return _runsOf([for (int c = 0; c < _size; c++) _solution[r * _size + c]]);
    });
    _colClues = List.generate(_size, (c) {
      return _runsOf([for (int r = 0; r < _size; r++) _solution[r * _size + c]]);
    });
    final measure = TextPainter(textDirection: TextDirection.ltr);
    double widest = 0;
    for (final clues in _rowClues) {
      measure.text = TextSpan(
        text: clues.join(' '),
        style: TextStyle(fontSize: 100 * _font, fontWeight: FontWeight.w700),
      );
      measure.layout();
      widest = max(widest, measure.width / 100);
    }
    measure.dispose();
    _left = widest + 3 * _padding;
    _top = _colClues.map((clues) => clues.length).reduce(max) *
        _font * 1.3 + 3 * _padding;
  }

  List<int> _runsOf(List<bool> line) {
    final runs = <int>[];
    int count = 0;
    for (final v in line) {
      if (v) {
        count++;
      } else if (count > 0) {
        runs.add(count);
        count = 0;
      }
    }
    if (count > 0) runs.add(count);
    if (runs.isEmpty) runs.add(0);
    return runs;
  }

  bool _isRowSatisfied(int r) {
    final runs = _runsOf([
      for (int c = 0; c < _size; c++) _marks[r * _size + c] == _CellMark.filled,
    ]);
    return _listEq(runs, _rowClues[r]);
  }

  bool _isColSatisfied(int c) {
    final runs = _runsOf([
      for (int r = 0; r < _size; r++) _marks[r * _size + c] == _CellMark.filled,
    ]);
    return _listEq(runs, _colClues[c]);
  }

  bool _listEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Applies fill or cross action on grid cell [idx].
  bool applyCell(int idx, {bool? forceCross, bool allowErase = true}) {
    if (finished || idx < 0 || idx >= _size * _size) return false;
    final markCross = forceCross ?? _crossTool;

    if (markCross) {
      if (_marks[idx] == _CellMark.filled && _hasLives) return false;
      _marks[idx] = _marks[idx] == _CellMark.crossed && allowErase
          ? _CellMark.blank
          : _CellMark.crossed;
      return true;
    }

    // Fill tool
    if (_hasLives) {
      if (_marks[idx] == _CellMark.filled) return false;
      if (_solution[idx]) {
        _marks[idx] = _CellMark.filled;
        _checkSolved();
        return true;
      } else {
        // Mistake: reveal X, flash cell, deduct life
        _marks[idx] = _CellMark.crossed;
        _lives = max(0, _lives - 1);
        _mistakeCell = idx;
        _mistakeFlash = 0.45;
        if (_lives == 0) {
          result = 'Out of lives! $_puzzleName missed.';
        }
        return false;
      }
    } else {
      if (_marks[idx] == _CellMark.filled && allowErase) {
        _marks[idx] = _CellMark.blank;
      } else {
        _marks[idx] = _CellMark.filled;
      }
      _checkSolved();
      return true;
    }
  }

  void _checkSolved() {
    for (int r = 0; r < _size; r++) {
      if (!_isRowSatisfied(r)) return;
    }
    for (int c = 0; c < _size; c++) {
      if (!_isColSatisfied(c)) return;
    }
    final sec = max(1, _elapsed.round());
    result = 'Solved "$_puzzleName" in ${sec}s!';
    record(sec, lowest: true);
  }

  int? _hitGrid(Offset p) {
    final gx = (p.dx * _width - _left) / _size;
    final gy = (p.dy * _height - _top) / _size;
    if (gx < 0 || gx >= 1 || gy < 0 || gy >= 1) return null;
    final c = (gx * _size).floor().clamp(0, _size - 1);
    final r = (gy * _size).floor().clamp(0, _size - 1);
    return r * _size + c;
  }

  @override
  void tick(double dt) {
    if (finished) return;
    _elapsed += dt;
    if (_mistakeFlash > 0) {
      _mistakeFlash = max(0.0, _mistakeFlash - dt);
      if (_mistakeFlash == 0) _mistakeCell = null;
    }
  }

  @override
  void down(Offset p) {
    if (finished) return;
    final idx = _hitGrid(p);
    if (idx == null) {
      _dragVisitedLast = -1;
      _dragTargetMark = null;
      return;
    }
    _dragVisitedLast = idx;
    if (_crossTool) {
      _dragTargetMark = _marks[idx] == _CellMark.crossed
          ? _CellMark.blank
          : _CellMark.crossed;
      applyCell(idx, forceCross: true, allowErase: true);
    } else if (_hasLives) {
      _dragTargetMark = _CellMark.filled;
      applyCell(idx, forceCross: false, allowErase: false);
    } else {
      _dragTargetMark = _marks[idx] == _CellMark.filled
          ? _CellMark.blank
          : _CellMark.filled;
      applyCell(idx, forceCross: false, allowErase: true);
    }
  }

  @override
  void drag(Offset p) {
    if (finished || _dragTargetMark == null) return;
    final idx = _hitGrid(p);
    if (idx == null || idx == _dragVisitedLast) return;
    _dragVisitedLast = idx;
    if (_dragTargetMark == _CellMark.blank) {
      if (!_hasLives && _marks[idx] != _CellMark.blank) {
        _marks[idx] = _CellMark.blank;
      }
    } else if (_dragTargetMark == _CellMark.crossed) {
      if (_marks[idx] == _CellMark.blank) {
        _marks[idx] = _CellMark.crossed;
      }
    } else if (_dragTargetMark == _CellMark.filled) {
      if (_marks[idx] != _CellMark.filled) {
        applyCell(idx, forceCross: false, allowErase: false);
      }
    }
  }

  @override
  void hold(Offset p) {
    if (finished) return;
    final idx = _hitGrid(p);
    if (idx == null) return;
    applyCell(idx, forceCross: true, allowErase: true);
  }

  @override
  void up(Offset p, Offset d) {
    _dragVisitedLast = -1;
    _dragTargetMark = null;
  }

  @override
  void draw(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0F172A));

    final cellSpan = s.width / _width;
    final left = _left * cellSpan, top = _top * cellSpan;
    final pad = _padding * cellSpan;
    final boardSpan = cellSpan * _size;

    // Clue headers backdrop
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad, top, left - pad, boardSpan),
        Radius.circular(s.width * 0.015),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, pad, boardSpan, top - pad),
        Radius.circular(s.width * 0.015),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );

    // Draw row clues
    final clueFont = cellSpan * _font;
    for (int r = 0; r < _size; r++) {
      final satisfied = _isRowSatisfied(r);
      final text = _rowClues[r].join(' ');
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: satisfied ? 0.32 : 0.92),
            fontSize: clueFont,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final centerY = top + (r + 0.5) * cellSpan;
      tp.paint(c, Offset(left - tp.width - pad, centerY - tp.height / 2));
    }

    // Draw column clues vertically stacked
    for (int col = 0; col < _size; col++) {
      final satisfied = _isColSatisfied(col);
      final clues = _colClues[col];
      final step = clueFont * 1.3;
      final startY = top - clues.length * step - pad;
      final centerX = left + (col + 0.5) * cellSpan;
      for (int k = 0; k < clues.length; k++) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${clues[k]}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: satisfied ? 0.32 : 0.92),
              fontSize: clueFont * 0.92,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, Offset(centerX - tp.width / 2, startY + k * step));
      }
    }

    // Draw grid background
    final gridRect = Rect.fromLTWH(left, top, boardSpan, boardSpan);
    c.drawRect(gridRect, Paint()..color = const Color(0xFF172133));

    // Draw cells
    for (int r = 0; r < _size; r++) {
      for (int col = 0; col < _size; col++) {
        final idx = r * _size + col;
        final rect = Rect.fromLTWH(
          left + col * cellSpan,
          top + r * cellSpan,
          cellSpan,
          cellSpan,
        );
        final inner = rect.deflate(cellSpan * 0.08);
        final mark = _marks[idx];

        if (_mistakeCell == idx && _mistakeFlash > 0) {
          c.drawRect(
            rect,
            Paint()..color = const Color(0xFFEF476F).withValues(alpha: 0.5),
          );
        }

        if (mark == _CellMark.filled) {
          c.drawRRect(
            RRect.fromRectAndRadius(inner, Radius.circular(cellSpan * 0.14)),
            Paint()
              ..color = finished
                  ? const Color(0xFF06D6A0)
                  : const Color(0xFF38BDF8),
          );
        } else if (mark == _CellMark.crossed) {
          final xp = Paint()
            ..color = const Color(0xFF94A3B8)
            ..strokeWidth = max(1.4, cellSpan * 0.09)
            ..strokeCap = StrokeCap.round;
          final xRect = inner.deflate(cellSpan * 0.16);
          c.drawLine(xRect.topLeft, xRect.bottomRight, xp);
          c.drawLine(xRect.topRight, xRect.bottomLeft, xp);
        }
      }
    }

    // Grid borders + 5-cell block dividers
    final thin = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;
    final thick = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 2.2;
    for (int i = 0; i <= _size; i++) {
      final isMajor = i == 0 || i == _size || (_size >= 8 && i == (_size == 10 ? 5 : 4));
      final p = isMajor ? thick : thin;
      final x = left + i * cellSpan;
      final y = top + i * cellSpan;
      c.drawLine(Offset(x, top), Offset(x, top + boardSpan), p);
      c.drawLine(Offset(left, y), Offset(left + boardSpan, y), p);
    }
  }
}

