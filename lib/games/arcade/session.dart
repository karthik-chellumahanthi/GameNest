import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'saved_round.dart';

const palette = [
  Color(0xff18796a),
  Color(0xffbb4163),
  Color(0xff5455ad),
  Color(0xffcc842b),
  Color(0xff2686af),
  Color(0xff854578),
  Color(0xff427943),
  Color(0xff784e3b),
  Color(0xff395181),
  Color(0xffa34728),
  Color(0xff586372),
  Color(0xff756222),
];
const playerColourSettings = {
  'First colour': ['Coral', 'Gold', 'Jade', 'Indigo', 'Berry'],
  'Second colour': ['Gold', 'Jade', 'Indigo', 'Berry', 'Coral'],
};
Color playerColour(Setup options, int player) =>
    switch (options[player == 1 ? 'First colour' : 'Second colour']) {
      'Gold' => Colors.amber,
      'Jade' => Colors.teal,
      'Indigo' => Colors.indigo,
      'Berry' => Colors.pinkAccent,
      _ => Colors.redAccent,
    };
typedef Setup = Map<String, String>;
typedef StartGame = Session Function(Setup, SharedPreferences);

abstract class Session {
  Session(this.options, this.prefs, {required this.id});
  final Setup options;
  final SharedPreferences prefs;
  final String id;
  final random = Random();
  String get mode => options['Mode']!;
  String result = '';
  String get status;
  int get columns;
  int get rows => columns;
  double get aspect => columns / rows;
  bool get zoom => false;
  bool get canOfferHint => true;
  bool get continuous => false;
  bool get screenSwipe => false;
  bool get needsTick => continuous;
  bool get finished => result.isNotEmpty;
  String get roundResult => result;
  String get recordKey => '${id}_${options.values.join('_')}';
  int get best => prefs.getInt(recordKey) ?? 0;
  void record(int value, {bool lowest = false}) {
    if (best == 0 || (lowest ? value < best : value > best)) {
      prefs.setInt(recordKey, value);
    }
  }

  void tick(double dt) {}
  void down(Offset p) {}
  void drag(Offset p) {}
  void up(Offset p, Offset d) {}
  void replay() {}
  void cancel() {}
  void dispose() {}
  void hold(Offset p) {}
  void draw(Canvas c, Size s);
  List<(String, VoidCallback)> get actions => [];
  String get detail => '';
  int cell(Offset p) =>
      (p.dy * rows).floor().clamp(0, rows - 1) * columns +
      (p.dx * columns).floor().clamp(0, columns - 1);
  Offset center(int index) =>
      Offset((index % columns + .5) / columns, (index ~/ columns + .5) / rows);
  int distance(int a, int b) =>
      (a % columns - b % columns).abs() + (a ~/ columns - b ~/ columns).abs();
  Rect tile(int i, Size s) => Rect.fromLTWH(
    (i % columns) * s.width / columns,
    (i ~/ columns) * s.height / rows,
    s.width / columns,
    s.height / rows,
  );
  void grid(
    Canvas c,
    Size s,
    Color Function(int) color, {
    String Function(int)? label,
    Color ink = Colors.white,
    double inset = 1,
    double Function(int)? scale,
  }) {
    for (var i = 0; i < rows * columns; i++) {
      final bounds = tile(i, s).deflate(inset);
      final factor = scale?.call(i) ?? 1.0;
      final rect = Rect.fromCenter(
        center: bounds.center,
        width: bounds.width * factor,
        height: bounds.height * factor,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.circular(min(7, rect.width * .13)),
        ),
        Paint()..color = color(i),
      );
      if (label != null) caption(c, rect, label(i), ink);
    }
  }

  void caption(Canvas c, Rect r, String value, Color color) {
    if (value.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: color,
          fontSize: min(r.height * .55, r.width * 1.35 / max(2, value.length)),
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  (int, int)? swipe(Offset d) {
    if (d.distance < .035) return null;
    return d.dx.abs() > d.dy.abs()
        ? (d.dx.sign.toInt(), 0)
        : (0, d.dy.sign.toInt());
  }
}

/// Optional recovery offered once during the current run or level attempt.
mixin RewardedContinue on Session {
  bool _usedContinue = false;
  String get continueDescription;
  bool get eligibleForContinue => true;
  bool get canContinueAfterGameOver =>
      finished && !_usedContinue && eligibleForContinue;

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedContinue = true;
    restoreForContinue();
    result = '';
  }

  @protected
  void restoreForContinue();

  @protected
  void resetContinue() => _usedContinue = false;
}

/// Earliest human decision within the last two complete turns of each side.
int humanRewindIndex<T>(List<T> history, int Function(T) playerOf) {
  int human = 0, computer = 0, target = -1;
  for (int i = history.length - 1; i >= 0; i--) {
    switch (playerOf(history[i])) {
      case 1:
        target = i;
        if (++human == 2) return target;
      case 2:
        if (++computer > 2) return target;
      // Zero denotes an intermediate jump in a Checkers capture chain.
    }
  }
  return target;
}

class GameSpec {
  const GameSpec(
    this.id,
    this.title,
    this.emoji,
    this.description,
    this.settings,
    this.start, {
    this.iconAsset,
    this.custom = false,
    this.picture = false,
  });
  final String id, title, emoji, description;
  final String? iconAsset;
  final Map<String, List<String>> settings;
  final StartGame start;
  final bool custom, picture;
  bool get multiplayer => settings['Mode']!.contains('Two players');
}
