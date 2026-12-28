import 'dart:async';
import 'dart:isolate';

import '../../models/game_model.dart';
import 'chess_bot.dart';
import 'chess_engine.dart';
import 'chess_models.dart';

void _serve(SendPort replies) {
  final bot = ChessBot();
  final inbox = ReceivePort();
  replies.send(inbox.sendPort);
  inbox.listen((message) {
    final (position, difficulty) = message as (ChessEngine, GameDifficulty);
    replies.send((bot.chooseMove(position, difficulty),));
  });
}

/// One lazily started worker per match, shared by bot turns and hints.
/// A synchronous search cannot receive a stop message until it finishes,
/// so cancellation terminates the isolate and discards its reply port.
class ChessWorker {
  Isolate? _isolate;
  ReceivePort? _replies;
  SendPort? _inbox;
  Completer<ChessMove?>? _pending;

  Future<ChessMove?> choose(ChessEngine game, GameDifficulty difficulty) {
    cancelPending();
    final pending = _pending = Completer<ChessMove?>();
    final request = (game.clone(), difficulty);
    if (_inbox case final inbox?) {
      inbox.send(request);
    } else {
      final replies = _replies = ReceivePort();
      replies.listen((message) {
        if (_replies != replies) return;
        if (message is SendPort) {
          _inbox = message;
          message.send(request);
        } else if (message is (ChessMove?,)) {
          _pending?.complete(message.$1);
          _pending = null;
        } else {
          // Uncaught worker error or unexpected exit.
          stop();
        }
      });
      unawaited(_start(replies));
    }
    return pending.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        if (_pending == pending) stop();
        return null;
      },
    );
  }

  Future<void> _start(ReceivePort replies) async {
    try {
      final worker = await Isolate.spawn(
        _serve,
        replies.sendPort,
        onError: replies.sendPort,
        onExit: replies.sendPort,
        debugName: 'Chess search',
      );
      if (_replies == replies) {
        _isolate = worker;
      } else {
        worker.kill(priority: Isolate.immediate);
      }
    } catch (_) {
      if (_replies == replies) stop();
    }
  }

  void cancelPending() {
    if (_pending != null) stop();
  }

  void stop() {
    _replies?.close();
    _replies = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _inbox = null;
    _pending?.complete(null);
    _pending = null;
  }
}
