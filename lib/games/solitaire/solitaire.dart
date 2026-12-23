import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const solitaireSpec = GameSpec(
  'solitaire',
  'Solitaire',
  '🃏',
  'Klondike Solitaire — uncover cards, build descending stacks, and fill all 4 foundations.',
  {
    'Mode': ['Draw 1', 'Draw 3'],
  },
  Solitaire.new,
);

class PlayingCard {
  PlayingCard(this.suit, this.rank, {this.faceUp = false});

  final int suit; // 0:♠ 1:♥ 2:♣ 3:♦
  final int rank; // 1..13
  bool faceUp;

  bool get isRed => suit == 1 || suit == 3;

  String get rankText {
    switch (rank) {
      case 1:
        return 'A';
      case 11:
        return 'J';
      case 12:
        return 'Q';
      case 13:
        return 'K';
      default:
        return '$rank';
    }
  }

  String get suitSymbol => const ['♠', '♥', '♣', '♦'][suit];

  PlayingCard copy() => PlayingCard(suit, rank, faceUp: faceUp);
}

enum _PileZone { stock, waste, foundation, tableau }

class _CardRef {
  const _CardRef(this.zone, this.pileIndex, this.cardIndex);

  final _PileZone zone;
  final int pileIndex;
  final int cardIndex;

  @override
  bool operator ==(Object other) =>
      other is _CardRef &&
      other.zone == zone &&
      other.pileIndex == pileIndex &&
      other.cardIndex == cardIndex;

  @override
  int get hashCode => Object.hash(zone, pileIndex, cardIndex);
}

class _Snapshot {
  _Snapshot(
    this.stock,
    this.waste,
    this.foundations,
    this.tableau,
    this.score,
    this.moves,
  );

  final List<PlayingCard> stock;
  final List<PlayingCard> waste;
  final List<List<PlayingCard>> foundations;
  final List<List<PlayingCard>> tableau;
  final int score;
  final int moves;
}

class Solitaire extends Session with SavedRound {
  @override
  RoundData snapshot() {
    // The upper half of 0..103 denotes face-up cards.
    RoundData encode(_Snapshot s) => {
      'piles': [for (final pile in [s.stock, s.waste, ...s.foundations, ...s.tableau])
        [for (final card in pile) card.suit * 13 + card.rank - 1 + (card.faceUp ? 52 : 0)]],
      'score': s.score, 'moves': s.moves,
    };
    return {
      'history': _history.map(encode).toList(),
      'deal': encode(_Snapshot(_stock, _waste, _foundations, _tableau, _score, _moves)),
      if (_hint != null) 'hintTime': _hintTimer,
      if (_autoFinishing) 'auto': true,
    };
  }

  @override
  void restoreSnapshot(RoundData data) {
    _Snapshot decode(RoundData s) {
      final piles = [for (final pile in s['piles'] as List) savedInts(pile, max: 103)];
      final cards = piles.expand((pile) => pile);
      requireSave(piles.length == 13 && cards.length == 52 &&
          cards.map((c) => c % 52).toSet().length == 52);
      final deck = [for (final pile in piles)
          [for (final c in pile) PlayingCard(c % 52 ~/ 13, c % 13 + 1, faceUp: c >= 52)]];
      return _Snapshot(deck[0], deck[1], deck.sublist(2, 6), deck.sublist(6),
          savedInt(s['score']), savedInt(s['moves']));
    }
    final history = data['history'] as List;
    requireSave(history.length <= 200);
    _history.addAll(history.cast<RoundData>().map(decode));
    _applySnapshot(decode(data['deal'] as RoundData));
    if (data['hintTime'] != null) {
      _hintTimer = savedTime(data['hintTime']);
      if (_hintTimer > 0) _hint = _findBestHint();
    }
    if (data['auto'] == true) startAutoFinish();
  }

  Solitaire(super.options, super.prefs) : super(id: 'solitaire') {
    replay();
  }

  static const double _cardW = 0.86;
  static const double _cardH = 1.22;
  static const double _padX = 0.07;
  static const double _topY = 0.22;
  static const double _tabTopY = 1.78;

