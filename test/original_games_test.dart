import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_nest/games/arcade/catalog.dart';
import 'package:game_nest/games/arcade/level_session.dart';
import 'package:game_nest/games/lamp_circuit/lamp_circuit.dart';
import 'package:game_nest/games/pipe_garden/pipe_garden.dart';
import 'package:game_nest/games/pipe_garden/levels.dart' show solvedPipes;
import 'package:game_nest/games/jump_garden/jump_garden.dart';
import 'package:game_nest/games/orbit_hop/orbit_hop.dart';
import 'package:game_nest/games/signal_sort/signal_sort.dart';
import 'package:game_nest/games/beat_echo/beat_echo.dart';
import 'package:game_nest/games/balance_cargo/balance_cargo.dart';
import 'package:game_nest/games/shadow_courier/shadow_courier.dart';
import 'package:game_nest/games/pocket_curling/pocket_curling.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  test(
    'all 120 shipped layouts solve through board controls and unlock in order',
    () {
      final solutions =
          jsonDecode(
                File('test/fixtures/puzzle_solutions.json').readAsStringSync(),
              )
              as Map;
      for (final entry in solutions.entries) {
        final spec = arcadeGames.firstWhere((s) => s.id == entry.key);
        for (int level = 0; level < 30; level++) {
          final g = spec.start({'Mode': 'Classic'}, prefs) as LevelSession;
          expect(g.level, level);
          for (final int i in entry.value[level]) {
            if (g.finished) break;
            final p = g.center(i);
            if (entry.key == 'shadow_courier' || entry.key == 'parcel_sprint') {
              final int player = (g as dynamic).player;
              g.up(p, p - g.center(player));
            } else {
              g.up(p, Offset.zero);
            }
          }
          expect(
            g.result,
            'Level ${level + 1} complete!',
            reason: '${entry.key} level $level',
          );
          expect(g.best, greaterThan(0));
        }
      }
    },
  );
  test('every courier map is still winnable after a rewarded rewind', () {
    final routes = jsonDecode(
      File('test/fixtures/puzzle_solutions.json').readAsStringSync(),
    )['shadow_courier'] as List;
    final game = ShadowCourier({'Mode': 'Classic'}, prefs);
    for (int level = 0; level < game.levelCount; level++) {
      game.select(level);
      var rewound = false;
      for (final int step in routes[level]) {
        // Detour into a guard, then finish with the original safe route.
        if (!rewound) {
          final position = (game.player, game.moves);
          for (final (dx, dy) in const [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)]) {
            final trap = game.destination(game.player, dx, dy);
            if (trap == null || !game.danger(trap)) continue;
            game.walk(trap);
            expect(game.canContinueAfterGameOver, isTrue, reason: 'Map $level');
            game.continueAfterGameOver();
            expect((game.player, game.moves), position, reason: 'Map $level');
            rewound = true;
            break;
          }
        }
        game.walk(step);
      }
      expect(rewound, isTrue, reason: 'Map $level');
      expect(game.levelComplete, isTrue, reason: 'Map $level');
    }
  });
  test('every courier map has distinct patrols that block a clear walk', () {
    final game = ShadowCourier({'Mode': 'Classic'}, prefs);
    for (int level = 0; level < game.levelCount; level++) {
      game.select(level);
      final blocked = {...game.walls, game.player, game.exit};
      for (final route in game.patrols) {
        expect(route.length, greaterThanOrEqualTo(2));
        for (int i = 0; i < route.length; i++) {
          expect(route[i], inInclusiveRange(0, game.columns * game.rows - 1));
          expect(blocked.add(route[i]), isTrue, reason: 'Overlap on map $level');
          if (i > 0) expect(game.distance(route[i - 1], route[i]), 1);
        }

        // Each guard must cover a crossing that cannot be bypassed.
        final visited = {...game.walls, ...route, game.player};
        final queue = [game.player];
        for (int i = 0; i < queue.length; i++) {
          for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            final next = game.destination(queue[i], dx, dy);
            if (next != null && visited.add(next)) queue.add(next);
          }
        }
        expect(visited, isNot(contains(game.exit)), reason: 'Map $level');
      }
    }
  });
  test('courier can wait, but cannot wait in a ring or swap with a guard', () {
    final g = ShadowCourier({'Mode': 'Classic'}, prefs);
    g.walk(0); // Wall.
    g.up(g.center(2), Offset.zero); // Tap away from the courier.
    expect(g.moves, 0);
    for (final destination in [13, 12]) {
      g.select(0);
      g.walk(5);
      g.walk(9);
      expect(g.danger(13), isTrue);
      g.up(g.center(9), Offset.zero);
      expect(g.danger(13), isFalse);
      expect(g.continuous, isTrue);
      g.tick(1);
      expect(g.continuous, isFalse);
      expect(g.danger(13), isFalse);
      expect(g.moves, 3);
      g.walk(13);
      expect(g.finished, isFalse);
      g.walk(destination);
      expect(g.result, 'Spotted by a sentry');
    }
  });
  test('rewarded puzzle hints lead to finished boards', () async {
    for (final mode in lampCircuitSpec.settings['Mode']!) {
      final game = LampCircuit({'Mode':mode},prefs);
      for (int i=0; i<100 && !game.finished; i++) {
        game.up(game.center(game.solutionMove()!), Offset.zero);
      }
      expect(game.finished,isTrue);
    }
    for (int level=0; level<30; level++) {
      final pipes = PipeGarden({'Mode':'Classic'},prefs)..select(level);
      for (int i=0;i<108 && !pipes.finished;i++) {
        pipes.actions.firstWhere((a)=>a.$1=='Hint').$2();
        final cell=pipes.hintCell!;
        while (pipes.pipes[cell]!=solvedPipes[level][cell]) { pipes.rotate(cell); }
      }
      expect(pipes.levelComplete,isTrue);
    }
    final jump = JumpGarden({'Mode':'Classic'},prefs);
    while (!jump.finished) {
      final (a,b) = (await jump.findHint())!;
      expect(jump.jump(a,b),isTrue);
    }
    jump.pegs = {0,1,15};
    expect(await jump.findHint(),isNull);
  });
  test('lamp toggles are reversible on every size', () {
    for (final mode in lampCircuitSpec.settings['Mode']!) {
      final g = LampCircuit({'Mode': mode}, prefs);
      final old = List.of(g.lights);
      g.toggle(0);
      expect(
        Iterable<int>.generate(old.length).where((i) => old[i] != g.lights[i]),
        [0, 1, g.columns],
      );
      g.toggle(0);
      expect(g.lights, old);
    }
  });
  test('orbit rewards landing and ends on a miss', () {
    final g = OrbitHop({'Mode': 'Classic'}, prefs);
    g.angle = g.target;
    g.up(Offset.zero, Offset.zero);
    expect(g.best, 1);
    g.angle = g.target + 3;
    g.up(Offset.zero, Offset.zero);
    expect(g.finished, true);
  });
  test('sorting swaps rules at ten and ends after three misses', () {
    final g = SignalSort({'Mode': 'Classic'}, prefs);
    for (int i = 0; i < 10; i++) {
      g.up(Offset.zero, Offset(g.token == 1 ? 1 : -1, 0));
    }
    expect(g.swapped, true);
    expect(g.best, 10);
    g.tick(2);
    for (int i = 0; i < 3; i++) {
      g.tick(10);
    }
    expect(g.finished, true);
  });
  test('beat echo gates input and extends the sequence', () {
    final g = BeatEcho({'Mode': 'Silent'}, prefs);
    g.up(Offset.zero, Offset.zero);
    expect(g.score, 0);
    while (g.playing) {
      g.tick(1);
    }
    g.up(g.center(g.sequence.first), Offset.zero);
    expect(g.score, 1);
    expect(g.sequence.length, 2);
  });
  test('cargo locks both centre bays until four other crates are placed', () {
    final g = BalanceCargo({'Mode': 'Classic'}, prefs);
    void place(int bay) {
      g.down(const Offset(.5, .2));
      g.up(Offset((bay + .5) / 8, .7), Offset.zero);
    }

    place(3);
    place(4);
    final queue = (g.weight, g.next);
    final loads = List.of(g.loads);
    for (int i = 0; i < 20; i++) {
      place(3 + i % 2);
    }
    expect(g.score, 2);
    expect(g.loads, loads);
    expect((g.weight, g.next), queue);
    expect(g.dropsUntilOpen(3), 3);
    expect(g.dropsUntilOpen(4), 4);
    for (final bay in [2, 5, 1]) {
      g.weight = 1;
      place(bay);
    }
    expect(g.dropsUntilOpen(3), 0);
    expect(g.dropsUntilOpen(4), 1);
    place(3);
    expect(g.score, 6);
    expect(g.dropsUntilOpen(4), 0);
  });
  test('cargo can recover during the tilt countdown', () {
    final g = BalanceCargo({'Mode': 'Classic'}, prefs);
    void place(double x) {
      g.weight = 3;
      g.down(const Offset(.5, .2));
      g.up(Offset(x, .7), Offset.zero);
    }

    place(.99);
    g.tick(.6);
    place(.01);
    g.tick(.6);
    expect(g.danger, 0);
    place(.82); // The outermost bay is still locked.
    g.tick(1);
    expect(g.finished, true);
  });
  test('curling alternates six throws and scores closest stone', () {
    final g = PocketCurling({'Mode': 'Two players'}, prefs);
    for (int shot = 0; shot < 6; shot++) {
      expect(g.owner, shot % 2);
      g.down(PocketCurling.launch);
      g.up(Offset(.5 + shot * .012, .42), Offset.zero);
      for (int i = 0; i < 400 && g.sliding; i++) {
        g.tick(.016);
      }
    }
    expect(g.finished, true);
    expect(g.stones.length, 6);
  });
}
