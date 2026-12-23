import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const blockBlastSpec = GameSpec(
  'block_blast',
  'Block Blast',
  '🧱',
  'Place polyomino blocks onto the 8×8 grid, clear lines, and build streaks.',
  {
    'Mode': ['Classic', 'Timed'],
  },
  BlockBlast.new,
  iconAsset: 'assets/arcade/block_blast_icon.webp',
);

class _Shape {
  const _Shape(this.cells, this.width, this.height, this.colorIndex);

  final List<(int, int)> cells;
  final int width;
  final int height;
  final int colorIndex;
}

class _ClearFlash {
  _ClearFlash(this.cellIndex, this.color, this.life);

  final int cellIndex;
  final Color color;
  double life;
}

class _ScorePopup {
  _ScorePopup(this.text, this.x, this.y, this.color);

  final String text;
  final double x;
  double y;
  final Color color;
  double life = 0.85;
}

class BlockBlast extends Session with RewardedContinue, SavedRound {
  @override
  RoundData snapshot() => {
    'board': _board,
    'tray': [for (final shape in _tray) shape == null ? -1 : _shapes.indexOf(shape)],
    'score': _score, 'lines': _linesCleared, 'combo': _comboStreak, 'time': _timeLeft,
  };

  @override
  void restoreSnapshot(RoundData data) {
    _board.setAll(0, savedInts(data['board'], length: 64, max: _gemColors.length - 1));
    final shapes = savedInts(data['tray'], length: 3, min: -1, max: _shapes.length - 1);
    _tray.setAll(0, shapes.map((i) => i == -1 ? null : _shapes[i]));
    _score = savedInt(data['score']);
    _linesCleared = savedInt(data['lines']);
    _comboStreak = savedInt(data['combo']);
    _timeLeft = savedTime(data['time']);
    requireSave(_timeLeft > 0 && _anyTrayFits());
  }

  BlockBlast(super.options, super.prefs) : super(id: 'block_blast') {
    _resetState();
  }

  static const int _gridSize = 8;
  static const double _boardLeft = 0.04;
  static const double _boardTop = 0.03;
  static const double _boardSpan = 0.92;
  static const double _cellSpan = _boardSpan / _gridSize;
  static const double _trayTop = 1.01;
  static const double _trayHeight = 0.44;
  static const double _dragLift = 0.22;

  static const List<Color> _gemColors = [
    Color(0xFF000000), // unused 0
    Color(0xFFEF476F), // coral red
    Color(0xFFFF9F1C), // amber
    Color(0xFFFFD166), // gold
    Color(0xFF06D6A0), // emerald
    Color(0xFF118AB2), // ocean blue
    Color(0xFF7B5EA7), // violet
    Color(0xFFEC4899), // magenta
  ];