  final List<PlayingCard> _stock = [];
  final List<PlayingCard> _waste = [];
  final List<List<PlayingCard>> _foundations = List.generate(4, (_) => []);
  final List<List<PlayingCard>> _tableau = List.generate(7, (_) => []);
  final List<_Snapshot> _history = [];

  int _score = 0;
  int _moves = 0;
  _CardRef? _selection;
  _CardRef? _dragSource;
  Offset? _downPoint;
  (_CardRef, _CardRef)? _hint;
  double _hintTimer = 0.0;
  bool _autoFinishing = false;
  double _autoTimer = 0.0;

  bool get _drawThree => mode == 'Draw 3';

  @override
  int get columns => 7;

  @override
  int get rows => 10;

  @override
  double get aspect => columns / rows;

  @override
  bool get continuous => !finished && (_hintTimer > 0 || _autoFinishing);

  @override
  String get status => 'Score $_score · Moves $_moves';

  @override
  String get detail {
    final placed = _foundations.fold<int>(0, (sum, p) => sum + p.length);
    return 'Foundations $placed/52 · Stock ${_stock.length}';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        ('Undo', undo),
        ('Hint', showHint),
        if (_canAutoFinish && !_autoFinishing) ('Auto', startAutoFinish),
        ('New deal', replay),
      ];

  int get score => _score;
  int get moves => _moves;
  List<PlayingCard> get stockCards => List.unmodifiable(_stock);
  List<PlayingCard> get wasteCards => List.unmodifiable(_waste);
  List<List<PlayingCard>> get foundationPiles =>
      _foundations.map(List<PlayingCard>.unmodifiable).toList();
  List<List<PlayingCard>> get tableauPiles =>
      _tableau.map(List<PlayingCard>.unmodifiable).toList();

  bool get _canAutoFinish {
    if (finished || _stock.isNotEmpty || _waste.isNotEmpty) return false;
    for (final col in _tableau) {
      if (col.any((c) => !c.faceUp)) return false;
    }
    return _foundations.fold<int>(0, (sum, p) => sum + p.length) < 52;
  }

  /// Replaces piles for deterministic unit testing.
  void loadTestState({
    List<PlayingCard>? stock,
    List<PlayingCard>? waste,
    List<List<PlayingCard>>? foundations,
    List<List<PlayingCard>>? tableau,
  }) {
    _stock
      ..clear()
      ..addAll(stock ?? const []);
    _waste
      ..clear()
      ..addAll(waste ?? const []);
    for (int i = 0; i < 4; i++) {
      _foundations[i]
        ..clear()
        ..addAll(foundations != null && i < foundations.length
            ? foundations[i]
            : const []);
    }
    for (int i = 0; i < 7; i++) {
      _tableau[i]
        ..clear()
        ..addAll(
            tableau != null && i < tableau.length ? tableau[i] : const []);
    }
    _history.clear();
    _score = 0;
    _moves = 0;
    _selection = null;
    _hint = null;
    _autoFinishing = false;
    result = '';
  }

  @override
  void replay() {
    _stock.clear();
    _waste.clear();
    for (final f in _foundations) {
      f.clear();
    }
    for (final t in _tableau) {
      t.clear();
    }
    _history.clear();
    _score = 0;
    _moves = 0;
    _selection = null;
    _dragSource = null;
    _hint = null;
    _hintTimer = 0.0;
    _autoFinishing = false;
    result = '';

    final deck = <PlayingCard>[
      for (int s = 0; s < 4; s++)
        for (int r = 1; r <= 13; r++) PlayingCard(s, r),
    ]..shuffle(random);

    int cursor = 0;
    for (int col = 0; col < 7; col++) {
      for (int row = 0; row <= col; row++) {
        final card = deck[cursor++];
        card.faceUp = row == col;
        _tableau[col].add(card);
      }
    }
    while (cursor < deck.length) {
      _stock.add(deck[cursor++]);
    }
  }

  void _saveUndo() {
    if (_history.length >= 200) {
      _history.removeAt(0);
    }
    _history.add(
      _Snapshot(
        [for (final c in _stock) c.copy()],
        [for (final c in _waste) c.copy()],
        [
          for (final p in _foundations) [for (final c in p) c.copy()],
        ],
        [
          for (final p in _tableau) [for (final c in p) c.copy()],
        ],
        _score,
        _moves,
      ),
    );
  }

