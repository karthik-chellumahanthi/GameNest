import 'package:flutter/material.dart';
import '../arcade/session.dart';
import 'dart:math';
import 'package:flutter/services.dart';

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
  }
  final sequence = <int>[];
  int score = 0, input = 0, shown = -1, lit = -1;
  double wait = .5, flash = 0;
  bool playing = true;
  int remainingClicks = 0;
  double clickDelay = 0;
  @override
  int get columns => 2;
  @override
  bool get continuous => playing || flash > 0;
  @override
  String get continueDescription => 'See the same sequence again and retry this round.';

  @override
  void restoreForContinue() {
    input = 0;
    shown = lit = -1;
    flash = clickDelay = 0;
    remainingClicks = 0;
    playing = true;
    wait = .75;
  }

  void pulse(int i) {
    lit = i;
    flash = min(.3, .7 * interval);
    if (mode == 'Sound on') {
      SystemSound.play(SystemSoundType.click);
      remainingClicks = i;
      clickDelay = .075;
    }
  }

  double get interval => max(.33, .72 - score * .025);
  @override
  bool get needsTick => continuous || remainingClicks > 0;
  @override
  void tick(double dt) {
    flash = max(0, flash - dt);
    if (remainingClicks > 0) {
      clickDelay -= dt;
      if (clickDelay <= 0) {
        SystemSound.play(SystemSoundType.click);
        remainingClicks--;
        clickDelay = .075;
      }
    }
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
    if (playing) return;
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
      ? 'Watch and listen'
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
