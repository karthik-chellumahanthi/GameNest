import 'package:flutter/material.dart';
import '../arcade/session.dart';
import 'dart:math';

const signalSortSpec = GameSpec(
  'signal_sort',
  'Signal Sort',
  '🚦',
  'Swipe each token toward its matching symbol before it leaves the belt. Routes swap every ten correct sorts.',
  {
    'Mode': ["Classic"],
  },
  SignalSort.new,
);

class SignalSort extends Session with RewardedContinue {
  SignalSort(super.options, super.prefs) : super(id: 'signal_sort') {
    token = random.nextInt(2);
  }
  late int token;
  int score = 0, mistakes = 0;
  double progress = 0, warning = 0;
  bool swapped = false;
  @override
  int get columns => 1;
  @override
  bool get continuous => true;
  String symbol(int n) => n == 0 ? '●' : '▲';
  @override
  String get continueDescription => 'Recover one miss and keep sorting on the same routes.';

  @override
  void restoreForContinue() {
    mistakes = 2;
    progress = 0;
  }

  void resolve(bool correct) {
    if (correct) {
      score++;
      record(score);
      if (score % 10 == 0) {
        swapped = !swapped;
        warning = 1.3;
      }
    } else if (++mistakes == 3) {
      result = 'Shift complete';
    }
    token = random.nextInt(2);
    progress = 0;
  }

  @override
  void tick(double dt) {
    if (warning > 0) {
      warning -= dt;
      return;
    }
    progress += dt * min(.75, .32 + score * .009);
    if (progress >= 1) resolve(false);
  }

  @override
  void up(Offset p, Offset d) {
    final dir = swipe(d);
    if (warning <= 0 && dir != null && dir.$1 != 0) {
      resolve((dir.$1 > 0) == ((token == 1) != swapped));
    }
  }

  @override
  String get status =>
      'Sorted $score   ·   Misses $mistakes/3   ·   Best $best';
  @override
  String get detail => warning > 0
      ? 'Routes changing…'
      : score % 10 == 9
      ? 'Next correct sort swaps the routes'
      : 'Swipe left or right';
  @override
  void draw(Canvas c, Size s) {
    final w = s.width;
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xffe6eef1));
    c.drawRect(
      Rect.fromLTWH(.34 * w, 0, .32 * w, s.height),
      Paint()..color = Colors.blueGrey.shade200,
    );
    caption(
      c,
      Rect.fromLTWH(0, 0, w, .18 * w),
      '← ${symbol(swapped ? 1 : 0)}       ${symbol(swapped ? 0 : 1)} →',
      Colors.black87,
    );
    if (warning <= 0) {
      final r = Rect.fromCenter(
        center: Offset(w * .5, w * (.24 + .62 * progress)),
        width: w * .25,
        height: w * .25,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(12)),
        Paint()..color = palette[token],
      );
      caption(c, r, symbol(token), Colors.white);
    }
  }
}
