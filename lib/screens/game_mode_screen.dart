import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../games/chess/chess_save.dart';
import 'game_help_screen.dart';
import '../models/game_model.dart';
import '../services/game_manager.dart';
import '../core/utils/constants.dart';
import '../games/chess/chess_models.dart';
import '../games/chess/chess_piece_painter.dart';

/// Game Mode Selection Screen
/// Allows user to select game mode (Friend vs Bot)
/// If Bot is selected, shows difficulty selection (Easy/Medium/Hard)
class GameModeScreen extends StatefulWidget {
  final GameModel game;

  const GameModeScreen({super.key, required this.game});

  @override
  State<GameModeScreen> createState() => _GameModeScreenState();
}

class _GameModeScreenState extends State<GameModeScreen> {
  GameMode? selectedMode;
  GameDifficulty? selectedDifficulty;
  bool playAsWhite = true;
  List<GameModeModel> _matches = const [];

  @override
  void initState() {
    super.initState();
    if (widget.game.id == 'chess') _refreshMatches();
  }

  Future<void> _refreshMatches() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final modes = [
      const GameModeModel(mode: GameMode.friendMode),
      for (final difficulty in GameDifficulty.values)
        for (final white in [true, false])
          GameModeModel(
            mode: GameMode.botMode,
            difficulty: difficulty,
            playAsWhite: white,
          ),
    ];
    setState(() {
      _matches = modes
          .where((m) => prefs.containsKey(ChessSave.key(m)))
          .toList();
    });
  }

  Future<void> _openChess(GameModeModel mode) async {
    await Navigator.pushNamed(context, '/chess', arguments: mode);
    if (mounted) await _refreshMatches();
  }

  String _matchLabel(GameModeModel mode) {
    if (mode.mode == GameMode.friendMode) return 'Two players';
    final difficulty = switch (mode.difficulty) {
      GameDifficulty.easy => 'Easy',
      GameDifficulty.hard => 'Hard',
      _ => 'Medium',
    };
    return '$difficulty bot · Play as ${mode.playAsWhite ? 'White' : 'Black'}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.game.title),
        actions: [GameHelpButton(widget.game.id)],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Game emoji and title
              Center(
                child: Column(
                  children: [
                    Text(
                      widget.game.emoji,
                      style: const TextStyle(fontSize: 64),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.game.title,
                      style: Theme.of(context).textTheme.displayMedium,
                    ),
                    if (widget.game.id != 'chess') ...[
                      const SizedBox(height: 8),
                      Text(
                        widget.game.description,
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
              if (_matches.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Resume match',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                for (final match in _matches)
                  Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(top: 8),
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: ListTile(
                      leading: const Icon(
                        Icons.play_circle_fill,
                        color: Colors.deepPurple,
                      ),
                      title: Text(_matchLabel(match)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openChess(match),
                    ),
                  ),
              ],
              const SizedBox(height: 40),

              // Mode selection section
              Text(
                'Select Game Mode',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),

              // Play with Friend button
              if (widget.game.supportsMultiplayer)
                _buildModeButton(
                  context,
                  AppConstants.playWithFriend,
                  GameMode.friendMode,
                  Icons.people,
                )
              else
                _buildDisabledModeButton(AppConstants.playWithFriend),
              const SizedBox(height: 12),

              // Play with Bot button
              if (widget.game.supportsBot)
                _buildModeButton(
                  context,
                  AppConstants.playWithBot,
                  GameMode.botMode,
                  Icons.smart_toy,
                )
              else
                _buildDisabledModeButton(AppConstants.playWithBot),

              // Difficulty selection (only shown when bot mode is selected)
              if (selectedMode == GameMode.botMode) ...[
                const SizedBox(height: 32),
                Text(
                  'Select Difficulty',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: _buildDifficultyButton(
                        context,
                        AppConstants.easyDifficulty,
                        GameDifficulty.easy,
                        '😊',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildDifficultyButton(
                        context,
                        AppConstants.mediumDifficulty,
                        GameDifficulty.medium,
                        '🤔',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildDifficultyButton(
                        context,
                        AppConstants.hardDifficulty,
                        GameDifficulty.hard,
                        '🧠',
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 32),

              // Start button
              ElevatedButton(
                onPressed:
                    selectedMode == null ||
                        (selectedMode == GameMode.botMode &&
                            selectedDifficulty == null)
                    ? null
                    : () => _startGame(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  child: Text(
                    _matches.any(
                          (m) =>
                              m.mode == selectedMode &&
                              (m.mode == GameMode.friendMode ||
                                  (m.difficulty == selectedDifficulty &&
                                      m.playAsWhite == playAsWhite)),
                        )
                        ? 'Resume Game'
                        : 'Start Game',
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              ),

              // Color side selection for Chess vs Bot (below Start button)
              if (widget.game.id == 'chess' &&
                  selectedMode == GameMode.botMode) ...[
                const SizedBox(height: 28),
                Text(
                  'Play As',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildColorButton(
                        label: 'White',
                        isWhiteOption: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildColorButton(
                        label: 'Black',
                        isWhiteOption: false,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Build mode selection button
  Widget _buildModeButton(
    BuildContext context,
    String label,
    GameMode mode,
    IconData icon,
  ) {
    final isSelected = selectedMode == mode;
    return OutlinedButton.icon(
      icon: Icon(icon),
      label: Text(label),
      onPressed: () {
        setState(() {
          selectedMode = mode;
          selectedDifficulty = null; // Reset difficulty when mode changes
          playAsWhite = true;
        });
      },
      style: OutlinedButton.styleFrom(
        side: BorderSide(
          color: isSelected ? Colors.deepPurple : Colors.grey,
          width: isSelected ? 2 : 1,
        ),
        backgroundColor: isSelected
            ? Colors.deepPurple.withValues(alpha: 0.1)
            : null,
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
    );
  }

  /// Build disabled mode button
  Widget _buildDisabledModeButton(String label) {
    return OutlinedButton(onPressed: null, child: Text(label));
  }

  /// Build difficulty selection button
  Widget _buildDifficultyButton(
    BuildContext context,
    String label,
    GameDifficulty difficulty,
    String emoji,
  ) {
    final isSelected = selectedDifficulty == difficulty;
    return OutlinedButton(
      onPressed: () {
        setState(() {
          selectedDifficulty = difficulty;
        });
      },
      style: OutlinedButton.styleFrom(
        side: BorderSide(
          color: isSelected ? Colors.amber : Colors.grey,
          width: isSelected ? 2 : 1,
        ),
        backgroundColor: isSelected
            ? Colors.amber.withValues(alpha: 0.1)
            : null,
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

  Widget _buildColorButton({
    required String label,
    required bool isWhiteOption,
  }) {
    final isSelected = playAsWhite == isWhiteOption;
    return OutlinedButton(
      onPressed: () {
        setState(() {
          playAsWhite = isWhiteOption;
        });
      },
      style: OutlinedButton.styleFrom(
        side: BorderSide(
          color: isSelected ? Colors.deepPurple : Colors.grey,
          width: isSelected ? 2 : 1,
        ),
        backgroundColor: isSelected
            ? Colors.deepPurple.withValues(alpha: 0.1)
            : null,
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ChessPieceWidget(
            piece: ChessPiece(
              color: isWhiteOption ? PieceColor.white : PieceColor.black,
              type: PieceType.king,
            ),
            size: 24,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

  /// Start the game with selected mode and difficulty
  void _startGame(BuildContext context) {
    if (selectedMode == null) return;

    final gameModeModel = GameModeModel(
      mode: selectedMode!,
      difficulty: selectedDifficulty,
      playAsWhite: playAsWhite,
    );

    if (widget.game.id == 'chess') {
      _openChess(gameModeModel);
    } else {
      GameManager.navigateToGame(context, widget.game.id, gameModeModel);
    }
  }
}
