import 'dart:async';

import 'reward_test_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/chess/chess_board.dart';
import 'package:game_nest/games/chess/chess_bot.dart';
import 'package:game_nest/games/chess/chess_engine.dart';
import 'package:game_nest/games/chess/chess_game_screen.dart';
import 'package:game_nest/games/chess/chess_models.dart';
import 'package:game_nest/games/chess/chess_piece_painter.dart';
import 'package:game_nest/models/game_model.dart';
import 'package:game_nest/screens/game_mode_screen.dart';

void main() {
  configureRewardTests();
  Future<void> play(WidgetTester tester, String from, String to) async {
    await tester.tap(find.byKey(ValueKey('chess_sq_$from')));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('chess_sq_$to')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  group('ChessEngine rules', () {
    test('initial setup has 20 legal moves for White', () {
      final engine = ChessEngine();
      expect(engine.turn, PieceColor.white);
      expect(engine.allLegalMoves().length, 20);
      expect(engine.status, ChessGameStatus.playing);
    });

    test('detects Fool\'s Mate checkmate and supports undo', () {
      final engine = ChessEngine();
      // 1. f3 e5 2. g4 Qh4#
      expect(
        engine.makeMove(
          const ChessMove(from: BoardPos(6, 5), to: BoardPos(5, 5)),
        ),
        isTrue,
      );
      expect(
        engine.makeMove(
          const ChessMove(from: BoardPos(1, 4), to: BoardPos(3, 4)),
        ),
        isTrue,
      );
      expect(
        engine.makeMove(
          const ChessMove(from: BoardPos(6, 6), to: BoardPos(4, 6)),
        ),
        isTrue,
      );
      expect(
        engine.makeMove(
          const ChessMove(from: BoardPos(0, 3), to: BoardPos(4, 7)),
        ),
        isTrue,
      );

      expect(engine.status, ChessGameStatus.checkmate);
      expect(engine.winner, PieceColor.black);

      // Undo reverses checkmate back to White's turn.
      expect(engine.undoMove(), isTrue);
      expect(engine.status, ChessGameStatus.playing);
      expect(engine.turn, PieceColor.black);
      expect(engine.winner, isNull);
    });

    test('supports en passant capture', () {
      final engine = ChessEngine();
      // 1. e4 a6 2. e5 d5 3. exd6 e.p.
      engine.makeMove(
        const ChessMove(from: BoardPos(6, 4), to: BoardPos(4, 4)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(1, 0), to: BoardPos(2, 0)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(4, 4), to: BoardPos(3, 4)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(1, 3), to: BoardPos(3, 3)),
      );

      final moves = engine.legalMovesFor(const BoardPos(3, 4));
      final epMove = moves.firstWhere((m) => m.isEnPassant);
      expect(epMove.to, const BoardPos(2, 3));

      expect(engine.makeMove(epMove), isTrue);
      expect(engine.pieceAt(const BoardPos(3, 3)), isNull);
      expect(
        engine.pieceAt(const BoardPos(2, 3)),
        const ChessPiece(color: PieceColor.white, type: PieceType.pawn),
      );
      expect(engine.capturedBlack.length, 1);
    });

    test('supports king-side castling when clear and safe', () {
      final engine = ChessEngine();
      // 1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O
      engine.makeMove(
        const ChessMove(from: BoardPos(6, 4), to: BoardPos(4, 4)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(1, 4), to: BoardPos(3, 4)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(7, 6), to: BoardPos(5, 5)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(0, 1), to: BoardPos(2, 2)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(7, 5), to: BoardPos(4, 2)),
      );
      engine.makeMove(
        const ChessMove(from: BoardPos(0, 5), to: BoardPos(3, 2)),
      );

      final kingMoves = engine.legalMovesFor(const BoardPos(7, 4));
      final castle = kingMoves.firstWhere((m) => m.isCastleKingSide);
      expect(engine.makeMove(castle), isTrue);

      expect(
        engine.pieceAt(const BoardPos(7, 6)),
        const ChessPiece(color: PieceColor.white, type: PieceType.king),
      );
      expect(
        engine.pieceAt(const BoardPos(7, 5)),
        const ChessPiece(color: PieceColor.white, type: PieceType.rook),
      );
    });

    test('generates 4 promotion options when pawn reaches last rank', () {
      final engine = ChessEngine();
      for (var r = 0; r < 8; r++) {
        for (var c = 0; c < 8; c++) {
          engine.board[r][c] = null;
        }
      }
      engine.board[7][4] = const ChessPiece(
        color: PieceColor.white,
        type: PieceType.king,
      );
      engine.board[0][7] = const ChessPiece(
        color: PieceColor.black,
        type: PieceType.king,
      );
      engine.board[1][0] = const ChessPiece(
        color: PieceColor.white,
        type: PieceType.pawn,
      );
      engine.turn = PieceColor.white;

      final moves = engine.legalMovesFor(const BoardPos(1, 0));
      expect(moves.length, 4);
      expect(moves.map((m) => m.promotion).toSet(), {
        PieceType.queen,
        PieceType.rook,
        PieceType.bishop,
        PieceType.knight,
      });
    });
  });

  group('ChessBot difficulties', () {
    test(
      'easy, medium, and hard return legal moves and hard finds mate-in-1',
      () async {
        final engine = ChessEngine();
        for (final difficulty in GameDifficulty.values) {
          final move = await ChessBot.chooseMoveAsync(
            engine,
            difficulty,
            seed: 42,
          );
          expect(move, isNotNull);
          expect(engine.allLegalMoves().contains(move), isTrue);
        }

        // Mate-in-1 position for Black: after 1. f3 e5 2. g4, Black plays Qh4#
        final mateSetup = ChessEngine();
        mateSetup.makeMove(
          const ChessMove(from: BoardPos(6, 5), to: BoardPos(5, 5)),
        );
        mateSetup.makeMove(
          const ChessMove(from: BoardPos(1, 4), to: BoardPos(3, 4)),
        );
        mateSetup.makeMove(
          const ChessMove(from: BoardPos(6, 6), to: BoardPos(4, 6)),
        );

        final hardMate = ChessBot().chooseMove(mateSetup, GameDifficulty.hard);
        expect(hardMate?.from, const BoardPos(0, 3));
        expect(hardMate?.to, const BoardPos(4, 7));

        final mediumMate = ChessBot().chooseMove(
          mateSetup,
          GameDifficulty.medium,
        );
        expect(mediumMate?.from, const BoardPos(0, 3));
        expect(mediumMate?.to, const BoardPos(4, 7));
      },
    );
  });

  group('ChessGameScreen UI', () {
    for (final width in [320.0, 360.0]) {
      testWidgets('all four pawn promotions fit at width $width', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 740);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          const MaterialApp(
            home: ChessGameScreen(
              gameMode: GameModeModel(mode: GameMode.friendMode),
            ),
          ),
        );
        for (final (from, to) in [
          ('a2', 'a4'), ('h7', 'h5'),
          ('a4', 'a5'), ('h5', 'h4'),
          ('a5', 'a6'), ('h4', 'h3'),
          ('a6', 'b7'), ('h3', 'g2'),
          ('b7', 'a8'),
        ]) {
          await play(tester, from, to);
        }
        final pieces = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(ChessPieceWidget),
        );
        expect(pieces.hitTestable(), findsNWidgets(4));
        expect(tester.takeException(), isNull);
        await tester.tap(pieces.last);
        await tester.pumpAndSettle();
        final board = tester.widget<ChessBoard>(find.byType(ChessBoard));
        expect(board.board[0][0]?.type, PieceType.knight);
      });
    }

    testWidgets('a hint must be legal before offering the reward', (tester) async {
      ChessMove? suggestion;
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: const GameModeModel(mode: GameMode.botMode),
            botMovePicker: (_, _) async => suggestion,
          ),
        ),
      );
      for (final move in [
        null,
        const ChessMove(from: BoardPos(6, 4), to: BoardPos(2, 4)),
      ]) {
        suggestion = move;
        await tester.tap(find.text('Hint'));
        await tester.pumpAndSettle();
        expect(find.text('No hint available for this position.'), findsOneWidget);
        expect(find.text('Watch ad'), findsNothing);
        expect(find.textContaining('Spend 5 coins'), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a move during hint search cancels the pending offer', (tester) async {
      final pending = Completer<ChessMove?>();
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: const GameModeModel(
              mode: GameMode.botMode,
              difficulty: GameDifficulty.easy,
            ),
            botMovePicker: (engine, difficulty) async => difficulty == GameDifficulty.hard
                ? pending.future
                : engine.allLegalMoves().first,
          ),
        ),
      );
      await tester.tap(find.text('Hint'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await play(tester, 'e2', 'e4');
      pending.complete(const ChessMove(from: BoardPos(6, 3), to: BoardPos(4, 3)));
      await tester.pumpAndSettle();
      expect(find.text('Watch ad'), findsNothing);
      expect(find.text('Hint'), findsOneWidget);
    });
    testWidgets('captured pieces stay in their strip on a narrow screen with large text', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.6)),
          child: child!,
        ),
        home: const ChessGameScreen(gameMode: GameModeModel(mode: GameMode.friendMode)),
      ));
      await play(tester, 'e2', 'e4');
      await play(tester, 'd7', 'd5');
      await play(tester, 'e4', 'd5');
      final strips = find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal);
      expect(strips, findsNWidgets(2));
      final name = find.text('Player 1 (White)');
      final before = tester.getTopLeft(name);
      await tester.drag(strips.last, const Offset(-60, 0));
      await tester.pump();
      expect(tester.getTopLeft(name), before);
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      '2 player mode supports moves, undo, flip, and back confirmation',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: ChessGameScreen(
              gameMode: GameModeModel(mode: GameMode.friendMode),
            ),
          ),
        );

        expect(find.byType(ChessBoard), findsOneWidget);
        expect(find.text("White's turn"), findsOneWidget);

        // Move White pawn e2 -> e4
        await tester.tap(find.byKey(const ValueKey('chess_sq_e2')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('chess_sq_e4')));
        await tester.pump();

        expect(find.text("Black's turn"), findsOneWidget);

        // Undo returns to White's turn
        await tester.tap(find.byIcon(Icons.undo));
        await tester.pump();
        expect(find.text("White's turn"), findsOneWidget);

        // Flip board updates cleanly
        await tester.tap(find.byIcon(Icons.swap_vert));
        await tester.pump();
        expect(find.byType(ChessBoard), findsOneWidget);

        // Back button shows exit confirmation
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        expect(find.text('Exit Game?'), findsOneWidget);
      },
    );

    testWidgets('a bot loss offers a single rewind of two moves per side', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: const GameModeModel(mode: GameMode.botMode),
            botMovePicker: (engine, _) async {
              final (from, to) = engine.moveCount == 1
                  ? ('e7', 'e5')
                  : ('d8', 'h4');
              return engine.allLegalMoves().firstWhere(
                (move) =>
                    move.from.algebraic == from && move.to.algebraic == to,
              );
            },
          ),
        ),
      );
      await play(tester, 'f2', 'f3');
      await play(tester, 'g2', 'g4');
      final reward = find.text('Watch ad to continue');
      expect(reward, findsOneWidget);
      await tester.tap(reward);
      await tester.pumpAndSettle();
      final board = tester.widget<ChessBoard>(find.byType(ChessBoard)).board;
      final initial = ChessEngine().board;
      expect(board, initial);
      expect(find.text('Your turn (White)'), findsOneWidget);

      await play(tester, 'f2', 'f3');
      await play(tester, 'g2', 'g4');
      expect(find.text('Checkmate'), findsOneWidget);
      expect(reward, findsNothing);
    });

    testWidgets('a local match never offers an ad continue', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ChessGameScreen(
            gameMode: GameModeModel(mode: GameMode.friendMode),
          ),
        ),
      );
      await play(tester, 'f2', 'f3');
      await play(tester, 'e7', 'e5');
      await play(tester, 'g2', 'g4');
      await play(tester, 'd8', 'h4');
      expect(find.text('Black wins the game!'), findsOneWidget);
      expect(find.text('Watch ad to continue'), findsNothing);
    });

    testWidgets('a win against the bot does not offer an ad continue', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: const GameModeModel(
              mode: GameMode.botMode,
              playAsWhite: false,
            ),
            botMovePicker: (engine, _) async {
              final (from, to) = engine.moveCount == 0
                  ? ('f2', 'f3')
                  : ('g2', 'g4');
              return engine.allLegalMoves().firstWhere(
                (move) =>
                    move.from.algebraic == from && move.to.algebraic == to,
              );
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await play(tester, 'e7', 'e5');
      await play(tester, 'd8', 'h4');
      expect(find.textContaining('You defeated'), findsOneWidget);
      expect(find.text('Watch ad to continue'), findsNothing);
    });

    testWidgets(
      'a draw against the bot restores the previous board on continue',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: ChessGameScreen(
              gameMode: const GameModeModel(mode: GameMode.botMode),
              botMovePicker: (engine, _) async {
                final (from, to) = engine.moveCount % 4 == 1
                    ? ('g8', 'f6')
                    : ('f6', 'g8');
                return engine.allLegalMoves().firstWhere(
                  (move) =>
                      move.from.algebraic == from && move.to.algebraic == to,
                );
              },
            ),
          ),
        );
        for (var cycle = 0; cycle < 2; cycle++) {
          await play(tester, 'g1', 'f3');
          await play(tester, 'f3', 'g1');
        }
        expect(find.text('Draw by threefold repetition.'), findsOneWidget);
        await tester.tap(find.text('Watch ad to continue'));
        await tester.pumpAndSettle();
        expect(find.text('Your turn (White)'), findsOneWidget);
        expect(
          tester
              .widget<ChessBoard>(find.byType(ChessBoard))
              .lastMove
              ?.to
              .algebraic,
          'g8',
        );
      },
    );

    testWidgets('bot mode accepts human move and replies automatically', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: const GameModeModel(
              mode: GameMode.botMode,
              difficulty: GameDifficulty.easy,
            ),
            botMovePicker: (engine, difficulty) async =>
                ChessBot().chooseMove(engine, difficulty),
          ),
        ),
      );

      expect(find.text('Your turn (White)'), findsOneWidget);
      expect(find.text('Chess • Easy'), findsOneWidget);

      // Play e2 -> e4
      await tester.tap(find.byKey(const ValueKey('chess_sq_e2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chess_sq_e4')));
      await tester.pump();

      // Wait for 220ms bot delay + async bot calculation
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // After bot replies, turn returns to White
      expect(find.text('Your turn (White)'), findsOneWidget);
    });

    testWidgets(
      'Chess setup offers Friend, four Bot difficulties and Play As below Start',
      (tester) async {
        const chessGame = GameModel(
          id: 'chess',
          title: 'Chess',
          description: 'Classic chess game',
          emoji: '♟️',
          supportsMultiplayer: true,
          supportsBot: true,
        );

        await tester.pumpWidget(
          const MaterialApp(home: GameModeScreen(game: chessGame)),
        );

        expect(find.text('Classic chess game'), findsNothing);
        expect(find.text('Play with Friend'), findsOneWidget);
        expect(find.text('Play with Bot'), findsOneWidget);
        expect(find.text('Play As'), findsNothing);

        await tester.tap(find.text('Play with Bot'));
        await tester.pumpAndSettle();

        expect(find.text('Easy'), findsOneWidget);
        expect(find.text('Medium'), findsOneWidget);
        expect(find.text('Hard'), findsOneWidget);
        expect(find.text('Extreme'), findsOneWidget);

        await tester.ensureVisible(find.text('Black'));
        expect(find.text('Play As'), findsOneWidget);
        expect(find.text('White'), findsOneWidget);
        expect(find.text('Black'), findsOneWidget);

        // Verify Play As sits below Start Game.
        final startBottom = tester.getBottomLeft(find.text('Start Game')).dy;
        final playAsTop = tester.getTopLeft(find.text('Play As')).dy;
        expect(playAsTop, greaterThan(startBottom));
      },
    );

    testWidgets('bot mode as Black flips board and lets White bot open first', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ChessGameScreen(
            gameMode: const GameModeModel(
              mode: GameMode.botMode,
              difficulty: GameDifficulty.easy,
              playAsWhite: false,
            ),
            botMovePicker: (engine, difficulty) async =>
                ChessBot().chooseMove(engine, difficulty),
          ),
        ),
      );

      // Bot opens as White after 220ms delay -> turn becomes Black's.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('Your turn (Black)'), findsOneWidget);
      expect(find.text('You (Black)'), findsOneWidget);
      expect(find.text('Bot (Easy)'), findsOneWidget);

      // Black human plays e7 -> e5 and White bot responds.
      await tester.tap(find.byKey(const ValueKey('chess_sq_e7')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chess_sq_e5')));
      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Your turn (Black)'), findsOneWidget);
    });

    testWidgets(
      'anchors board near top leaving bottom space and shows Hint only in bot mode',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 740);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 2-player mode: aligned near top, generous bottom margin, no Hint button.
        await tester.pumpWidget(
          const MaterialApp(
            home: ChessGameScreen(
              gameMode: GameModeModel(mode: GameMode.friendMode),
            ),
          ),
        );
        expect(find.text('Hint'), findsNothing);
        final boardBottom2P = tester.getBottomLeft(find.byType(ChessBoard)).dy;
        final turnTop2P = tester.getTopLeft(find.text("White's turn")).dy;
        expect(turnTop2P, lessThan(85));
        expect(740 - boardBottom2P, greaterThan(150));

        // Bot mode: shows Hint button, suggests a move, and clears after moving.
        await tester.pumpWidget(
          MaterialApp(
            home: ChessGameScreen(
              gameMode: const GameModeModel(
                mode: GameMode.botMode,
                difficulty: GameDifficulty.easy,
              ),
              botMovePicker: (engine, difficulty) async =>
                  ChessBot().chooseMove(engine, difficulty),
            ),
          ),
        );
        expect(find.text('Hint'), findsOneWidget);

        final initialBoard = tester.getRect(find.byType(ChessBoard));
        await tester.tap(find.text('Hint'));
        await tester.pumpAndSettle();
        expect(find.text('Watch ad'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.textContaining('→'), findsNothing);

        await tester.tap(find.text('Hint'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Watch ad'));
        await tester.pumpAndSettle();

        // Hint label switches from "Hint" to algebraic suggestion like "e2 → e4".
        expect(find.textContaining('→'), findsOneWidget);
        expect(tester.getRect(find.byType(ChessBoard)), initialBoard);
        final hintBoard = tester.widget<ChessBoard>(find.byType(ChessBoard));
        expect(ChessEngine().allLegalMoves(), contains(hintBoard.hintMove));

        // Clean up after async state.
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
