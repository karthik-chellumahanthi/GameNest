import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'services/account_service.dart';
import 'services/ad_service.dart';
import 'services/billing_service.dart';
import 'services/game_manager.dart';
import 'services/messaging_service.dart';
import 'services/remote_config_service.dart';
import 'screens/game_mode_screen.dart';
import 'screens/home_screen.dart';
import 'widgets/remote_config_gate.dart';
import 'games/emoji_pop/emoji_pop_game.dart';
import 'games/memory/screens/memory_game_screen.dart';
import 'games/chess/chess_game_screen.dart';
import 'games/sudoku/screens/sudoku_screens.dart';
import 'games/sudoku/controllers/sudoku_controller.dart';
import 'games/fruit_merge/fruit_merge_game_screen.dart';
import 'games/tictactoe/tictactoe_game_screen.dart';
import 'games/ludo/player_setup_screen.dart';
import 'models/game_model.dart';

import 'games/arcade/catalog.dart';
import 'games/arcade/game_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    MessagingService.instance.registerBackgroundHandler();
  }
  await RemoteConfigService.instance.initialize();
  await AccountService.instance.initialize();
  unawaited(BillingService.instance.initialize());
  unawaited(MessagingService.instance.initialize());
  runApp(const GameNestApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (RemoteConfigService.instance.state.value.adsEnabled) {
      unawaited(AdService.instance.ensureInitialized());
    }
  });
}

/// GameNest App - Root widget
/// Main application entry point with routing configuration
class GameNestApp extends StatelessWidget {
  const GameNestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: MessagingService.instance.navigatorKey,
      scaffoldMessengerKey: MessagingService.instance.scaffoldMessengerKey,
      title: 'GameNest',
      theme: AppTheme.lightTheme,
      debugShowCheckedModeBanner: false,
      builder: (_, navigator) => RemoteConfigGate(child: navigator!),
      home: const OptionalUpdatePrompt(child: HomeScreen()),
      routes: {
        for (final game in arcadeGames)
          '/${game.id}': (_) => ArcadeScreen(game),
      },
      // Named routes for all games
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/memory':
            final args = settings.arguments;
            if (args is GameModeModel) {
              return MaterialPageRoute(
                builder: (context) => MemoryGameScreen(gameMode: args),
              );
            }
            return MaterialPageRoute(
              builder: (context) => GameModeScreen(
                game: GameManager().getGameById('memory')!,
              ),
            );
          case '/chess':
            final args = settings.arguments;
            if (args is GameModeModel) {
              return MaterialPageRoute(
                builder: (context) => ChessGameScreen(gameMode: args),
              );
            }
            return MaterialPageRoute(
              builder: (context) => GameModeScreen(
                game: GameManager().getGameById('chess')!,
              ),
            );
          case '/emoji_pop':
            return MaterialPageRoute(
              builder: (context) => EmojiPopGame(),
            );
          case '/sudoku':
            return MaterialPageRoute(
              builder: (context) => ChangeNotifierProvider(
                create: (_) => SudokuController(),
                child: const SudokuDifficultyScreen(),
              ),
            );
          case '/fruit_merge':
            return MaterialPageRoute(
              builder: (context) => const FruitMergeGameScreen(),
            );
          case '/tictactoe':
            if (settings.arguments is! GameModeModel) {
              return MaterialPageRoute(
                builder: (_) => GameModeScreen(
                  game: GameManager().getGameById('tictactoe')!,
                ),
              );
            }
            return MaterialPageRoute(
              builder: (context) => const TicTacToeScreen(),
              settings: settings,
            );
          case '/ludo':
            return MaterialPageRoute(
              builder: (context) => const PlayerSetupScreen(),
              settings: settings,
            );
          default:
            return MaterialPageRoute(builder: (context) => const HomeScreen());
        }
      },
    );
  }
}