  void undo() {
    if (finished || _history.isEmpty) return;
    _autoFinishing = false;
    _applySnapshot(_history.removeLast());
  }

  void _applySnapshot(_Snapshot snap) {
    _stock
      ..clear()
      ..addAll(snap.stock);
    _waste
      ..clear()
      ..addAll(snap.waste);
    for (int i = 0; i < 4; i++) {
      _foundations[i]
        ..clear()
        ..addAll(snap.foundations[i]);
    }
    for (int i = 0; i < 7; i++) {
      _tableau[i]
        ..clear()
        ..addAll(snap.tableau[i]);
    }
    _score = snap.score;
    _moves = snap.moves;
    _selection = null;
    _hint = null;
  }

  /// Draws from stock or recycles waste into stock.
  void drawFromStock() {
    if (finished) return;
    _selection = null;
    _hint = null;
    if (_stock.isNotEmpty) {
      _saveUndo();
      final count = min(_drawThree ? 3 : 1, _stock.length);
      for (int i = 0; i < count; i++) {
        final card = _stock.removeLast();
        card.faceUp = true;
        _waste.add(card);
      }
      _moves += 1;
    } else if (_waste.isNotEmpty) {
      _saveUndo();
      while (_waste.isNotEmpty) {
        final card = _waste.removeLast();
        card.faceUp = false;
        _stock.add(card);
      }
      if (!_drawThree) {
        _score = max(0, _score - 20);
      }
      _moves += 1;
    }
  }

  bool canPlaceOnFoundation(PlayingCard card, int fIdx) {
    final pile = _foundations[fIdx];
    if (pile.isEmpty) return card.rank == 1;
    final top = pile.last;
    return top.suit == card.suit && card.rank == top.rank + 1;
  }

  bool canPlaceOnTableau(PlayingCard card, int col) {
    final pile = _tableau[col];
    if (pile.isEmpty) return card.rank == 13;
    final top = pile.last;
    return top.faceUp && card.isRed != top.isRed && card.rank == top.rank - 1;
  }

  /// Executes move from [_CardRef] [src] to destination pile ([dstZone], [dstPile]).
  bool _moveCards(_CardRef src, _PileZone dstZone, int dstPile) {
    if (finished) return false;
    final moving = <PlayingCard>[];

    if (src.zone == _PileZone.waste) {
      if (_waste.isEmpty) return false;
      moving.add(_waste.last);
    } else if (src.zone == _PileZone.foundation) {
      final pile = _foundations[src.pileIndex];
      if (pile.isEmpty) return false;
      moving.add(pile.last);
    } else if (src.zone == _PileZone.tableau) {
      final pile = _tableau[src.pileIndex];
      if (src.cardIndex < 0 || src.cardIndex >= pile.length) return false;
      if (!pile[src.cardIndex].faceUp) return false;
      moving.addAll(pile.sublist(src.cardIndex));
    } else {
      return false;
    }

    if (moving.isEmpty) return false;
    if (src.zone == dstZone && src.pileIndex == dstPile) return false;

    if (dstZone == _PileZone.foundation) {
      if (moving.length != 1) return false;
      if (!canPlaceOnFoundation(moving.first, dstPile)) return false;
    } else if (dstZone == _PileZone.tableau) {
      if (!canPlaceOnTableau(moving.first, dstPile)) return false;
    } else {
      return false;
    }

    _saveUndo();
    _hint = null;

    // Remove from source
    if (src.zone == _PileZone.waste) {
      _waste.removeLast();
    } else if (src.zone == _PileZone.foundation) {
      _foundations[src.pileIndex].removeLast();
      _score = max(0, _score - 15);
    } else if (src.zone == _PileZone.tableau) {
      final pile = _tableau[src.pileIndex];
      pile.removeRange(src.cardIndex, pile.length);
      if (pile.isNotEmpty && !pile.last.faceUp) {
        pile.last.faceUp = true;
        _score += 5;
      }
    }

    // Add to destination
    if (dstZone == _PileZone.foundation) {
      _foundations[dstPile].add(moving.first);
      _score += 10;
    } else {
      _tableau[dstPile].addAll(moving);
      if (src.zone == _PileZone.waste) {
        _score += 5;
      }
    }

    _moves += 1;
    _selection = null;
    _checkWin();
    return true;
  }

