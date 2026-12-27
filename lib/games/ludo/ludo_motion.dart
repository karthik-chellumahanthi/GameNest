import 'dart:math' as math;

import 'package:flutter/animation.dart';

import 'ludo_controller.dart';
import 'ludo_models.dart';

/// Snapshot the local indices before the controller commits the next turn.
/// All centers are in board units so resizing the board also scales the route.
class LudoLayout {
  LudoLayout(LudoController controller) : player = controller.currentPlayer {
    final groups = <Offset, List<LudoCoin>>{};
    for (final player in controller.players) {
      for (final coin in player.coins) {
        groups.putIfAbsent(centerOf(coin), () => []).add(coin);
      }
    }
    groups.forEach((center, coins) {
      for (var i = 0; i < coins.length; i++) {
        final coin = coins[i];
        // Keep the existing spread of stacked coins at both ends of a move.
        final spread = coins.length == 1
            ? Offset.zero
            : Offset(i.isEven ? -.08 : .12, i < 2 ? -.08 : .12);
        positions[coin] = (index: coin.pathIndex, center: center + spread);
      }
    });
  }

  final LudoPlayer player;
  final positions = <LudoCoin, ({int index, Offset center})>{};

  static Offset centerOf(LudoCoin coin) {
    final cell = LudoPaths.gridPositionOf(coin);
    final inset = coin.isAtBase ? 0.0 : 0.5;
    return Offset(cell[0] + inset, cell[1] + inset);
  }
}

/// A single clock drives the move, then any captures in parallel. The saved
/// match only ever contains the resolved turn, never an intermediate cell.
class LudoMotion {
  LudoMotion._(this.player, this.end, this.duration);

  static const stepMs = 150;
  static const yardMs = 260;
  static const capturePauseMs = 80;
  static const _normalReturnSteps = 8;

  // Up to eight squares use normal pace. Beyond that, compress the whole
  // return evenly, keeping even a 50-square trip close to two seconds.
  static int returnTrackMs(int steps) => steps <= _normalReturnSteps
      ? steps * stepMs
      : _normalReturnSteps * stepMs + (steps - _normalReturnSteps) * 20;

  final LudoPlayer player;
  final LudoLayout end;
  final Duration duration;
  final paths = <LudoCoin, Animatable<Offset>>{};

  static LudoMotion? between(LudoLayout start, LudoLayout end) {
    var forwardMs = 0;
    var reverseMs = 0;
    for (final coin in end.positions.keys) {
      final from = start.positions[coin]!.index;
      final to = end.positions[coin]!.index;
      if (to > from) {
        forwardMs = from == -1 ? yardMs : (to - from) * stepMs;
      } else if (to < from) {
        reverseMs = math.max(reverseMs, returnTrackMs(from) + yardMs);
      }
    }
    // Rolling, passing a turn and resetting the match are not moves.
    if (forwardMs == 0) return null;
    final totalMs =
        forwardMs + (reverseMs == 0 ? 0 : capturePauseMs + reverseMs);
    final motion = LudoMotion._(
      start.player,
      end,
      Duration(milliseconds: totalMs),
    );

    for (final coin in end.positions.keys) {
      final from = start.positions[coin]!;
      final to = end.positions[coin]!;
      if (from == to) continue;
      final segments = <TweenSequenceItem<Offset>>[];
      var previous = from.center;
      var elapsed = 0.0;

      void travel(Offset target, num ms, {Curve curve = Curves.easeInOutSine}) {
        if (ms <= 0) return;
        segments.add(
          TweenSequenceItem(
            tween: target == previous
                ? ConstantTween(previous)
                : Tween(
                    begin: previous,
                    end: target,
                  ).chain(CurveTween(curve: curve)),
            weight: ms.toDouble(),
          ),
        );
        elapsed += ms;
        previous = target;
      }

      // Only a scratch coin visits intermediate cells. This also handles
      // color-specific track wraparound and the turn into the home stretch.
      final cursor = coin.copy();
      if (to.index < from.index) {
        travel(from.center, forwardMs + capturePauseMs);
        final steps = from.index;
        // Captured stack members share the same track. Keep their offsets
        // until they split off to their individual yard slots.
        cursor.pathIndex = steps;
        final spread = from.center - LudoLayout.centerOf(cursor);
        final curve = steps <= _normalReturnSteps
            ? Curves.easeInOutSine
            : Curves.linear;
        for (var i = steps - 1; i >= 0; i--) {
          cursor.pathIndex = i;
          travel(
            LudoLayout.centerOf(cursor) + spread,
            returnTrackMs(steps) / steps,
            curve: curve,
          );
        }
        travel(to.center, yardMs);
      } else if (from.index == to.index) {
        // A stationary coin only shifts slightly as its stack changes.
        travel(to.center, forwardMs);
      } else if (from.index == -1) {
        travel(to.center, yardMs);
      } else {
        for (var i = from.index + 1; i <= to.index; i++) {
          cursor.pathIndex = i;
          travel(
            i == to.index ? to.center : LudoLayout.centerOf(cursor),
            stepMs,
          );
        }
      }
      // The attacker stays put while the captured coins return to their yards.
      if (totalMs - elapsed > .001) travel(to.center, totalMs - elapsed);
      motion.paths[coin] = TweenSequence(segments);
    }
    return motion;
  }
}
