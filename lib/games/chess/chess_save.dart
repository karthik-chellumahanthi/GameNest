import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/game_model.dart';
import 'chess_engine.dart';
import 'chess_models.dart';

class ChessSave {
  const ChessSave(this.engine, this.flipped, this.usedContinue, this.hint);

  final ChessEngine engine;
  final bool flipped;
  final bool usedContinue;
  final ChessMove? hint;

  bool get hasProgress =>
      !engine.status.isGameOver &&
      (engine.moveCount > 0 || usedContinue || hint != null);

  static String key(GameModeModel mode) {
    if (mode.mode == GameMode.friendMode) return 'chess_v1_friend';
    final difficulty = mode.difficulty ?? GameDifficulty.medium;
    return 'chess_v1_${difficulty.name}_${mode.playAsWhite ? 'white' : 'black'}';
  }

  static String _code(ChessMove move) =>
      '${move.from.algebraic}${move.to.algebraic}${move.promotion?.symbol ?? ''}';

  Future<bool> write(SharedPreferences prefs, GameModeModel mode) {
    final slot = key(mode);
    if (!hasProgress) {
      return prefs.remove(slot);
    }
    return prefs.setString(
      slot,
      jsonEncode({
        'moves': engine.moveHistory.map(_code).toList(),
        'flipped': flipped,
        'usedContinue': usedContinue,
        'hint': hint == null ? null : _code(hint!),
      }),
    );
  }

  static ChessSave? read(SharedPreferences prefs, GameModeModel mode) {
    final slot = key(mode);
    final raw = prefs.get(slot);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw as String) as Map<String, dynamic>;
      final moves = data['moves'] as List;
      final engine = ChessEngine();
      ChessMove legalMove(String code) {
        final from = BoardPos(
          8 - int.parse(code[1]),
          'abcdefgh'.indexOf(code[0]),
        );
        return engine.legalMovesFor(from).firstWhere((m) => _code(m) == code);
      }

      for (final code in moves) {
        if (!engine.makeMove(legalMove(code as String)) ||
            engine.status.isGameOver) {
          throw const FormatException('Invalid or finished match');
        }
      }
      final hint = data['hint'];
      return ChessSave(
        engine,
        data['flipped'] as bool,
        data['usedContinue'] as bool,
        hint == null ? null : legalMove(hint as String),
      );
    } catch (_) {
      // Discard only this incompatible save, never another mode's game.
      prefs.remove(slot);
      return null;
    }
  }
}