  /// Tries sending a selected card/stack to a Foundation first, then a Tableau pile.
  bool _smartMove(_CardRef src) {
    // Only single top cards can move to Foundation
    final bool isTopSingle;
    if (src.zone == _PileZone.waste && _waste.isNotEmpty) {
      isTopSingle = true;
    } else if (src.zone == _PileZone.tableau) {
      final pile = _tableau[src.pileIndex];
      isTopSingle = src.cardIndex == pile.length - 1;
    } else {
      isTopSingle = false;
    }

    if (isTopSingle) {
      for (int f = 0; f < 4; f++) {
        if (_moveCards(src, _PileZone.foundation, f)) return true;
      }
    }

    for (int col = 0; col < 7; col++) {
      if (src.zone == _PileZone.tableau && src.pileIndex == col) continue;
      if (_moveCards(src, _PileZone.tableau, col)) return true;
    }
    return false;
  }

  @override
  bool get canOfferHint => !_autoFinishing && !finished && _findBestHint() != null;

  void showHint() {
    if (finished) return;
    _hint = _findBestHint();
    if (_hint != null) {
      _hintTimer = 2.2;
    }
  }

  (_CardRef, _CardRef)? _findBestHint() {
    // 1. Top waste or tableau card -> Foundation
    if (_waste.isNotEmpty) {
      final w = _waste.last;
      for (int f = 0; f < 4; f++) {
        if (canPlaceOnFoundation(w, f)) {
          return (
            _CardRef(_PileZone.waste, 0, _waste.length - 1),
            _CardRef(_PileZone.foundation, f, _foundations[f].length),
          );
        }
      }
    }
    for (int col = 0; col < 7; col++) {
      final pile = _tableau[col];
      if (pile.isEmpty) continue;
      for (int f = 0; f < 4; f++) {
        if (canPlaceOnFoundation(pile.last, f)) {
          return (
            _CardRef(_PileZone.tableau, col, pile.length - 1),
            _CardRef(_PileZone.foundation, f, _foundations[f].length),
          );
        }
      }
    }
    // 2. Tableau stack uncovering a face-down card or filling empty col cleanly
    for (int col = 0; col < 7; col++) {
      final pile = _tableau[col];
      final firstFaceUp = pile.indexWhere((c) => c.faceUp);
      if (firstFaceUp == -1) continue;
      final card = pile[firstFaceUp];
      if (card.rank == 13 && firstFaceUp == 0) continue; // Don't bounce base K
      for (int dst = 0; dst < 7; dst++) {
        if (dst == col) continue;
        if (canPlaceOnTableau(card, dst)) {
          return (
            _CardRef(_PileZone.tableau, col, firstFaceUp),
            _CardRef(_PileZone.tableau, dst, _tableau[dst].length),
          );
        }
      }
    }
    // 3. Waste -> Tableau
    if (_waste.isNotEmpty) {
      final w = _waste.last;
      for (int dst = 0; dst < 7; dst++) {
        if (canPlaceOnTableau(w, dst)) {
          return (
            _CardRef(_PileZone.waste, 0, _waste.length - 1),
            _CardRef(_PileZone.tableau, dst, _tableau[dst].length),
          );
        }
      }
    }
    // 4. Suggest tapping stock if available
    if (_stock.isNotEmpty || _waste.isNotEmpty) {
      return (
        const _CardRef(_PileZone.stock, 0, 0),
        const _CardRef(_PileZone.waste, 0, 0),
      );
    }
    return null;
  }

  void startAutoFinish() {
    if (_canAutoFinish) {
      _autoFinishing = true;
      _autoTimer = 0.0;
    }
  }

  void _checkWin() {
    final placed = _foundations.fold<int>(0, (sum, p) => sum + p.length);
    if (placed == 52) {
      _autoFinishing = false;
      result = 'You won!';
      record(_score);
    }
  }

