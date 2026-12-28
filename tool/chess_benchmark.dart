// dart tool/chess_benchmark.dart [extreme milliseconds] [pairs] [workers]
// Paired colors, same positions. Hard uses its normal budget. A shorter
// Extreme budget allows a quick desktop comparison without claiming an Elo.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:game_nest/games/chess/chess_bot.dart';
import 'package:game_nest/games/chess/chess_engine.dart';
import 'package:game_nest/games/chess/chess_models.dart';
import 'package:game_nest/models/game_model.dart';

const _openings = [
  'e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7',
  'e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d4 e5d4',
  'd2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7 e2e3 e8g8',
  'e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6',
  'e2e4 e7e6 d2d4 d7d5 e4e5 c7c5 c2c3 b8c6 g1f3 d8b6',
  'c2c4 e7e5 b1c3 g8f6 g2g3 d7d5 c4d5 f6d5 f1g2 d5b6',
  'e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5 e4g3 f5g6',
  'd2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8',
  'd2d4 d7d5 c1f4 g8f6 e2e3 c7c5 c2c3 b8c6 b1d2 e7e6',
  'e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5',
  'd2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8 f1d3 d7d5',
  'd2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4 a2a4 c8f5',
  'e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6 b1c3 f8b4',
  'e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 g8f6 g1f3 c7c6',
  'g1f3 d7d5 g2g3 g8f6 f1g2 c7c6 e1g1 c8g4 d2d3 b8d7',
  'e2e4 c7c5 b1c3 b8c6 g2g3 g7g6 f1g2 f8g7 d2d3 d7d6',
  'e2e4 e7e6 d2d4 d7d5 b1c3 g8f6 c1g5 f8e7 e4e5 f6d7',
];

ChessEngine _start(String line) {
  final g = ChessEngine();
  for (final code in line.split(' ')) {
    final move = g.allLegalMoves().singleWhere(
      (m) => '${m.from}${m.to}' == code,
    );
    if (!g.makeMove(move)) throw StateError(line);
  }
  return g;
}

List<String> _pair(String line, int ms) {
  final bot = ChessBot(random: Random(24));
  final results = <String>[];
  for (final strong in PieceColor.values) {
    final g = _start(line);
    var nodes = 0, depth = 0, count = 0;
    for (var ply = 0; ply < 200 && !g.status.isGameOver; ply++) {
      final extreme = g.turn == strong;
      final move = bot.chooseMove(
        g,
        extreme ? GameDifficulty.extreme : GameDifficulty.hard,
        useBook: false,
        budget: extreme ? Duration(milliseconds: ms) : null,
      );
      if (move == null ||
          !g.allLegalMoves().contains(move) ||
          !g.makeMove(move)) {
        throw StateError('Invalid move from $line at $ply');
      }
      if (extreme && bot.lastDepth > 0) {
        nodes += bot.lastNodes;
        depth += bot.lastDepth;
        count++;
      }
    }
    final result = g.winner == strong
        ? 'win'
        : g.winner != null
        ? 'loss'
        : g.status.isGameOver
        ? 'draw'
        : 'unfinished';
    results.add(
      '$result ${g.status.name} ${g.moveCount} ${(depth / max(1, count)).toStringAsFixed(2)} $nodes',
    );
  }
  return results;
}

Future<void> main(List<String> args) async {
  final ms = args.isEmpty ? 2300 : int.parse(args.first);
  final pairs = args.length > 1 ? int.parse(args[1]) : 50;
  final workers = args.length > 2 ? int.parse(args[2]) : 1;
  final positions = <String, String>{};
  for (final length in [10, 8, 6, 4]) {
    for (final opening in _openings) {
      final line = opening.split(' ').take(length).join(' ');
      positions.putIfAbsent(_start(line).positionKey, () => line);
    }
  }
  final lines = positions.values.toList();
  RangeError.checkValueInInterval(pairs, 1, lines.length);
  RangeError.checkValueInInterval(workers, 1, 8);
  final totals = <String, int>{};
  var next = 0;
  final watch = Stopwatch()..start();
  Future<void> run() async {
    while (next < pairs) {
      final index = next++;
      final line = lines[index];
      final results = await Isolate.run(() => _pair(line, ms));
      for (final entry in results) {
        final kind = entry.split(' ').first;
        totals[kind] = (totals[kind] ?? 0) + 1;
      }
      stdout.writeln('Pair ${index + 1} $results $totals ${watch.elapsed}');
    }
  }

  await Future.wait(List.generate(workers, (_) => run()));
  stdout.writeln(
    'Extreme $ms ms, $totals, score ${100 * ((totals['win'] ?? 0) + .5 * (totals['draw'] ?? 0)) / (2 * pairs)}%',
  );
}
