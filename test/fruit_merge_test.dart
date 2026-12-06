import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/fruit_merge/orchard.dart';

void main() {
  test('round snapshot restores the pile, score and queued fruit', () {
    final orchard = Orchard()
      ..score = 120
      ..current = 2
      ..next = 3;
    final fruit = orchard.spawn(4, 2, 6)..entered = true;
    fruit.body.linearVelocity.y = 2;

    final restored = Orchard.restore(orchard.snapshot());

    expect(restored.snapshot(), orchard.snapshot());
  });
  test('seeded drops, cooldown and aim bounds', () {
    final a = Orchard(Random(4)), b = Orchard(Random(4));
    expect(
      List.generate(20, (_) => a.roll()),
      List.generate(20, (_) => b.roll()),
    );
    a.drop(-10);
    a.drop(8);
    expect(a.fruits.length, 1);
    expect(
      a.fruits.first.body.position.x,
      closeTo(radii[a.fruits.first.tier], 1e-6),
    );
    for (var i = 0; i < 24; i++) {
      a.step();
    }
    a.drop(8);
    expect(a.fruits.length, 2);
  });
  test('three simultaneous contacts consume a pair only once', () {
    final g = Orchard();
    for (final x in [3.5, 4.0, 4.5]) {
      g.spawn(0, x, 8);
    }
    g.step();
    expect(g.score, 20);
    expect(g.fruits.map((f) => f.tier), unorderedEquals([0, 1]));
  });
  test('jackfruit pair disappears and counts towards combo', () {
    final g = Orchard();
    g.spawn(0, 2, 10);
    g.spawn(0, 2.4, 10);
    g.step();
    g.spawn(8, 4, 6);
    g.spawn(8, 6, 6);
    g.step();
    expect(g.fruits.length, 1);
    expect(g.score, 200);
    expect(g.combo, 2);
  });
  test('spawn area is exempt while falling and countdown resets below rim', () {
    final g = Orchard();
    g.drop(4);
    g.step();
    expect(g.warning, 0);
    final f = g.fruits.single;
    f.entered = true;
    g.step();
    expect(g.warning, greaterThan(0));
    for (var i = 0; i < 100; i++) {
      g.step();
    }
    expect(g.warning, 0);
    expect(g.over, false);
  });
}
