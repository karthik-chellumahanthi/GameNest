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
  static const double floor = 12;
  static const double continueClearance = (floor - dangerLine) * .2;
  bool over = false;
  bool _usedContinue = false;
  bool get canContinueAfterGameOver => over && !_usedContinue;

  Map<String, Object> snapshot() => {
    'current': current,
    'next': next,
    'score': score,
    'combo': combo,
    'largest': largest,
    'chain': chain,
    'cooldown': cooldown,
    'over': over,
    'usedContinue': _usedContinue,
    'fruits': [
      for (final fruit in fruits)
        [
          fruit.tier,
          fruit.body.position.x,
          fruit.body.position.y,
          fruit.body.angle,
          fruit.body.linearVelocity.x,
          fruit.body.linearVelocity.y,
          fruit.body.angularVelocity,
          fruit.entered,
          fruit.danger,
        ],
    ],
  };

  factory Orchard.restore(Map<String, dynamic> snapshot) {
    final orchard = Orchard()
      ..current = snapshot['current'] as int
      ..next = snapshot['next'] as int
      ..score = snapshot['score'] as int
      ..combo = snapshot['combo'] as int
      ..largest = snapshot['largest'] as int
      ..chain = (snapshot['chain'] as num).toDouble()
      ..cooldown = (snapshot['cooldown'] as num).toDouble()
      ..over = snapshot['over'] as bool
      .._usedContinue = snapshot['usedContinue'] as bool;
    for (final fruit in snapshot['fruits'] as List) {
      double number(int index) => (fruit[index] as num).toDouble();
      final restored = orchard.spawn(fruit[0] as int, number(1), number(2))
        ..entered = fruit[7] as bool
        ..danger = number(8);
      restored.body
        ..setTransform(restored.body.position.clone(), number(3))
        ..linearVelocity = Vector2(number(4), number(5))
        ..angularVelocity = number(6);
      orchard.warning = max(orchard.warning, restored.danger);
    }
    return orchard;
  }

  bool get canSweep => !over && fruits.any((fruit) => fruit.tier < 3);

  void sweep() {
    if (canSweep) _removeFruits((fruit) => fruit.tier < 3);
  }

  void _removeFruits(bool Function(Fruit) shouldRemove) {
    for (final fruit in fruits.where(shouldRemove).toList()) {
      fruits.remove(fruit);
      world.destroyBody(fruit.body);
    }
    warning = 0;
    for (final fruit in fruits) {
      warning = max(warning, fruit.danger);
    }
  }

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedContinue = true;
    _removeFruits(
      (fruit) =>
          fruit.tier < 3 ||
          fruit.body.position.y - radii[fruit.tier] <
              dangerLine + continueClearance,
    );
    for (final fruit in fruits) {
      fruit.danger = 0;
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
