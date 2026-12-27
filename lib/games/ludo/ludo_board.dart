// ludo_board.dart
//
// Renders the physical board (grid, colored yards, safe stars, home
// stretches, center triangles) with a CustomPainter, then overlays
// animated, tappable coin widgets positioned from `LudoPaths`.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'ludo_models.dart';
import 'ludo_controller.dart';
import 'ludo_motion.dart';

const int kGridSize = 15;

const Map<PlayerColorEnum, Color> kPlayerColors = {
  PlayerColorEnum.red: Color(0xFFE53935),
  PlayerColorEnum.green: Color(0xFF43A047),
  PlayerColorEnum.yellow: Color(0xFFFDD835),
  PlayerColorEnum.blue: Color(0xFF1E88E5),
};

class LudoBoard extends StatelessWidget {
  const LudoBoard({
    super.key,
    required this.controller,
    required this.boardSize,
    required this.onCoinTap,
    this.motion,
    this.progress = kAlwaysCompleteAnimation,
  });

  final LudoController controller;
  final double boardSize;
  final void Function(LudoCoin coin) onCoinTap;
  final LudoMotion? motion;
  final Animation<double> progress;

  double get _cell => boardSize / kGridSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: boardSize,
      height: boardSize,
      child: Stack(
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(boardSize),
              painter: _BoardPainter(),
            ),
          ),
          ..._buildCoins(),
        ],
      ),
    );
  }

  List<Widget> _buildCoins() {
    final layout = motion?.end ?? LudoLayout(controller);
    final coins = <Widget>[];
    final playable = <Widget>[];
    final movers = <Widget>[];
    final returning = <Widget>[];

    // Coins of the same color on one square have the same legal destination.
    // Give that square one tap target, independent of the stack's paint order.
    final targets = <Offset, LudoCoin>{};
    if (motion == null && controller.status == GameStatus.moving) {
      for (final coin in controller.currentPlayer.coins) {
        if (controller.validMoveCoinIds.contains(coin.id)) {
          targets.putIfAbsent(LudoLayout.centerOf(coin), () => coin);
        }
      }
    }

    layout.positions.forEach((coin, position) {
      final center = LudoLayout.centerOf(coin);
      final path = motion?.paths[coin];
      final movable = targets[center] == coin;
      final piece = SizedBox.square(
        key: ValueKey(coin.id),
        dimension: _cell * .8,
        child: _CoinWidget(
          coin: coin,
          cellSize: _cell,
          isMovable: movable,
        ),
      );
      // The visual spread of a stack never shifts its square's hit area.
      Widget placeAt(Offset point, Widget? child) => Transform.translate(
        offset: (point - center) * _cell,
        child: child,
      );
      final face = Center(
        child: path == null
            ? placeAt(position.center, piece)
            : AnimatedBuilder(
                animation: progress,
                child: piece,
                builder: (context, child) =>
                    placeAt(path.transform(progress.value), child),
              ),
      );
      final List<Widget> layer;
      if (path != null) {
        layer = coin.isAtBase ? returning : movers;
      } else {
        layer = movable ? playable : coins;
      }
      final canTap = movable && !controller.isCurrentPlayerBot;
      layer.add(
        Positioned.fromRect(
          key: ObjectKey(coin),
          rect: Rect.fromCenter(
            center: center * _cell,
            width: _cell,
            height: _cell,
          ),
          child: IgnorePointer(
            ignoring: !canTap,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: canTap ? () => onCoinTap(coin) : null,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: movable
                      ? Border.all(color: Colors.white, width: 2)
                      : null,
                ),
                child: face,
              ),
            ),
          ),
        ),
      );
    });
    return [...coins, ...playable, ...movers, ...returning];
  }
}

class _CoinWidget extends StatelessWidget {
  const _CoinWidget({
    required this.coin,
    required this.cellSize,
    required this.isMovable,
  });

  final LudoCoin coin;
  final double cellSize;
  final bool isMovable;