  @override
  void tick(double dt) {
    if (finished) return;
    if (_hintTimer > 0) {
      _hintTimer = max(0.0, _hintTimer - dt);
      if (_hintTimer == 0) _hint = null;
    }
    if (_autoFinishing) {
      _autoTimer += dt;
      if (_autoTimer >= 0.06) {
        _autoTimer = 0.0;
        bool movedOne = false;
        // Pick lowest-rank playable card so foundations grow evenly
        int bestCol = -1;
        int bestFoundation = -1;
        int lowestRank = 99;
        for (int col = 0; col < 7; col++) {
          final pile = _tableau[col];
          if (pile.isEmpty) continue;
          final top = pile.last;
          for (int f = 0; f < 4; f++) {
            if (canPlaceOnFoundation(top, f) && top.rank < lowestRank) {
              lowestRank = top.rank;
              bestCol = col;
              bestFoundation = f;
            }
          }
        }
        if (bestCol != -1) {
          movedOne = _moveCards(
            _CardRef(_PileZone.tableau, bestCol, _tableau[bestCol].length - 1),
            _PileZone.foundation,
            bestFoundation,
          );
        }
        if (!movedOne) {
          _autoFinishing = false;
        }
      }
    }
  }

  List<double> _tableauCardYs(int col) {
    final pile = _tableau[col];
    if (pile.isEmpty) return const [];
    final ys = <double>[];
    final downCount = pile.where((c) => !c.faceUp).length;
    final upCount = max(1, pile.length - downCount - 1);
    const downStep = 0.22;
    const maxBottom = 9.75;
    final availForUp = maxBottom - _tabTopY - _cardH - downCount * downStep;
    final upStep = min(0.46, availForUp / upCount);
    double y = _tabTopY;
    for (int i = 0; i < pile.length; i++) {
      ys.add(y);
      y += pile[i].faceUp ? upStep : downStep;
    }
    return ys;
  }

  Rect _slotRect(int col, double y) => Rect.fromLTWH(col + _padX, y, _cardW, _cardH);

  _CardRef? _hitTest(Offset p, {bool destinationMode = false}) {
    final pt = Offset(p.dx * columns, p.dy * rows);

    // Stock
    if (!destinationMode && _slotRect(0, _topY).inflate(0.05).contains(pt)) {
      return const _CardRef(_PileZone.stock, 0, 0);
    }

    // Waste (fanned area up to +0.36 in Draw 3)
    if (!destinationMode) {
      final fanRight = _drawThree && _waste.length > 1 ? 0.34 : 0.0;
      final wasteHit = Rect.fromLTWH(1 + _padX, _topY, _cardW + fanRight, _cardH)
          .inflate(0.04);
      if (wasteHit.contains(pt) && _waste.isNotEmpty) {
        return _CardRef(_PileZone.waste, 0, _waste.length - 1);
      }
    }

    // Foundations
    for (int f = 0; f < 4; f++) {
      if (_slotRect(3 + f, _topY).inflate(0.05).contains(pt)) {
        return _CardRef(
          _PileZone.foundation,
          f,
          max(0, _foundations[f].length - 1),
        );
      }
    }

    // Tableau columns
    for (int col = 0; col < 7; col++) {
      if (pt.dx < col || pt.dx > col + 1) continue;
      final pile = _tableau[col];
      if (pile.isEmpty) {
        if (_slotRect(col, _tabTopY).inflate(0.05).contains(pt) ||
            (pt.dy >= _tabTopY - 0.1 && pt.dy <= 9.9)) {
          return _CardRef(_PileZone.tableau, col, 0);
        }
        continue;
      }
      if (destinationMode) {
        if (pt.dy >= _tabTopY - 0.1) {
          return _CardRef(_PileZone.tableau, col, pile.length - 1);
        }
        continue;
      }
      final ys = _tableauCardYs(col);
      for (int i = pile.length - 1; i >= 0; i--) {
        final rect = _slotRect(col, ys[i]);
        if (rect.contains(pt)) {
          if (pile[i].faceUp) {
            return _CardRef(_PileZone.tableau, col, i);
          }
          return null;
        }
      }
    }
    return null;
  }

  @override
  void down(Offset p) {
    if (finished || _autoFinishing) return;
    _downPoint = p;
    final hit = _hitTest(p);
    if (hit != null &&
        hit.zone != _PileZone.stock &&
        !(hit.zone == _PileZone.tableau && _tableau[hit.pileIndex].isEmpty)) {
      _dragSource = hit;
    } else {
      _dragSource = null;
    }
  }

