import '../../services/coin_wallet.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const skyDashSpec = GameSpec(
  'sky_dash',
  'Sky Dash',
  '🐦',
  'Tap to flap through sky gates, grab golden coins, and beat your distance record.',
  {
    'Mode': ['Classic', 'Turbo'],
  },
  SkyDash.new,
);

class _PipeGate {
  _PipeGate(this.x, this.gapY, this.gapHeight, {this.hasCoin = false, this.coinY = 0.5});

  double x;
  final double gapY;
  final double gapHeight;
  bool scored = false;
  bool hasCoin;
  final double coinY;
}

class SkyDash extends Session with RewardedContinue {
  SkyDash(super.options, super.prefs) : super(id: 'sky_dash') {
    replay();
  }

  static const double _birdX = 0.28;
  static const double _birdR = 0.036;
  static const double _pipeW = 0.13;
  static const double _groundY = 0.90;

  final List<_PipeGate> _pipes = [];
  bool _started = false;
  double _birdY = 0.45;
  double _vy = 0.0;
  double _time = 0.0;
  double _groundScroll = 0.0;
  int _score = 0;
  int _coins = 0;

  @override
  String get continueDescription => 'Keep your score and coins. Tap to fly again.';

  @override
  void restoreForContinue() {
    _pipes.removeWhere((gate) => gate.scored);
    if (_pipes.isEmpty) _spawnGate(1.12);
    final approach = max(0.0, 1.12 - _pipes.first.x);
    for (final gate in _pipes) {
      gate.x += approach;
    }
    _started = false;
    _birdY = .45;
    _vy = 0;
  }

  bool get _isTurbo => mode == 'Turbo';

  double get _gravity => _isTurbo ? 2.25 : 1.85;
  double get _flapImpulse => _isTurbo ? -0.68 : -0.60;
  double get _speed {
    final base = _isTurbo ? 0.50 : 0.37;
    return min(base + _score * 0.004, _isTurbo ? 0.72 : 0.58);
  }

  @override
  int get columns => 1;

  @override
  double get aspect => 0.72;

  @override
  bool get continuous => !finished;

  @override
  String get status => 'Score $_score';

  @override
  String get detail {
    final peak = max(best, _score);
    final prompt = _started ? 'Coins $_coins' : 'Tap to fly';
    return '$prompt · Best $peak';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        ('Restart', replay),
      ];

  int get score => _score;
  int get coins => _coins;
  bool get started => _started;
  double get birdY => _birdY;

  @override
  void replay() {
    resetContinue();
    _pipes.clear();
    _started = false;
    _birdY = 0.45;
    _vy = 0.0;
    _time = 0.0;
    _groundScroll = 0.0;
    _score = 0;
    _coins = 0;
    result = '';
    _spawnGate(1.12);
    _spawnGate(1.68);
  }

  void _spawnGate(double x) {
    final baseGap = _isTurbo ? 0.23 : 0.26;
    final shrink = min(0.05, _score * 0.0012);
    final gapH = baseGap - shrink;
    final minY = 0.16 + gapH / 2;
    final maxY = _groundY - 0.12 - gapH / 2;
    final gapY = minY + random.nextDouble() * (maxY - minY);
    final coin = random.nextDouble() < 0.65;
    final coinOffset = (random.nextDouble() - 0.5) * gapH * 0.35;
    _pipes.add(
      _PipeGate(
        x,
        gapY,
        gapH,
        hasCoin: coin,
        coinY: gapY + coinOffset,
      ),
    );
  }

  void flap() {
    if (finished) return;
    _started = true;
    _vy = _flapImpulse;
  }

  @override
  void down(Offset p) {
    flap();
  }

