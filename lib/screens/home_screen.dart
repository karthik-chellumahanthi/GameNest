import 'dart:async';

import 'package:flutter/material.dart';
import '../services/announcements_service.dart';
import '../services/coin_wallet.dart';
import '../core/widgets/game_card.dart';
import '../services/game_manager.dart';
import '../models/game_model.dart';
import '../games/emoji_pop/emoji_pop_game.dart';
import '../games/ludo/player_setup_screen.dart';
import 'game_mode_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'store_screen.dart';

import '../games/arcade/catalog.dart';

/// Home Screen - Displays all available games in a grid
/// Users can tap on any game to select it
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool searching = false;
  String query = '';

  @override
  void initState() {
    super.initState();
    CoinWallet.instance.load();
    unawaited(AnnouncementsService.instance.initialize());
  }

  void closeSearch() => setState(() {
    searching = false;
    query = '';
  });

  @override
  Widget build(BuildContext context) {
    final gameManager = GameManager();
    final games = gameManager
        .getAvailableGames()
        .where(
          (game) =>
              game.title.toLowerCase().contains(query.trim().toLowerCase()),
        )
        .toList();
    final width = MediaQuery.sizeOf(context).width;
    final columns = width < 600 ? 2 : (width ~/ 210).clamp(3, 8);

    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && searching) closeSearch();
      },
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: 118,
          leading: Row(
            children: [
              const SizedBox(width: 12),
              IconButton(
                tooltip: 'Store',
                iconSize: 30,
                color: const Color(0xFF80FFDB),
                icon: const Icon(Icons.storefront),
                onPressed: () async {
                  FocusScope.of(context).unfocus();
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StoreScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              Flexible(
                child: ValueListenableBuilder<int>(
                  valueListenable: CoinWallet.instance.balance,
                  builder: (_, coins, child) => Tooltip(
                    message: '$coins coins',
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.monetization_on,
                            color: Colors.amber,
                            size: 18,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '$coins',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          title: searching
              ? TextField(
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  cursorColor: Colors.white,
                  decoration: const InputDecoration(
                    hintText: 'Search games',
                    hintStyle: TextStyle(color: Colors.white70),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white54),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white, width: 2),
                    ),
                  ),
                  onChanged: (value) => setState(() => query = value),
                )
              : const Text('GameNest'),
          actions: [
            IconButton(
              tooltip: searching ? 'Close search' : 'Search games',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: Icon(searching ? Icons.close : Icons.search),
              onPressed: searching
                  ? closeSearch
                  : () => setState(() => searching = true),
            ),
            ValueListenableBuilder<AnnouncementsSnapshot>(
              valueListenable: AnnouncementsService.instance.state,
              builder: (context, announcements, _) {
                final unread = announcements.unreadCount;
                return IconButton(
                  tooltip: unread > 0
                      ? 'Notifications ($unread unread)'
                      : 'Notifications',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  icon: Badge.count(
                    count: unread,
                    isLabelVisible: unread > 0,
                    backgroundColor: const Color(0xFFFF5252),
                    child: Icon(
                      unread > 0
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none_rounded,
                    ),
                  ),
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    );
                  },
                );
              },
            ),
            IconButton(
              tooltip: 'Profile',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: () {
                FocusScope.of(context).unfocus();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProfileScreen(),
                  ),
                );
              },
            ),
            const SizedBox(width: 4),
          ],
          elevation: 0,
        ),
        body: games.isEmpty
            ? const Center(child: Text('No matching games'))
            : Padding(
                padding: const EdgeInsets.all(12.0),
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent:
                        ((width - 24 - 12 * (columns - 1)) / columns)
                            .clamp(
                              208.0 * MediaQuery.textScalerOf(context).scale(1),
                              double.infinity,
                            )
                            .toDouble(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: games.length,
                  itemBuilder: (context, index) {
                    final game = games[index];
                    return GameCard(
                      title: game.title,
                      description: game.description,
                      emoji: game.emoji,
                      iconAsset:
                          game.iconAsset ?? 'assets/arcade/${game.id}_icon.webp',
                      onTap: () => _handleGameTap(context, game),
                    );
                  },
                ),
              ),
      ),
    );
  }

  /// Handle game card tap - navigate appropriately based on game type
  void _handleGameTap(BuildContext context, GameModel game) {
    if (arcadeGames.any((spec) => spec.id == game.id)) {
      Navigator.pushNamed(context, '/${game.id}');
      return;
    }
    // For single-player games, go directly to game screen
    if (!game.supportsMultiplayer && !game.supportsBot) {
      if (game.id == 'sudoku') {
        Navigator.pushNamed(context, '/sudoku');
      } else if (game.id == 'fruit_merge') {
        Navigator.pushNamed(context, '/fruit_merge');
      } else if (game.id == 'emoji_pop') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EmojiPopGame()),
        );
      }
      return;
    }

    if (game.id == 'ludo') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PlayerSetupScreen()),
      );
      return;
    }

    // For other multiplayer games, show mode selection screen
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => GameModeScreen(game: game)),
    );
  }
}