  static const List<_Shape> _shapes = [
    _Shape([(0, 0)], 1, 1, 3),
    _Shape([(0, 0), (0, 1)], 2, 1, 4),
    _Shape([(0, 0), (1, 0)], 1, 2, 4),
    _Shape([(0, 0), (0, 1), (0, 2)], 3, 1, 5),
    _Shape([(0, 0), (1, 0), (2, 0)], 1, 3, 5),
    _Shape([(0, 0), (0, 1), (1, 0)], 2, 2, 2),
    _Shape([(0, 0), (0, 1), (1, 1)], 2, 2, 2),
    _Shape([(0, 0), (1, 0), (1, 1)], 2, 2, 2),
    _Shape([(0, 1), (1, 0), (1, 1)], 2, 2, 2),
    _Shape([(0, 0), (0, 1), (1, 0), (1, 1)], 2, 2, 3),
    _Shape([(0, 0), (0, 1), (0, 2), (0, 3)], 4, 1, 6),
    _Shape([(0, 0), (1, 0), (2, 0), (3, 0)], 1, 4, 6),
    _Shape([(0, 0), (1, 0), (2, 0), (2, 1)], 2, 3, 1),
    _Shape([(0, 1), (1, 1), (2, 0), (2, 1)], 2, 3, 1),
    _Shape([(0, 0), (0, 1), (0, 2), (1, 1)], 3, 2, 7),
    _Shape([(0, 1), (1, 0), (1, 1), (1, 2)], 3, 2, 7),
    _Shape([(0, 0), (0, 1), (1, 1), (1, 2)], 3, 2, 4),
    _Shape([(0, 1), (0, 2), (1, 0), (1, 1)], 3, 2, 5),
    _Shape([(0, 0), (0, 1), (0, 2), (0, 3), (0, 4)], 5, 1, 1),
    _Shape([(0, 0), (1, 0), (2, 0), (3, 0), (4, 0)], 1, 5, 1),
    _Shape([
      (0, 0), (0, 1), (0, 2),
      (1, 0), (1, 1), (1, 2),
      (2, 0), (2, 1), (2, 2),
    ], 3, 3, 6),
    _Shape([(0, 0), (1, 0), (2, 0), (2, 1), (2, 2)], 3, 3, 2),
    _Shape([(0, 0), (0, 1), (0, 2), (1, 0), (2, 0)], 3, 3, 2),
    _Shape([(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2)], 3, 2, 3),
    _Shape([(0, 0), (0, 1), (1, 0), (1, 1), (2, 0), (2, 1)], 2, 3, 3),
  ];

  final List<int> _board = List.filled(64, 0);
  final List<_Shape?> _tray = List.filled(3, null);
  final List<_ClearFlash> _flashes = [];
  final List<_ScorePopup> _popups = [];

  int _score = 0;
  int _linesCleared = 0;
  int _comboStreak = 0;
  double _timeLeft = 90.0;

  int? _draggingSlot;
  int? _selectedSlot;
  Offset? _dragPos;
  (int, int)? _hoverAnchor;
  Set<int> _previewClearRows = {};
  Set<int> _previewClearCols = {};

  @override
  String get continueDescription => _timeLeft == 0
      ? 'Get 30 more seconds on this board.'
      : 'Clear just enough space for a piece in your tray.';

  @override
  void restoreForContinue() {
    cancel();
    if (_timeLeft == 0) {
      _timeLeft = 30;
      return;
    }
    List<int>? fewest;
    for (final piece in _tray.whereType<_Shape>()) {
      for (int r = 0; r <= _gridSize - piece.height; r++) {
        for (int c = 0; c <= _gridSize - piece.width; c++) {
          final blocked = <int>[];
          for (final (dr, dc) in piece.cells) {
            final cell = (r + dr) * _gridSize + c + dc;
            if (_board[cell] != 0) blocked.add(cell);
          }
          if (fewest == null || blocked.length < fewest.length) fewest = blocked;
        }
      }
    }
    for (final cell in fewest!) {
      _board[cell] = 0;
    }
  }

  bool get _isTimed => mode == 'Timed';

  @override
  int get columns => 8;

  @override
  int get rows => 12;

  @override
  double get aspect => columns / rows;

  @override
  bool get continuous =>
      !finished && (_flashes.isNotEmpty || _popups.isNotEmpty);

  @override
  bool get needsTick => continuous || (!finished && _isTimed);

  @override
  String get status {
    if (_isTimed) {
      return '${_timeLeft.ceil()}s · Score $_score';
    }
    if (_comboStreak >= 2) {
      return 'Score $_score · Combo ×$_comboStreak';
    }
    return 'Score $_score';
  }

  @override
  String get detail {
    final peak = max(best, _score);
    final parts = <String>['Lines $_linesCleared', 'Best $peak'];
    if (_comboStreak >= 2) {
      parts.add('Streak $_comboStreak');
    }
    return parts.join(' · ');
  }

  @override
  List<(String, VoidCallback)> get actions => [
        ('Restart', replay),
      ];

  /// Exposes read-only board cells for deterministic tests.
  List<int> get boardSnapshot => List.unmodifiable(_board);

