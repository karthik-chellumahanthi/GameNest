import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../arcade/session.dart';

const beatEchoSpec = GameSpec(
  'beat_echo',
  'Beat Echo',
  '🥁',
  'Watch the flashing pads, then tap them back in order. Each round adds a beat.',
  {
    'Mode': ["Sound on", "Silent"],
  },
  BeatEcho.new,
);

class BeatEcho extends Session with RewardedContinue {
  BeatEcho(super.options, super.prefs) : super(id: 'beat_echo') {
    sequence.add(random.nextInt(4));
    _sound('prepare');
  }
  static const _audio = MethodChannel('gamenest/beat_echo');
  bool get _soundOn => mode == 'Sound on';

  void _sound(String action, [int? pad]) {
    if (_soundOn) unawaited(_sendAudio(action, pad));
  }

  Future<void> _sendAudio(String action, int? pad) async {
    try {
      await _audio.invokeMethod<void>(action, pad);
    } on MissingPluginException {
      // The visual pattern still works without the Android audio channel.
    } on PlatformException catch (error) {
      debugPrint('Beat Echo audio: ${error.message}');
    }
  }

  @override
  void cancel() => _sound('stop');

  @override
  void dispose() => _sound('release');

  final sequence = <int>[];
  int score = 0, input = 0, shown = -1, lit = -1;
  double wait = .5, flash = 0;
  bool playing = true;
  @override
  int get columns => 2;
  @override
  bool get continuous => playing || flash > 0;
  @override
  String get continueDescription =>
      'See the same sequence again and retry this round.';

  @override
  void restoreForContinue() {
    input = 0;
    shown = lit = -1;
    flash = 0;
    playing = true;
    wait = .75;
  }

  void pulse(int i) {
    lit = i;
    flash = min(.3, .7 * interval);
    _sound('play', i);
  }

  double get interval => max(.33, .72 - score * .025);
  @override
  void tick(double dt) {
    flash = max(0, flash - dt);
    if (!playing) return;
    wait -= dt;
    if (wait > 0) return;
    shown++;
    if (shown == sequence.length) {
      playing = false;
      lit = -1;
    } else {
      pulse(sequence[shown]);
      wait = interval;
    }
  }

  @override
  void up(Offset p, Offset d) {
    if (playing || finished) return;
    final i = cell(p);
    pulse(i);
    if (i != sequence[input]) {
      result = 'Sequence ended';
      return;
    }
    if (++input == sequence.length) {
      score++;
      record(score);
      sequence.add(random.nextInt(4));
      input = 0;
      playing = true;
      shown = -1;
      wait = .75;
    }
  }

  @override
  String get status => 'Round ${score + 1}   ·   Best $best';
  @override
  String get detail => playing
      ? (_soundOn ? 'Watch and listen' : 'Watch the pattern')
      : 'Your turn   ·   ${input + 1} / ${sequence.length}';
  @override
  void draw(Canvas c, Size s) => grid(
    c,
    s,
    (i) =>
        Color.lerp(palette[i], Colors.white, i == lit && flash > 0 ? .72 : 0)!,
    label: (i) => ['●', '▲', '◆', '★'][i],
    inset: 4,
  );
}
