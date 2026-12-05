import 'package:flutter/material.dart';
import '../games/game_guides.dart';
import '../services/game_manager.dart';

class GameHelpButton extends StatelessWidget {
  const GameHelpButton(this.gameId, {super.key, this.color});
  final String gameId;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final game = GameManager().getGameById(gameId)!;
    return IconButton(
      tooltip: 'Help for ${game.title}',
      icon: Icon(Icons.help_outline, color: color),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GameHelpScreen(gameId: game.id, title: game.title),
        ),
      ),
    );
  }
}

class GameHelpScreen extends StatelessWidget {
  const GameHelpScreen({super.key, required this.gameId, required this.title});
  final String gameId, title;

  @override
  Widget build(BuildContext context) {
    final guide = gameGuides[gameId]!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('How to play')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(title, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                Text(guide.goal, style: theme.textTheme.titleMedium),
                for (final (heading, body) in guide.steps) ...[
                  const SizedBox(height: 22),
                  Semantics(
                    header: true,
                    child: Text(heading, style: theme.textTheme.titleLarge),
                  ),
                  const SizedBox(height: 5),
                  Text(body, style: theme.textTheme.bodyLarge),
                ],
                for (final example in guide.examples) ...[
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              example.title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ExcludeSemantics(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  children: [
                                    for (final row in example.rows)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (final cell in row)
                                            Container(
                                              width: 40,
                                              height: 40,
                                              alignment: Alignment.center,
                                              margin: const EdgeInsets.all(1),
                                              decoration: BoxDecoration(
                                                color: cell == '·'
                                                    ? theme
                                                          .colorScheme
                                                          .surfaceContainerHighest
                                                    : theme
                                                          .colorScheme
                                                          .secondaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: FittedBox(
                                                child: Text(
                                                  cell,
                                                  style: theme
                                                      .textTheme
                                                      .titleLarge
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .onSecondaryContainer,
                                                      ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            example.caption,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