  /// Exposes current tray pieces' cell lists for tests.
  List<List<(int, int)>?> get traySnapshot =>
      _tray.map((s) => s?.cells).toList(growable: false);

  int get score => _score;

  void _resetState() {
    resetContinue();
    _board.fillRange(0, _board.length, 0);
    _flashes.clear();
    _popups.clear();
    _score = 0;
    _linesCleared = 0;
    _comboStreak = 0;
    _timeLeft = 90.0;
    _draggingSlot = null;
    _selectedSlot = null;
    _dragPos = null;
    _hoverAnchor = null;
    _previewClearRows = {};
    _previewClearCols = {};
    result = '';
    _dealTray();
  }

  @override
  void replay() => _resetState();

  void _dealTray() {
    for (int i = 0; i < 3; i++) {
      _tray[i] = _shapes[random.nextInt(_shapes.length)];
    }
    // Guarantee at least one dealt piece fits if any valid move exists.
    if (!_anyTrayFits()) {
      final fittable = _shapes.where(_canFitAnywhere).toList();
      if (fittable.isNotEmpty) {
        _tray[random.nextInt(3)] = fittable[random.nextInt(fittable.length)];
      }
    }
    _checkGameOver();
  }

  bool _canPlace(_Shape shape, int row, int col) {
    if (row < 0 ||
        col < 0 ||
        row + shape.height > _gridSize ||
        col + shape.width > _gridSize) {
      return false;
    }
    for (final (dr, dc) in shape.cells) {
      if (_board[(row + dr) * _gridSize + (col + dc)] != 0) {
        return false;
      }
    }
    return true;
  }

  bool _canFitAnywhere(_Shape shape) {
    for (int r = 0; r <= _gridSize - shape.height; r++) {
      for (int c = 0; c <= _gridSize - shape.width; c++) {
        if (_canPlace(shape, r, c)) return true;
      }
    }
    return false;
  }

  bool _anyTrayFits() {
    for (final piece in _tray) {
      if (piece != null && _canFitAnywhere(piece)) {
        return true;
      }
    }
    return false;
  }

  Offset _toBoardSpace(Offset p) => Offset(p.dx, p.dy / aspect);

  (int, int)? _anchorFromDrag(_Shape shape, Offset boardPt, {bool lifted = true}) {
    final cx = boardPt.dx;
    final cy = boardPt.dy - (lifted ? _dragLift : 0.0);
    final topLeftX = cx - (shape.width * _cellSpan) / 2;
    final topLeftY = cy - (shape.height * _cellSpan) / 2;
    final col = ((topLeftX - _boardLeft) / _cellSpan).round();
    final row = ((topLeftY - _boardTop) / _cellSpan).round();
    if (_canPlace(shape, row, col)) {
      return (row, col);
    }
    return null;
  }

  void _updateHover(_Shape shape, Offset boardPt) {
    _hoverAnchor = _anchorFromDrag(shape, boardPt);
    _previewClearRows = {};
    _previewClearCols = {};
    final anchor = _hoverAnchor;
    if (anchor == null) return;
    final (ar, ac) = anchor;
    final occupied = <int>{
      for (final (dr, dc) in shape.cells) (ar + dr) * _gridSize + (ac + dc),
    };
    for (int r = 0; r < _gridSize; r++) {
      bool full = true;
      for (int c = 0; c < _gridSize; c++) {
        final idx = r * _gridSize + c;
        if (_board[idx] == 0 && !occupied.contains(idx)) {
          full = false;
          break;
        }
      }
      if (full) _previewClearRows.add(r);
    }
    for (int c = 0; c < _gridSize; c++) {
      bool full = true;
      for (int r = 0; r < _gridSize; r++) {
        final idx = r * _gridSize + c;
        if (_board[idx] == 0 && !occupied.contains(idx)) {
          full = false;
          break;
        }
      }
      if (full) _previewClearCols.add(c);
    }
  }

