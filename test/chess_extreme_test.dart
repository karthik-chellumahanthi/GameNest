import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/theme/app_theme.dart';
import 'package:game_nest/games/chess/chess_board.dart';
import 'package:game_nest/games/chess/chess_bot.dart';
import 'package:game_nest/games/chess/chess_engine.dart';
import 'package:game_nest/games/chess/chess_game_screen.dart';
import 'package:game_nest/games/chess/chess_models.dart';
import 'package:game_nest/games/chess/chess_save.dart';
import 'package:game_nest/games/chess/chess_worker.dart';
import 'package:game_nest/models/game_model.dart';
import 'package:game_nest/screens/game_mode_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

const _extreme = GameModeModel(
  mode: GameMode.botMode,
  difficulty: GameDifficulty.extreme,
);
String _code(ChessMove m) => '${m.from}${m.to}${m.promotion?.symbol ?? ""}';
ChessMove _legal(ChessEngine g, String code) =>
    g.allLegalMoves().singleWhere((m) => _code(m) == code);

ChessEngine _play(String line) {
  final game = ChessEngine();
  for (final move in line.split(' ')) {
    expect(game.makeMove(_legal(game, move)), isTrue);
  }
  return game;
}

// Board field of a FEN, White to move. No extra state unless specified.
ChessEngine _position(String fen, {bool castling = false}) {
  final game = ChessEngine()
    ..castling = CastlingRights(
      whiteKingSide: castling,
      whiteQueenSide: castling,
      blackKingSide: castling,
      blackQueenSide: castling,
    );
  game.board = [
    for (final row in fen.split('/'))
      [
        for (final letter in row.split(''))
          if (int.tryParse(letter) case final count?)
            ...List<ChessPiece?>.filled(count, null)
          else
            ChessPiece(
              color: letter == letter.toUpperCase()
                  ? PieceColor.white
                  : PieceColor.black,
              type: PieceType.values['pnbrqk'.indexOf(letter.toLowerCase())],
            ),
      ],
  ];
  return game;
}