  @override
  void up(Offset p, Offset d) {
    if (finished || _autoFinishing) return;
    final srcDrag = _dragSource;
    _dragSource = null;

    // Drag-and-drop move if user dragged meaningfully
    if (d.distance > 0.045 && srcDrag != null && _downPoint != null) {
      final target = _hitTest(p, destinationMode: true);
      if (target != null &&
          (target.zone == _PileZone.foundation ||
              target.zone == _PileZone.tableau)) {
        if (_moveCards(srcDrag, target.zone, target.pileIndex)) {
          return;
        }
      }
    }

    // Otherwise handle tap
    final hit = _hitTest(p);
    if (hit == null) {
      _selection = null;
      return;
    }
    if (hit.zone == _PileZone.stock) {
      drawFromStock();
      return;
    }

    if (_selection != null) {
      if (_selection == hit) {
        // Double-tap on already selected card -> smart move!
        final sel = _selection!;
        _selection = null;
        _smartMove(sel);
        return;
      }
      if ((hit.zone == _PileZone.foundation || hit.zone == _PileZone.tableau) &&
          _moveCards(_selection!, hit.zone, hit.pileIndex)) {
        return;
      }
    }

    // Select tapped card if playable
    final hasCard = (hit.zone == _PileZone.waste && _waste.isNotEmpty) ||
        (hit.zone == _PileZone.foundation &&
            _foundations[hit.pileIndex].isNotEmpty) ||
        (hit.zone == _PileZone.tableau &&
            _tableau[hit.pileIndex].isNotEmpty);
    _selection = hasCard ? hit : null;
  }

  @override
  void cancel() {
    _dragSource = null;
  }

