import 'dart:math';
import 'package:forge2d/forge2d.dart';

const names = [
  'Blueberry',
  'Cherry',
  'Apricot',
  'Plum',
  'Pear',
  'Peach',
  'Pomegranate',
  'Pineapple',
  'Jackfruit',
];
const radii = [.29, .37, .46, .56, .68, .81, .95, 1.1, 1.28];

class Fruit {
  Fruit(this.id, this.tier, this.body);
  final int id, tier;
  final Body body;
  double danger = 0;
  bool entered = false;
  bool get aboveDangerLine =>
      entered && body.position.y - radii[tier] < Orchard.dangerLine;
}

class Orchard {
  Orchard([Random? random]) : random = random ?? Random() {
    current = roll();
    next = roll();
    wall(-.25, 6, .25, 8);
    wall(8.25, 6, .25, 8);
    wall(4, 12.25, 4, .25);
  }
  final Random random;
  final world = World(Vector2(0, 18));
  final fruits = <Fruit>[];
  late int current, next;
  int serial = 0, score = 0, combo = 0, largest = 0;
  double cooldown = 0, chain = 0, warning = 0;
  static const double dangerLine = 2;
  bool over = false;
  bool _usedContinue = false;
  bool get canContinueAfterGameOver => over && !_usedContinue;

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedContinue = true;
    for (final fruit in fruits.where((f) => f.aboveDangerLine).toList()) {
      fruits.remove(fruit);
      world.destroyBody(fruit.body);
    }
    warning = 0;
    cooldown = 0;
    over = false;
  }

  void Function(Vector2, int, int)? onMerge;
  int roll() {
    final n = random.nextInt(10);
    return n < 4
        ? 0
        : n < 7
        ? 1
        : n < 9
        ? 2
        : 3;
  }

  void wall(double x, double y, double w, double h) {
    world
        .createBody(BodyDef(position: Vector2(x, y)))
        .createFixture(
          FixtureDef(PolygonShape()..setAsBoxXY(w, h), friction: .45),
        );
  }

  Fruit spawn(int tier, double x, double y) {
    final r = radii[tier];
    final body = world.createBody(
      BodyDef(
        type: BodyType.dynamic,
        position: Vector2(x.clamp(r, 8 - r).toDouble(), y),
        angularDamping: .3,
      ),
    );
    body.createFixture(
      FixtureDef(
        CircleShape()..radius = r,
        density: 1,
        friction: .45,
        restitution: .08,
      ),
    );
    final fruit = Fruit(serial++, tier, body);
    body.userData = fruit;
    fruits.add(fruit);
    largest = max(largest, tier);
    return fruit;
  }

  void drop(double x) {
    if (over || cooldown > 0) return;
    spawn(current, x, .7);
    current = next;
    next = roll();
    cooldown = .4;
    chain = 0;
  }

  void step() {
    if (over) return;
    const dt = 1 / 60;
    world.stepDt(dt);
    cooldown = max(0, cooldown - dt - 1e-12);
    chain = max(0, chain - dt);
    final pairs = <(Fruit, Fruit)>[];
    for (final c in world.contactManager.contacts) {
      final a = c.fixtureA.body.userData, b = c.fixtureB.body.userData;
      if (c.isTouching() && a is Fruit && b is Fruit && a.tier == b.tier) {
        pairs.add(a.id < b.id ? (a, b) : (b, a));
      }
    }
    pairs.sort(
      (a, b) => a.$1.id == b.$1.id
          ? a.$2.id.compareTo(b.$2.id)
          : a.$1.id.compareTo(b.$1.id),
    );
    for (final (a, b) in pairs) {
      if (!fruits.contains(a) || !fruits.contains(b)) continue;
      final pos = (a.body.position + b.body.position)..scale(.5);
      for (final f in [a, b]) {
        fruits.remove(f);
        world.destroyBody(f.body);
      }
      final tier = min(a.tier + 1, names.length - 1);
      if (a.tier < names.length - 1) spawn(tier, pos.x, pos.y).entered = true;
      combo = chain > 0 ? min(5, combo + 1) : 1;
      chain = 1;
      final points = 10 * (tier + 1) * combo;
      score += points;
      onMerge?.call(pos, points, combo);
    }
    warning = 0;
    for (final f in fruits) {
      final y = f.body.position.y;
      if (y >= dangerLine || f.body.linearVelocity.length < .15) {
        f.entered = true;
      }
      f.danger = f.aboveDangerLine ? f.danger + dt : 0;
      warning = max(warning, f.danger);
    }
    over = warning >= 2;
  }
}