void main() {
  configureRewardTests();

  test('legal search trees match standard counts, including special moves', () {
    for (final (game, depth, count) in [
      (ChessEngine(), 4, 197281),
      (
        _position(
          'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R',
          castling: true,
        ),
        3,
        97862,
      ),
      (_position('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8'), 3, 2812),
      (
        _position(
          'rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R',
          castling: true,
        ),
        3,
        62379,
      ),
    ]) {
      final key = game.positionKey;
      expect(
        ChessBot.countSearchPositions(game, 1),
        game.allLegalMoves().length,
      );
      expect(ChessBot.countSearchPositions(game, depth), count);
      expect(game.positionKey, key);
    }
  });

  test('a phantom en passant target no longer hides threefold repetition', () {
    final game = _play('a2a4 g8f6 g1f3 f6g8 f3g1 g8f6 g1f3 f6g8 f3g1');
    expect(game.status, ChessGameStatus.drawThreefold);
    expect(ChessBot().chooseMove(game, GameDifficulty.extreme), isNull);
    game.undoMove();
    expect(game.status.isGameOver, isFalse);
    final ep = _play('e2e4 d7d5 e4e5 f7f5');
    expect(ep.positionKey, endsWith('|f6'));
    expect(_legal(ep, 'e5f6').isEnPassant, isTrue);
  });

  test('Medium, Hard and Extreme take mate instead of material', () {
    final game = _play('f2f3 e7e5 g2g4');
    final key = game.positionKey;
    for (final difficulty in GameDifficulty.values.skip(1)) {
      final bot = ChessBot(random: Random(4));
      final move = bot.chooseMove(game, difficulty)!;
      expect(_code(move), 'd8h4');
      expect(game.positionKey, key);
      expect(game.moveCount, 3);
    }
  });

  test('Hard converts both rook and queen endings against resistance', () {
    final bot = ChessBot();
    for (final piece in ['R', 'Q']) {
      final game = _position('8/7k/8/8/4K3/3${piece}4/8/8');
      while (!game.status.isGameOver && game.moveCount < 64) {
        final move = bot.chooseMove(game, GameDifficulty.hard)!;
        expect(game.makeMove(move), isTrue);
      }
      expect(game.winner, PieceColor.white, reason: piece);
    }
  });

  test(
    'Extreme selects a legal fallback immediately on timeout and can search again',
    () {
      final game = _play('d2d4 h7h6');
      final bot = ChessBot();
      expect(
        game.allLegalMoves(),
        contains(
          bot.chooseMove(
            game,
            GameDifficulty.extreme,
            budget: Duration.zero,
            useBook: false,
          ),
        ),
      );
      expect(bot.lastDepth, 0);
      final tactical = _position('4k3/8/8/8/3q4/8/3R4/4K3');
      expect(
        _code(
          bot.chooseMove(
            tactical,
            GameDifficulty.extreme,
            budget: const Duration(milliseconds: 300),
          )!,
        ),
        'd2d4',
      );
      expect(bot.lastNodes, greaterThan(1));
      expect(bot.lastDepth, greaterThan(0));
    },
  );

  test(
    'worker handles opening, reuse, cancellation, restart and a new search',
    () async {
      final worker = ChessWorker();
      addTearDown(worker.stop);
      final game = ChessEngine();
      final first = await worker.choose(game, GameDifficulty.extreme);
      expect(['e2e4', 'd2d4', 'g1f3', 'c2c4'], contains(_code(first!)));
      game.makeMove(first);
      expect(
        game.allLegalMoves(),
        contains(await worker.choose(game, GameDifficulty.hard)),
      );
      final search = worker.choose(_play('e2e4 h7h6'), GameDifficulty.extreme);
      worker.stop();
      expect(await search, isNull);
      final mate = _play('f2f3 e7e5 g2g4');
      expect(
        _code((await worker.choose(mate, GameDifficulty.extreme))!),
        'd8h4',
      );
    },
  );

  test(
    'nine distinct slots preserve Extreme hints, continue usage and undo',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final modes = [
        const GameModeModel(mode: GameMode.friendMode),
        for (final d in GameDifficulty.values)
          for (final white in [true, false])
            GameModeModel(
              mode: GameMode.botMode,
              difficulty: d,
              playAsWhite: white,
            ),
      ];
      expect(modes.map(ChessSave.key).toSet(), hasLength(9));
      final game = _play('e2e4 c7c5');
      final hint = _legal(game, 'g1f3');
      await ChessSave(game, true, true, hint).write(prefs, _extreme);
      expect(
        modes.where((m) => ChessSave.read(prefs, m) != null),
        hasLength(1),
      );
      final restored = ChessSave.read(prefs, _extreme)!;
      expect(restored.hint, hint);
      expect(restored.usedContinue, isTrue);
      expect(restored.flipped, isTrue);
      expect(restored.engine.positionCounts, game.positionCounts);
      restored.engine.undoMove();
      expect(restored.engine.positionKey, _play('e2e4').positionKey);
    },
  );

  testWidgets(
    'only Chess offers a fourth level and both rows fit on a narrow phone',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      for (final id in ['chess', 'memory', 'tictactoe']) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: GameModeScreen(
                key: ValueKey(id),
                game: GameModel(id: id, title: id, description: '', emoji: '♟'),
              ),
            ),
          ),
        );
        final bot = find.text('Play with Bot');
        await tester.ensureVisible(bot);
        await tester.tap(bot);
        await tester.pumpAndSettle();
        final extreme = find.text('Extreme');
        if (id == 'chess') {
          expect(extreme, findsOneWidget);
          await tester.ensureVisible(extreme);
          expect(
            tester.getCenter(find.text('Hard')).dy,
            tester.getCenter(extreme).dy,
          );
          expect(
            tester.getCenter(find.text('Easy')).dy,
            lessThan(tester.getCenter(extreme).dy),
          );
          await tester.tap(extreme);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Black'));
          expect(tester.takeException(), isNull);
        } else {
          expect(extreme, findsNothing);
          expect(find.text('Hard'), findsOneWidget);
        }
      }
    },
  );

  for (final size in [
    const Size(360, 720),
    const Size(390, 844),
    const Size(320, 568),
  ]) {
    final largeText = size.width == 320;
    testWidgets(
      'Chess setup on $size with all nine slots and a navigation bar',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        addTearDown(tester.view.reset);
        final prefs = await SharedPreferences.getInstance();
        final save = ChessSave(_play('e2e4'), false, false, null);
        await save.write(prefs, const GameModeModel(mode: GameMode.friendMode));
        for (final difficulty in GameDifficulty.values) {
          for (final white in [true, false]) {
            await save.write(
              prefs,
              GameModeModel(
                mode: GameMode.botMode,
                difficulty: difficulty,
                playAsWhite: white,
              ),
            );
          }
        }
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(largeText ? 1.6 : 1)),
              child: child!,
            ),
            home: const GameModeScreen(
              game: GameModel(
                id: 'chess',
                title: 'Chess',
                description: '',
                emoji: '♟️',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final resume = find.text('Resume Game');
        expect(resume, findsOneWidget);
        expect(find.text('Two players'), findsNothing);
        await tester.tap(resume);
        await tester.pumpAndSettle();
        expect(find.byType(ListTile), findsNWidgets(9));
        final lastMatch = find.text('Extreme bot · Play as Black');
        await tester.ensureVisible(lastMatch);
        await tester.pumpAndSettle();
        expect(lastMatch.hitTestable(), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        final bot = find.text('Play with Bot');
        await tester.ensureVisible(bot);
        await tester.tap(bot);
        await tester.pumpAndSettle();
        final scroll = tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position;
        if (largeText) {
          expect(scroll.maxScrollExtent, greaterThan(0));
          await tester.ensureVisible(find.text('Extreme'));
        } else {
          expect(scroll.maxScrollExtent, 0);
          await tester.drag(
            find.text('Select Difficulty'),
            const Offset(0, -120),
          );
          await tester.pumpAndSettle();
          expect(scroll.pixels, 0);
        }
        await tester.tap(find.text('Extreme'));
        await tester.pumpAndSettle();
        expect(find.text('Continue Match'), findsOneWidget);
        expect(resume, findsOneWidget);
        if (largeText) await tester.ensureVisible(find.text('Black'));
        for (final label in ['White', 'Black']) {
          final option = find.widgetWithText(OutlinedButton, label);
          expect(option.hitTestable(), findsOneWidget);
          expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
          expect(
            tester.getBottomLeft(option).dy,
            lessThanOrEqualTo(size.height - 48),
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Extreme as Black opens the correct saved match', (tester) async {
    const mode = GameModeModel(
      mode: GameMode.botMode,
      difficulty: GameDifficulty.extreme,
      playAsWhite: false,
    );
    final prefs = await SharedPreferences.getInstance();
    await ChessSave(_play('e2e4'), true, false, null).write(prefs, mode);
    await tester.pumpWidget(
      MaterialApp(
        home: const GameModeScreen(
          game: GameModel(
            id: 'chess',
            title: 'Chess',
            description: '',
            emoji: '♟',
          ),
        ),
        routes: {
          '/chess': (context) => ChessGameScreen(
            gameMode:
                ModalRoute.of(context)!.settings.arguments as GameModeModel,
          ),
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume Game'));
    await tester.pumpAndSettle();
    final match = find.text('Extreme bot · Play as Black');
    await tester.ensureVisible(match);
    await tester.tap(match);
    await tester.pumpAndSettle();
    expect(find.text('Your turn (Black)'), findsOneWidget);
    final board = tester.widget<ChessBoard>(find.byType(ChessBoard));
    expect(board.flipped, isTrue);
    expect(_code(board.lastMove!), 'e2e4');
  });

  testWidgets(
    'Restart stops a pending reply and Cancel requests just one replacement',
    (tester) async {
      final stale = Completer<ChessMove?>();
      final replies = <GameDifficulty>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: _extreme,
            botMovePicker: (engine, difficulty) async {
              replies.add(difficulty);
              if (replies.length == 1) return stale.future;
              return _legal(engine, 'e7e5');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final square in ['e2', 'e4']) {
        await tester.tap(find.byKey(ValueKey('chess_sq_$square')));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('Restart'));
      await tester.pumpAndSettle();
      stale.complete(_legal(_play('e2e4'), 'c7c5'));
      await tester.pump();
      ChessBoard board() => tester.widget<ChessBoard>(find.byType(ChessBoard));
      expect(_code(board().lastMove!), 'e2e4');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_code(board().lastMove!), 'e7e5');
      expect(replies, [GameDifficulty.extreme, GameDifficulty.extreme]);
      await tester.tap(find.byTooltip('Restart'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restart'));
      await tester.pumpAndSettle();
      expect(board().lastMove, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(ChessSave.read(prefs, _extreme), isNull);
    },
  );

  testWidgets('a paused Extreme turn ignores stale answers and resumes once', (
    tester,
  ) async {
    final pending = <Completer<ChessMove?>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ChessGameScreen(
          gameMode: const GameModeModel(
            mode: GameMode.botMode,
            difficulty: GameDifficulty.extreme,
            playAsWhite: false,
          ),
          botMovePicker: (game, difficulty) {
            expect(difficulty, GameDifficulty.extreme);
            final reply = Completer<ChessMove?>();
            pending.add(reply);
            return reply.future;
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(pending, hasLength(1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.tap(find.text('Resume'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(pending, hasLength(2));
    pending.first.complete(_legal(ChessEngine(), 'e2e4'));
    await tester.pump();
    ChessBoard board() => tester.widget<ChessBoard>(find.byType(ChessBoard));
    expect(board().lastMove, isNull);
    pending.last.complete(_legal(ChessEngine(), 'd2d4'));
    await tester.pumpAndSettle();
    expect(_code(board().lastMove!), 'd2d4');
    expect(find.text('Your turn (Black)'), findsOneWidget);
  });

  testWidgets(
    'an Extreme hint uses the stronger search and persists after the reward',
    (tester) async {
      final requests = <GameDifficulty>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: _extreme,
            botMovePicker: (game, difficulty) async {
              requests.add(difficulty);
              return _legal(game, 'g1f3');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hint'));
      await tester.pumpAndSettle();
      expect(requests, [GameDifficulty.extreme]);
      expect(
        tester.widget<ChessBoard>(find.byType(ChessBoard)).hintMove,
        isNull,
      );
      await tester.tap(find.text('Watch ad'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(_code(ChessSave.read(prefs, _extreme)!.hint!), 'g1f3');
      expect(
        _code(tester.widget<ChessBoard>(find.byType(ChessBoard)).hintMove!),
        'g1f3',
      );
    },
  );
}