  /// Places tray piece [slot] at grid ([row], [col]) and returns true if valid.
  bool placePiece(int slot, int row, int col) {
    if (finished || slot < 0 || slot > 2) return false;
    final shape = _tray[slot];
    if (shape == null || !_canPlace(shape, row, col)) return false;

    for (final (dr, dc) in shape.cells) {
      _board[(row + dr) * _gridSize + (col + dc)] = shape.colorIndex;
    }
    _tray[slot] = null;
    _selectedSlot = null;

    int earned = shape.cells.length * 10;

    final fullRows = <int>[];
    final fullCols = <int>[];
    for (int r = 0; r < _gridSize; r++) {
      bool full = true;
      for (int c = 0; c < _gridSize; c++) {
        if (_board[r * _gridSize + c] == 0) {
          full = false;
          break;
        }
      }
      if (full) fullRows.add(r);
    }
    for (int c = 0; c < _gridSize; c++) {
      bool full = true;
      for (int r = 0; r < _gridSize; r++) {
        if (_board[r * _gridSize + c] == 0) {
          full = false;
          break;
        }
      }
      if (full) fullCols.add(c);
    }

    final cleared = <int>{};
    for (final r in fullRows) {
      for (int c = 0; c < _gridSize; c++) {
        cleared.add(r * _gridSize + c);
      }
    }
    for (final c in fullCols) {
      for (int r = 0; r < _gridSize; r++) {
        cleared.add(r * _gridSize + c);
      }
    }

    final linesNow = fullRows.length + fullCols.length;
    if (linesNow > 0) {
      _comboStreak += 1;
      _linesCleared += linesNow;
      final multiBonus = 100 * linesNow * linesNow;
      final streakScale = 1.0 + (_comboStreak - 1) * 0.5;
      final linePoints = (multiBonus * streakScale).round();
      earned += linePoints;
      if (_isTimed) {
        _timeLeft = min(120.0, _timeLeft + linesNow * 5.0);
      }
      for (final idx in cleared) {
        final ci = _board[idx];
        _flashes.add(_ClearFlash(idx, _gemColors[ci], 0.32));
        _board[idx] = 0;
      }
      final allClear = _board.every((cell) => cell == 0);
      if (allClear) {
        earned += 1000;
      }
      final label = allClear
          ? 'ALL CLEAR +$earned'
          : (_comboStreak >= 2
              ? 'COMBO ×$_comboStreak +$earned'
              : '+$earned');
      final px = _boardLeft + (col + shape.width / 2) * _cellSpan;
      final py = _boardTop + (row + shape.height / 2) * _cellSpan;
      _popups.add(
        _ScorePopup(
          label,
          px.clamp(0.18, 0.82),
          py.clamp(0.10, 0.90),
          _gemColors[shape.colorIndex],
        ),
      );
    } else {
      _comboStreak = 0;
    }

    _score += earned;
    record(_score);

    if (_tray.every((piece) => piece == null)) {
      _dealTray();
    } else {
      _checkGameOver();
    }
    return true;
  }

  void _checkGameOver() {
    if (_tray.every((p) => p == null)) return;
    if (!_anyTrayFits()) {
      result = 'No moves left!';
      record(_score);
    }
  }

  @override
  void tick(double dt) {
    if (finished) return;
    if (_isTimed) {
      _timeLeft -= dt;
      if (_timeLeft <= 0) {
        _timeLeft = 0;
        result = 'Time up!';
        record(_score);
        return;
      }
    }
    for (int i = _flashes.length - 1; i >= 0; i--) {
      _flashes[i].life -= dt;
      if (_flashes[i].life <= 0) {
        _flashes.removeAt(i);
      }
    }
    for (int i = _popups.length - 1; i >= 0; i--) {
      _popups[i].life -= dt;
      _popups[i].y -= dt * 0.14;
      if (_popups[i].life <= 0) {
        _popups.removeAt(i);
      }
    }
  }

