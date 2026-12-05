// player_setup_screen.dart
//
// Lets the user configure the match before starting: number of players,
// human/bot per slot, and optional Team Mode (4 players only, A+C vs B+D
// diagonal teams as specified).

import 'package:flutter/material.dart';
import '../../screens/game_help_screen.dart';
import 'ludo_models.dart';
import 'ludo_board.dart' show kPlayerColors;
import 'ludo_game_screen.dart';

class PlayerSetupScreen extends StatefulWidget {
  const PlayerSetupScreen({super.key});

  @override
  State<PlayerSetupScreen> createState() => _PlayerSetupScreenState();
}

class _PlayerSetupScreenState extends State<PlayerSetupScreen> {
  int playerCount = 4;
  bool teamMode = false;

  // Fixed slot order/colors: A=Red, B=Green, C=Yellow, D=Blue.
  static const List<String> slotIds = ['A', 'B', 'C', 'D'];
  static const List<PlayerColorEnum> slotColors = [
    PlayerColorEnum.red,
    PlayerColorEnum.green,
    PlayerColorEnum.yellow,
    PlayerColorEnum.blue,
  ];

  late List<PlayerType> slotTypes = List.generate(
    4,
    (i) => i == 0 ? PlayerType.human : PlayerType.bot,
  );

  /// In 2-player mode, use diagonally opposite corners (Red top-left vs
  /// Yellow bottom-right) instead of adjacent top corners.
  List<PlayerColorEnum> get _activeColors => playerCount == 2
      ? const [PlayerColorEnum.red, PlayerColorEnum.yellow]
      : slotColors.sublist(0, playerCount);

  @override
  Widget build(BuildContext context) {
    final activeColors = _activeColors;
    final hidePlayerSetup = playerCount == 4 && teamMode;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ludo — Player Setup'),
        actions: const [GameHelpButton('ludo')],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _SectionTitle('Number of Players'),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 2, label: Text('2 Players')),
                ButtonSegment(value: 3, label: Text('3 Players')),
                ButtonSegment(value: 4, label: Text('4 Players')),
              ],
              selected: {playerCount},
              onSelectionChanged: (s) {
                setState(() {
                  playerCount = s.first;
                  if (playerCount < 4) teamMode = false;
                });
              },
            ),
            if (!hidePlayerSetup) ...[
              const SizedBox(height: 24),
              _SectionTitle('Players'),
              const SizedBox(height: 8),
              ...List.generate(
                playerCount,
                (i) => _buildPlayerSlot(i, activeColors[i]),
              ),
            ],
            const SizedBox(height: 24),
            _SectionTitle('Team Mode'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enable Team Mode (4 players only)'),
              subtitle: const Text(
                'Team A = Player A + Player C  •  Team B = Player B + Player D',
              ),
              value: teamMode,
              onChanged: playerCount == 4
                  ? (v) => setState(() => teamMode = v)
                  : null,
            ),
            if (teamMode) _buildTeamPreview(),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: _startGame,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start Game'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerSlot(int i, PlayerColorEnum slotColor) {
    final color = kPlayerColors[slotColor]!;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(backgroundColor: color, radius: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text('Player ${slotIds[i]}  •  ${slotColor.label}'),
                ),
              ],
            ),
            SegmentedButton<PlayerType>(
              segments: const [
                ButtonSegment(
                  value: PlayerType.human,
                  label: Text('Human'),
                  icon: Icon(Icons.person),
                ),
                ButtonSegment(
                  value: PlayerType.bot,
                  label: Text('Bot'),
                  icon: Icon(Icons.smart_toy),
                ),
              ],
              selected: {slotTypes[i]},
              onSelectionChanged: (s) => setState(() => slotTypes[i] = s.first),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTeamPreview() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: _TeamChip(
              label: 'Team A',
              members: 'Player A + Player C',
              color: kPlayerColors[PlayerColorEnum.red]!,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _TeamChip(
              label: 'Team B',
              members: 'Player B + Player D',
              color: kPlayerColors[PlayerColorEnum.green]!,
            ),
          ),
        ],
      ),
    );
  }

  void _startGame() {
    final activeColors = _activeColors;
    final players = List.generate(playerCount, (i) {
      String? teamId;
      if (teamMode) {
        teamId = (i == 0 || i == 2) ? 'team_a' : 'team_b';
      }
      return LudoPlayer(
        id: slotIds[i],
        color: activeColors[i],
        type: teamMode ? PlayerType.human : slotTypes[i],
        teamId: teamId,
      );
    });

    final teams = teamMode
        ? [
            Team(id: 'team_a', name: 'Team A', playerIds: const ['A', 'C']),
            Team(id: 'team_b', name: 'Team B', playerIds: const ['B', 'D']),
          ]
        : <Team>[];

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            LudoGameScreen(players: players, teamMode: teamMode, teams: teams),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
  );
}

class _TeamChip extends StatelessWidget {
  const _TeamChip({
    required this.label,
    required this.members,
    required this.color,
  });
  final String label;
  final String members;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 4),
          Text(members, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