  @override
  void tick(double dt) {
    if (finished) return;
    final step = dt.clamp(0.0, 0.05);
    _time += step;
    _groundScroll = (_groundScroll + step * _speed) % 1.0;

    if (!_started) {
      _birdY = 0.45 + sin(_time * 4.5) * 0.018;
      return;
    }

    _vy += _gravity * step;
    _birdY += _vy * step;
    if (_birdY < _birdR) {
      _birdY = _birdR;
      _vy = 0;
    }

    final moveX = _speed * step;
    for (final pipe in _pipes) {
      pipe.x -= moveX;
      if (!pipe.scored && pipe.x + _pipeW / 2 < _birdX) {
        pipe.scored = true;
        _score += 1;
        record(_score);
      }
      if (pipe.hasCoin) {
        final cx = pipe.x + _pipeW / 2;
        final cy = pipe.coinY;
        final dx = (_birdX - cx);
        final dy = (_birdY - cy) * (1 / aspect);
        if (dx * dx + dy * dy < (_birdR * 1.45) * (_birdR * 1.45)) {
          pipe.hasCoin = false;
          _coins += 1;
          CoinWallet.instance.credit(1);
          _score += 2;
          record(_score);
        }
      }
    }

    _pipes.removeWhere((p) => p.x + _pipeW < -0.1);
    while (_pipes.isEmpty || _pipes.last.x < 1.15) {
      final nextX = _pipes.isEmpty ? 1.15 : _pipes.last.x + 0.56;
      _spawnGate(nextX);
    }

    // Check ground & pipe collisions (slightly forgiving hitbox)
    final hitR = _birdR * 0.72;
    if (_birdY + hitR >= _groundY) {
      _birdY = _groundY - hitR;
      _gameOver();
      return;
    }

    for (final pipe in _pipes) {
      final topBottom = pipe.gapY - pipe.gapHeight / 2;
      final bottomTop = pipe.gapY + pipe.gapHeight / 2;
      final inX = _birdX + hitR > pipe.x && _birdX - hitR < pipe.x + _pipeW;
      if (inX && (_birdY - hitR < topBottom || _birdY + hitR > bottomTop)) {
        _gameOver();
        return;
      }
    }
  }

  void _gameOver() {
    result = 'Crashed!';
    record(_score);
  }