  @override
  void down(Offset p) {
    if (finished) return;
    final pt = _toBoardSpace(p);
    _dragPos = pt;
    if (pt.dy >= _trayTop - 0.04) {
      final slot = (pt.dx * 3).floor().clamp(0, 2);
      if (_tray[slot] != null) {
        _draggingSlot = slot;
        _selectedSlot = slot;
        _updateHover(_tray[slot]!, pt);
      }
      return;
    }
    // Optional tap-to-place when a tray piece is already selected.
    if (_selectedSlot != null && _tray[_selectedSlot!] != null) {
      final anchor = _anchorFromDrag(_tray[_selectedSlot!]!, pt, lifted: false);
      if (anchor != null) {
        placePiece(_selectedSlot!, anchor.$1, anchor.$2);
      }
    }
  }

  @override
  void drag(Offset p) {
    if (finished || _draggingSlot == null) return;
    final pt = _toBoardSpace(p);
    _dragPos = pt;
    final piece = _tray[_draggingSlot!];
    if (piece != null) {
      _updateHover(piece, pt);
    }
  }

  @override
  void up(Offset p, Offset d) {
    if (finished || _draggingSlot == null) return;
    final slot = _draggingSlot!;
    final anchor = _hoverAnchor;
    _draggingSlot = null;
    _dragPos = null;
    _hoverAnchor = null;
    _previewClearRows = {};
    _previewClearCols = {};
    if (anchor != null) {
      placePiece(slot, anchor.$1, anchor.$2);
    } else if (d.distance < 0.03) {
      // Keep tapped tray piece selected so user can tap the board if preferred.
      _selectedSlot = slot;
    }
  }

  @override
  void cancel() {
    _draggingSlot = null;
    _dragPos = null;
    _hoverAnchor = null;
    _previewClearRows = {};
    _previewClearCols = {};
  }