  @override
  void draw(Canvas c, Size s) {
    final unit = s.width / columns;
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0F4C3A));

    // Subtle felt vignette center highlight
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF176B52).withValues(alpha: 0.45),
            const Color(0xFF0B3A2C).withValues(alpha: 0.8),
          ],
          radius: 0.9,
        ).createShader(Offset.zero & s),
    );

    // 1. Stock slot
    final stockRect = _scale(_slotRect(0, _topY), unit);
    if (_stock.isNotEmpty) {
      _drawCardBack(c, stockRect, unit);
    } else {
      _drawEmptySlot(c, stockRect, unit, label: '↻');
    }
    if (_hint != null && _hint!.$1.zone == _PileZone.stock) {
      _drawHighlight(c, stockRect, const Color(0xFFFFD166), unit);
    }

    // 2. Waste slot
    final wasteBase = _slotRect(1, _topY);
    if (_waste.isEmpty) {
      _drawEmptySlot(c, _scale(wasteBase, unit), unit);
    } else {
      final showCount = _drawThree ? min(3, _waste.length) : 1;
      final startIdx = _waste.length - showCount;
      for (int i = 0; i < showCount; i++) {
        final offsetX = _drawThree ? i * 0.16 : 0.0;
        final rect = _scale(wasteBase.shift(Offset(offsetX, 0)), unit);
        final card = _waste[startIdx + i];
        final isTop = i == showCount - 1;
        _drawCardFace(c, rect, card, unit);
        if (isTop &&
            _selection != null &&
            _selection!.zone == _PileZone.waste) {
          _drawHighlight(c, rect, const Color(0xFFFFD166), unit);
        }
        if (isTop && _hint != null && _hint!.$1.zone == _PileZone.waste) {
          _drawHighlight(c, rect, const Color(0xFF06D6A0), unit);
        }
      }
    }

    // 3. Foundations
    const fSymbols = ['♠', '♥', '♣', '♦'];
    for (int f = 0; f < 4; f++) {
      final rect = _scale(_slotRect(3 + f, _topY), unit);
      final pile = _foundations[f];
      if (pile.isEmpty) {
        _drawEmptySlot(c, rect, unit, label: fSymbols[f]);
      } else {
        _drawCardFace(c, rect, pile.last, unit);
      }
      if (_selection != null &&
          _selection!.zone == _PileZone.foundation &&
          _selection!.pileIndex == f) {
        _drawHighlight(c, rect, const Color(0xFFFFD166), unit);
      }
      if (_hint != null &&
          _hint!.$2.zone == _PileZone.foundation &&
          _hint!.$2.pileIndex == f) {
        _drawHighlight(c, rect, const Color(0xFF06D6A0), unit);
      }
    }

    // 4. Tableau
    for (int col = 0; col < 7; col++) {
      final pile = _tableau[col];
      final baseRect = _scale(_slotRect(col, _tabTopY), unit);
      if (pile.isEmpty) {
        _drawEmptySlot(c, baseRect, unit, label: 'K');
        if (_hint != null &&
            _hint!.$2.zone == _PileZone.tableau &&
            _hint!.$2.pileIndex == col) {
          _drawHighlight(c, baseRect, const Color(0xFF06D6A0), unit);
        }
        continue;
      }
      final ys = _tableauCardYs(col);
      for (int i = 0; i < pile.length; i++) {
        final rect = _scale(_slotRect(col, ys[i]), unit);
        final card = pile[i];
        if (card.faceUp) {
          _drawCardFace(c, rect, card, unit);
        } else {
          _drawCardBack(c, rect, unit);
        }
        if (_selection != null &&
            _selection!.zone == _PileZone.tableau &&
            _selection!.pileIndex == col &&
            i >= _selection!.cardIndex) {
          _drawHighlight(c, rect, const Color(0xFFFFD166), unit);
        }
        if (_hint != null &&
            ((_hint!.$1.zone == _PileZone.tableau &&
                    _hint!.$1.pileIndex == col &&
                    i == _hint!.$1.cardIndex) ||
                (_hint!.$2.zone == _PileZone.tableau &&
                    _hint!.$2.pileIndex == col &&
                    i == pile.length - 1))) {
          _drawHighlight(c, rect, const Color(0xFF06D6A0), unit);
        }
      }
    }
  }

  Rect _scale(Rect r, double u) =>
      Rect.fromLTWH(r.left * u, r.top * u, r.width * u, r.height * u);

  void _drawEmptySlot(Canvas c, Rect rect, double unit, {String? label}) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(unit * 0.09));
    c.drawRRect(
      rr,
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );
    c.drawRRect(
      rr,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, unit * 0.02),
    );
    if (label != null) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.35),
            fontSize: rect.width * 0.42,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        c,
        Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
      );
    }
  }

  void _drawCardBack(Canvas c, Rect rect, double unit) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(unit * 0.09));
    c.drawRRect(rr, Paint()..color = const Color(0xFF1D4ED8));
    c.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(rect.width * 0.09),
        Radius.circular(unit * 0.06),
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, unit * 0.02),
    );
    c.drawRRect(
      rr,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, unit * 0.02),
    );
  }

  void _drawCardFace(Canvas c, Rect rect, PlayingCard card, double unit) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(unit * 0.09));
    // Soft shadow
    c.drawRRect(
      rr.shift(Offset(0, unit * 0.02)),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );
    // Card paper
    c.drawRRect(rr, Paint()..color = const Color(0xFFFAFAFA));
    c.drawRRect(
      rr,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, unit * 0.018),
    );

    final ink = card.isRed ? const Color(0xFFDC2626) : const Color(0xFF111827);
    final cornerFont = rect.width * 0.28;

    // Top-left rank + suit so stacked cards remain completely legible!
    final topText = TextPainter(
      text: TextSpan(
        text: '${card.rankText}${card.suitSymbol}',
        style: TextStyle(
          color: ink,
          fontSize: cornerFont,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    topText.paint(
      c,
      Offset(rect.left + rect.width * 0.09, rect.top + rect.height * 0.05),
    );

    // Center suit pip
    final pip = TextPainter(
      text: TextSpan(
        text: card.suitSymbol,
        style: TextStyle(
          color: ink.withValues(alpha: 0.9),
          fontSize: rect.width * 0.44,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    pip.paint(
      c,
      Offset(
        rect.center.dx - pip.width / 2,
        rect.center.dy - pip.height / 2 + rect.height * 0.07,
      ),
    );
  }

  void _drawHighlight(Canvas c, Rect rect, Color color, double unit) {
    c.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(unit * 0.09)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(2.0, unit * 0.045),
    );
  }
}

