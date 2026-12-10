import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/bubble_blast/bubble_blast.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BubbleBlast game;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    game = BubbleBlast({
      'Mode': 'Classic',
    }, await SharedPreferences.getInstance());
  });
  test('all 30 campaign formations start connected above the line', () {
    expect(game.levelCount, 30);
    for (var level = 0; level < game.levelCount; level++) {
      game.select(level);
      final top = game.bubbles.keys.where((cell) => cell.$1 == game.ceiling);
      expect(game.connected(top), game.bubbles.keys.toSet());
      expect(game.bubbles.keys.every((c) =>
          game.position(c).dy + BubbleBlast.radius < BubbleBlast.danger), isTrue);
    }
  });

  test('old final level advances only if its completion record exists', () async {
    await game.prefs.setInt('bubble_blast_unlocked', 9);
    expect(game.unlocked, 9);
    await game.prefs.setInt('bubble_blast_level_9', 14);
    expect(BubbleBlast({'Mode': 'Classic'}, game.prefs).level, 10);
  });

  test('Endless carries score into a fresh wave and saves a separate best', () {
    final endless = BubbleBlast({'Mode': 'Endless'}, game.prefs);
    endless.bubbles
      ..clear()
      ..addAll({(0, 1): 0, (0, 2): 0});
    endless.current = 0;
    endless.land((0, 0));
    expect(endless.finished, isFalse);
    expect(endless.wave, 1);
    expect(endless.score, 30);
    expect(endless.bubbles, isNotEmpty);
    endless.select(0);
    expect(endless.wave, 0);
    expect(endless.score, 0);
    expect(endless.best, 30);
    expect(game.unlocked, 0);
    expect(game.best, 0);
  });

  test('a shot at a seam snaps to the matching group on either side', () {
    for (final direction in [-1, 1]) {
      game.select(0);
      game.bubbles
        ..clear()
        ..addAll({(0, 4): 1, (0, 4 + direction): 0, (0, 4 + 2 * direction): 0});
      game.current = 0;
      game.shot = const Offset(4.5, 4);
      game.aim = const Offset(0, -1);
      for (var frame = 0; frame < 60 && game.shot != null; frame++) {
        game.tick(1 / 60);
      }
      expect(game.bubbles, {(0, 4): 1});
      expect(game.score, 30);
    }
  });
  test(
    'waiting and canceling do not lower the ceiling; a bank shot settles once',
    () {
      const side = Offset(1, .86);
      game.down(side);
      game.cancel();
      game.up(side, Offset.zero);
      game.tick(.1);
      expect(game.moves, 0);
      expect(game.descent, 0);
      game.down(side);
      game.up(side, Offset.zero);
      var bounced = false;
      for (int i = 0; i < 600 && game.continuous; i++) {
        game.tick(1 / 60);
        if (game.shot != null && game.aim.dx < 0) bounced = true;
      }
      expect(bounced, isTrue);
      expect(game.continuous, isFalse);
      expect(game.moves, 1);
      expect(game.descent, closeTo(1 / 8, 1e-7));
    },
  );
  test(
    'popping a support clears its hanging bubbles before a row can enter',
    () {
      game.bubbles
        ..clear()
        ..addAll({(0, 1): 0, (0, 2): 0, (1, 1): 1});
      game.current = 0;
      game.descent = 7 / 8;
      game.land((0, 0));
      expect(game.levelComplete, isTrue);
      expect(game.unlocked, 1);
      expect(game.score, 50);
      expect(game.ceiling, 0);
    },
  );
  test(
    'fresh rows preserve alignment and contact grants only one recovery',
    () {
      game.descent = 7 / 8;
      game.current = 3;
      game.land((2, 0));
      game.tick(.1);
      expect(game.ceiling, -1);
      expect(game.descent, 0);
      expect(game.bubbles.containsKey((-1, 0)), isTrue);
      for (var r = 0; r < 10; r++) {
        game.bubbles[(r, 0)] = 1;
      }
      game.target = 1 / 8;
      game.tick(.1);
      expect(game.canContinueAfterGameOver, isTrue);
      final score = game.score;
      game.continueAfterGameOver();
      expect(game.score, score);
      expect(game.canContinueAfterGameOver, isFalse);
      expect(
        game.bubbles.keys.every(
          (c) =>
              game.position(c).dy + BubbleBlast.radius <=
              BubbleBlast.danger - 2 * BubbleBlast.spacing,
        ),
        isTrue,
      );
      expect(game.finished, isFalse);
      game.result = 'Danger line reached';
      expect(game.canContinueAfterGameOver, isFalse);
    },
  );
}