  @override
  Widget build(BuildContext context) {
    final color = kPlayerColors[coin.color]!;
    return AnimatedScale(
      scale: isMovable ? 1.12 : 1.0,
      duration: const Duration(milliseconds: 250),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: isMovable ? 6 : 3,
              offset: const Offset(0, 2),
            ),
            if (isMovable)
              BoxShadow(
                color: color.withValues(alpha: 0.9),
                blurRadius: 10,
                spreadRadius: 1,
              ),
          ],
        ),
        child: Center(
          child: Container(
            width: cellSize * 0.28,
            height: cellSize * 0.28,
            decoration: const BoxDecoration(
              color: Colors.white24,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / kGridSize;
    final bg = Paint()..color = Colors.white;
    canvas.drawRect(Offset.zero & size, bg);

    _paintYards(canvas, cell);
    _paintTrackGrid(canvas, cell);
    _paintHomeStretches(canvas, cell);
    _paintCenterTriangles(canvas, cell, size);
    _paintSafeStars(canvas, cell);
    _paintOuterBorder(canvas, size);
  }

  void _paintYards(Canvas canvas, double cell) {
    final rects = {
      PlayerColorEnum.red: const Rect.fromLTWH(0, 0, 6, 6),
      PlayerColorEnum.green: const Rect.fromLTWH(9, 0, 6, 6),
      PlayerColorEnum.yellow: const Rect.fromLTWH(9, 9, 6, 6),
      PlayerColorEnum.blue: const Rect.fromLTWH(0, 9, 6, 6),
    };
    rects.forEach((color, r) {
      final rect = Rect.fromLTWH(
        r.left * cell, r.top * cell, r.width * cell, r.height * cell,
      );
      final paint = Paint()..color = kPlayerColors[color]!;
      canvas.drawRect(rect, paint);

      // Inner white square holding the 4 base slots.
      final inset = cell * 1.0;
      final innerRect = Rect.fromLTWH(
        rect.left + inset, rect.top + inset,
        rect.width - inset * 2, rect.height - inset * 2,
      );
      final innerPaint = Paint()..color = Colors.white;
      canvas.drawRRect(
        RRect.fromRectAndRadius(innerRect, Radius.circular(cell * 0.4)),
        innerPaint,
      );
    });
  }

  void _paintTrackGrid(Canvas canvas, double cell) {
    final gridPaint = Paint()
      ..color = Colors.grey.shade400
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final fillPaint = Paint()..color = Colors.white;

    for (var row = 0; row < kGridSize; row++) {
      for (var col = 0; col < kGridSize; col++) {
        final inCross = (col >= 6 && col <= 8) || (row >= 6 && row <= 8);
        if (!inCross) continue; // corners handled by yards / already white
        final rect = Rect.fromLTWH(col * cell, row * cell, cell, cell);
        canvas.drawRect(rect, fillPaint);
        canvas.drawRect(rect, gridPaint);
      }
    }

    // Color the entry squares (start squares) in their player color for
    // clarity, matching the reference board.
    final starts = {
      PlayerColorEnum.red: const [1, 6],
      PlayerColorEnum.green: const [8, 1],
      PlayerColorEnum.yellow: const [13, 8],
      PlayerColorEnum.blue: const [6, 13],
    };
    starts.forEach((color, pos) {
      final rect = Rect.fromLTWH(
        pos[0] * cell, pos[1] * cell, cell, cell,
      );
      canvas.drawRect(rect, Paint()..color = kPlayerColors[color]!.withValues(alpha: 0.55));
      canvas.drawRect(rect, gridPaint);
    });
  }

  void _paintHomeStretches(Canvas canvas, double cell) {
    void paintRun(PlayerColorEnum color, List<List<int>> cells) {
      final paint = Paint()..color = kPlayerColors[color]!;
      for (final c in cells) {
        final rect = Rect.fromLTWH(c[0] * cell, c[1] * cell, cell, cell);
        canvas.drawRect(rect, paint);
        canvas.drawRect(
          rect,
          Paint()
            ..color = Colors.white24
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
    }

    paintRun(PlayerColorEnum.red, LudoPaths.homeStretch[PlayerColorEnum.red]!);
    paintRun(PlayerColorEnum.green, LudoPaths.homeStretch[PlayerColorEnum.green]!);
    paintRun(PlayerColorEnum.yellow, LudoPaths.homeStretch[PlayerColorEnum.yellow]!);
    paintRun(PlayerColorEnum.blue, LudoPaths.homeStretch[PlayerColorEnum.blue]!);
  }

  void _paintCenterTriangles(Canvas canvas, double cell, Size size) {
    // Center home square spans grid cells 6-9 (3 cells wide) -> pixel box.
    final c0 = 6 * cell;
    final c3 = 9 * cell;
    final mid = 7.5 * cell;

    Path tri(Offset a, Offset b, Offset c) => Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..close();

    final topLeft = Offset(c0, c0);
    final topRight = Offset(c3, c0);
    final bottomLeft = Offset(c0, c3);
    final bottomRight = Offset(c3, c3);
    final center = Offset(mid, mid);

    canvas.drawPath(
      tri(topLeft, topRight, center),
      Paint()..color = kPlayerColors[PlayerColorEnum.green]!,
    );
    canvas.drawPath(
      tri(topRight, bottomRight, center),
      Paint()..color = kPlayerColors[PlayerColorEnum.yellow]!,
    );
    canvas.drawPath(
      tri(bottomRight, bottomLeft, center),
      Paint()..color = kPlayerColors[PlayerColorEnum.blue]!,
    );
    canvas.drawPath(
      tri(bottomLeft, topLeft, center),
      Paint()..color = kPlayerColors[PlayerColorEnum.red]!,
    );
  }

  void _paintSafeStars(Canvas canvas, double cell) {
    final starIndices = {
      ...LudoPaths.extraSafeIndices,
    };
    for (final idx in starIndices) {
      final pos = LudoPaths.sharedTrack[idx];
      final center = Offset(
        pos[0] * cell + cell / 2,
        pos[1] * cell + cell / 2,
      );
      _drawStar(canvas, center, cell * 0.32, Colors.white,
          border: Colors.black45);
    }
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Color color,
      {Color? border}) {
    const points = 5;
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final isEven = i.isEven;
      final r = isEven ? radius : radius * 0.45;
      final angle = (i * 36 - 90) * math.pi / 180;
      final x = center.dx + r * math.cos(angle);
      final y = center.dy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
    if (border != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  void _paintOuterBorder(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) => false;
}