  @override
  void draw(Canvas c, Size s) {
    final u = s.width;
    final bgPaint = Paint()..color = const Color(0xFF0F172A);
    c.drawRect(Offset.zero & s, bgPaint);

    // Draw board container
    final boardRect = Rect.fromLTWH(
      _boardLeft * u,
      _boardTop * u,
      _boardSpan * u,
      _boardSpan * u,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(boardRect, Radius.circular(u * 0.025)),
      Paint()..color = const Color(0xFF1E293B),
    );

    final previewPiece =
        _draggingSlot != null ? _tray[_draggingSlot!] : null;
    final ghostCells = <int>{};
    if (previewPiece != null && _hoverAnchor != null) {
      final (ar, ac) = _hoverAnchor!;
      for (final (dr, dc) in previewPiece.cells) {
        ghostCells.add((ar + dr) * _gridSize + (ac + dc));
      }
    }

    // Draw 8x8 cells
    for (int r = 0; r < _gridSize; r++) {
      for (int col = 0; col < _gridSize; col++) {
        final idx = r * _gridSize + col;
        final cellRect = Rect.fromLTWH(
          (_boardLeft + col * _cellSpan) * u + u * 0.004,
          (_boardTop + r * _cellSpan) * u + u * 0.004,
          _cellSpan * u - u * 0.008,
          _cellSpan * u - u * 0.008,
        );
        final val = _board[idx];
        final isClearHighlight =
            _previewClearRows.contains(r) || _previewClearCols.contains(col);

        if (val != 0) {
          final color = isClearHighlight
              ? Color.lerp(_gemColors[val], Colors.white, 0.45)!
              : _gemColors[val];
          _drawBlockTile(c, cellRect, color);
        } else if (ghostCells.contains(idx) && previewPiece != null) {
          _drawBlockTile(
            c,
            cellRect,
            _gemColors[previewPiece.colorIndex].withValues(alpha: 0.48),
          );
        } else {
          c.drawRRect(
            RRect.fromRectAndRadius(cellRect, Radius.circular(u * 0.012)),
            Paint()
              ..color = isClearHighlight
                  ? const Color(0xFF334155)
                  : const Color(0xFF172133),
          );
        }
      }
    }

    // Draw clear flashes
    for (final flash in _flashes) {
      final r = flash.cellIndex ~/ _gridSize;
      final col = flash.cellIndex % _gridSize;
      final alpha = (flash.life / 0.32).clamp(0.0, 1.0);
      final rect = Rect.fromLTWH(
        (_boardLeft + col * _cellSpan) * u,
        (_boardTop + r * _cellSpan) * u,
        _cellSpan * u,
        _cellSpan * u,
      ).deflate(u * 0.003 * (1 - alpha));
      c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(u * 0.014)),
        Paint()..color = flash.color.withValues(alpha: alpha * 0.85),
      );
    }

    // Draw tray container
    final trayRect = Rect.fromLTWH(
      0.03 * u,
      _trayTop * u,
      0.94 * u,
      _trayHeight * u,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(trayRect, Radius.circular(u * 0.03)),
      Paint()..color = const Color(0xFF172133),
    );

    // Draw 3 tray slots
    final miniCell = u * 0.056;
    for (int slot = 0; slot < 3; slot++) {
      final piece = _tray[slot];
      final slotCenterX = (slot + 0.5) / 3 * u;
      final slotCenterY = (_trayTop + _trayHeight * 0.5) * u;

      if (_selectedSlot == slot && _draggingSlot != slot && piece != null) {
        final highlightRect = Rect.fromCenter(
          center: Offset(slotCenterX, slotCenterY),
          width: u * 0.28,
          height: _trayHeight * u * 0.84,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(highlightRect, Radius.circular(u * 0.02)),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.07)
            ..style = PaintingStyle.fill,
        );
      }

      if (piece == null || _draggingSlot == slot) continue;
      final dim = !_canFitAnywhere(piece);
      final startX = slotCenterX - (piece.width * miniCell) / 2;
      final startY = slotCenterY - (piece.height * miniCell) / 2;
      final baseColor = _gemColors[piece.colorIndex];
      final drawColor = dim ? baseColor.withValues(alpha: 0.35) : baseColor;
      for (final (dr, dc) in piece.cells) {
        final r = Rect.fromLTWH(
          startX + dc * miniCell + u * 0.003,
          startY + dr * miniCell + u * 0.003,
          miniCell - u * 0.006,
          miniCell - u * 0.006,
        );
        _drawBlockTile(c, r, drawColor);
      }
    }

    // Draw floating dragged piece above finger
    if (_draggingSlot != null && _dragPos != null) {
      final piece = _tray[_draggingSlot!];
      if (piece != null) {
        final fullCell = _cellSpan * u;
        final cx = _dragPos!.dx * u;
        final cy = (_dragPos!.dy - _dragLift) * u;
        final startX = cx - (piece.width * fullCell) / 2;
        final startY = cy - (piece.height * fullCell) / 2;
        for (final (dr, dc) in piece.cells) {
          final r = Rect.fromLTWH(
            startX + dc * fullCell + u * 0.004,
            startY + dr * fullCell + u * 0.004,
            fullCell - u * 0.008,
            fullCell - u * 0.008,
          );
          _drawBlockTile(c, r, _gemColors[piece.colorIndex]);
        }
      }
    }

    // Draw floating score popups
    for (final pop in _popups) {
      final alpha = (pop.life / 0.85).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: pop.text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: alpha),
            fontSize: u * 0.055,
            fontWeight: FontWeight.w800,
            shadows: [
              Shadow(
                color: pop.color.withValues(alpha: alpha),
                blurRadius: u * 0.02,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        c,
        Offset(pop.x * u - tp.width / 2, pop.y * u - tp.height / 2),
      );
    }
  }

  void _drawBlockTile(Canvas c, Rect rect, Color color) {
    final radius = Radius.circular(rect.width * 0.16);
    c.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = color,
    );
    // Subtle top highlight bevel
    final highlight = Rect.fromLTWH(
      rect.left + rect.width * 0.12,
      rect.top + rect.height * 0.1,
      rect.width * 0.76,
      rect.height * 0.22,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(highlight, Radius.circular(rect.width * 0.08)),
      Paint()..color = Colors.white.withValues(alpha: 0.25),
    );
  }
}