  @override
  void draw(Canvas c, Size s) {
    final w = s.width;
    final h = s.height;

    // Sky gradient
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0284C7), Color(0xFF7DD3FC), Color(0xFFE0F2FE)],
        ).createShader(Offset.zero & s),
    );

    // Distant soft clouds
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.75);
    for (int i = 0; i < 4; i++) {
      final cx = (((i * 0.34 - _groundScroll * 0.25) % 1.3) + 1.3) % 1.3 - 0.15;
      final cy = 0.14 + (i % 2) * 0.11;
      c.drawCircle(Offset(cx * w, cy * h), w * 0.08, cloudPaint);
      c.drawCircle(Offset((cx + 0.05) * w, (cy - 0.02) * h), w * 0.065, cloudPaint);
      c.drawCircle(Offset((cx - 0.05) * w, (cy + 0.01) * h), w * 0.055, cloudPaint);
    }

    // Distant hills
    final hillPaint = Paint()..color = const Color(0xFF34D399).withValues(alpha: 0.45);
    for (int i = 0; i < 4; i++) {
      final hx = (((i * 0.4 - _groundScroll * 0.4) % 1.4) + 1.4) % 1.4 - 0.2;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(hx * w, _groundY * h),
          width: w * 0.55,
          height: h * 0.22,
        ),
        hillPaint,
      );
    }

    // Pipes & coins
    for (final pipe in _pipes) {
      final px = pipe.x * w;
      final pw = _pipeW * w;
      final topH = (pipe.gapY - pipe.gapHeight / 2) * h;
      final botY = (pipe.gapY + pipe.gapHeight / 2) * h;
      final botH = (_groundY * h) - botY;

      _drawPipe(c, Rect.fromLTWH(px, 0, pw, topH), capAtBottom: true);
      _drawPipe(c, Rect.fromLTWH(px, botY, pw, botH), capAtBottom: false);

      if (pipe.hasCoin) {
        final cc = Offset((pipe.x + _pipeW / 2) * w, pipe.coinY * h);
        final cr = w * 0.032;
        c.drawCircle(cc, cr, Paint()..color = const Color(0xFFF59E0B));
        c.drawCircle(cc, cr * 0.72, Paint()..color = const Color(0xFFFDE047));
        c.drawCircle(
          cc,
          cr,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }

    // Scrolling turf & earth ground
    final groundRect = Rect.fromLTWH(0, _groundY * h, w, (1 - _groundY) * h);
    c.drawRect(groundRect, Paint()..color = const Color(0xFFB45309));
    c.drawRect(
      Rect.fromLTWH(0, _groundY * h, w, h * 0.025),
      Paint()..color = const Color(0xFF16A34A),
    );
    // Diagonal ground stripes
    final stripePaint = Paint()..color = const Color(0xFF22C55E);
    const stripeCount = 10;
    for (int i = -1; i <= stripeCount; i++) {
      final sx = ((i / stripeCount - (_groundScroll * 1.0) % (1 / stripeCount)) * w);
      c.drawRect(
        Rect.fromLTWH(sx, _groundY * h, w * 0.05, h * 0.022),
        stripePaint,
      );
    }

    // Bird
    final birdCenter = Offset(_birdX * w, _birdY * h);
    final br = _birdR * w;
    final tilt = (_vy * 0.9).clamp(-0.45, 0.75);

    c.save();
    c.translate(birdCenter.dx, birdCenter.dy);
    c.rotate(tilt);

    // Body
    c.drawOval(
      Rect.fromCenter(center: Offset.zero, width: br * 2.2, height: br * 1.85),
      Paint()..color = _isTurbo ? const Color(0xFFEF476F) : const Color(0xFFFACC15),
    );
    // Wing
    final wingY = sin(_time * 18) * br * 0.16;
    c.drawOval(
      Rect.fromCenter(
        center: Offset(-br * 0.25, br * 0.1 + wingY),
        width: br * 1.05,
        height: br * 0.72,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
    // Eye
    c.drawCircle(Offset(br * 0.48, -br * 0.28), br * 0.34, Paint()..color = Colors.white);
    c.drawCircle(Offset(br * 0.58, -br * 0.28), br * 0.16, Paint()..color = const Color(0xFF0F172A));
    // Beak
    final beak = Path()
      ..moveTo(br * 0.9, -br * 0.05)
      ..lineTo(br * 1.48, br * 0.15)
      ..lineTo(br * 0.9, br * 0.38)
      ..close();
    c.drawPath(beak, Paint()..color = const Color(0xFFF97316));
    c.restore();

    // Prompt overlay before first tap
    if (!_started && !finished) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'TAP TO FLY',
          style: TextStyle(
            color: Colors.white,
            fontSize: w * 0.068,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.4,
            shadows: const [
              Shadow(color: Color(0xAA0F172A), blurRadius: 8, offset: Offset(0, 2)),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset(w * 0.5 - tp.width / 2, h * 0.28));
    }
  }

  void _drawPipe(Canvas c, Rect r, {required bool capAtBottom}) {
    if (r.height <= 0) return;
    c.drawRect(r, Paint()..color = const Color(0xFF16A34A));
    // Vertical pipe highlight
    c.drawRect(
      Rect.fromLTWH(r.left + r.width * 0.16, r.top, r.width * 0.18, r.height),
      Paint()..color = const Color(0xFF4ADE80).withValues(alpha: 0.45),
    );
    // Pipe rim cap
    final capH = min(r.height, r.width * 0.34);
    final capY = capAtBottom ? r.bottom - capH : r.top;
    final capRect = Rect.fromLTWH(
      r.left - r.width * 0.08,
      capY,
      r.width * 1.16,
      capH,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(capRect, Radius.circular(r.width * 0.08)),
      Paint()..color = const Color(0xFF15803D),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(capRect, Radius.circular(r.width * 0.08)),
      Paint()
        ..color = const Color(0xFF052E16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }
}

