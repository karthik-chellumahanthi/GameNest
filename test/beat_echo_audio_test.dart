import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/beat_echo/beat_echo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('gamenest/beat_echo');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <(String, Object?)>[];
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Beat Echo plays one matching cue per flash and per player tap', () {
    final game = BeatEcho({'Mode': 'Sound on'}, prefs);
    const pattern = [0, 1, 2, 3, 3];
    game.sequence
      ..clear()
      ..addAll(pattern);
    game.up(game.center(0), Offset.zero);
    game.tick(.49);
    expect(calls, [('prepare', null)]);
    for (final pad in pattern) {
      game.tick(game.interval);
      expect(game.lit, pad);
    }
    game.tick(game.interval);
    expect(game.playing, isFalse);
    for (final pad in pattern) {
      game.up(game.center(pad), Offset.zero);
    }
    expect(game.score, 1);
    expect(calls, [
      ('prepare', null),
      for (final pad in [...pattern, ...pattern]) ('play', pad),
    ]);
    game.dispose();
  });

  test('Beat Echo Silent mode flashes pads without opening audio', () {
    final game = BeatEcho({'Mode': 'Silent'}, prefs);
    final pad = game.sequence.single;
    game.tick(.5);
    expect(game.lit, pad);
    game.tick(game.interval);
    game.up(game.center(pad), Offset.zero);
    expect(game.score, 1);
    game.cancel();
    game.dispose();
    expect(calls, isEmpty);
  });

  testWidgets('Beat Echo stops on pause and releases audio on exit', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ArcadeScreen(beatEchoSpec)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(calls.first, ('prepare', null));
    expect(calls.last.$1, 'play');
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(calls.last.$1, 'stop');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(calls.last.$1, 'release');
  });
}
