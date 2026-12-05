import 'dart:async';

/// One pending turn or animation delay, measured only while play is active.
class GameDelay {
  Timer? _timer;
  Completer<bool>? _pending;
  Duration _remaining = Duration.zero;
  DateTime? _due;
  bool _paused = false;

  bool get paused => _paused;

  Future<bool> wait(Duration duration) {
    cancel();
    final pending = _pending = Completer<bool>();
    _remaining = duration;
    if (!_paused) _start();
    return pending.future;
  }

  void _start() {
    _due = DateTime.now().add(_remaining);
    _timer = Timer(_remaining, () {
      _pending?.complete(true);
      _pending = null;
      _timer = null;
    });
  }

  void pause() {
    _paused = true;
    if (_timer == null) return;
    _remaining = _due!.difference(DateTime.now());
    if (_remaining.isNegative) _remaining = Duration.zero;
    _timer!.cancel();
    _timer = null;
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    if (_pending != null) _start();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _pending?.complete(false);
    _pending = null;
  }
}
