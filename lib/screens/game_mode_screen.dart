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
/// Only Chess offers a fourth bot difficulty.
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

  bool get _isChess => widget.game.id == 'chess';

  @override
  void initState() {
    super.initState();
    if (_isChess) _refreshMatches();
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
    final difficulty = (mode.difficulty ?? GameDifficulty.medium).label;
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
      body: _isChess
          ? SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: LayoutBuilder(
                    builder: (context, space) =>
                        _buildSetup(compact: space.maxHeight < 640),
                  ),
                ),
              ),
            )
          : _buildSetup(),
    );
  }

  Future<void> _pickMatch() async {
    final selected = await showDialog<GameModeModel>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Saved matches'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final match in _matches)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  leading: match.mode == GameMode.friendMode
                      ? const Icon(Icons.people, color: Colors.deepPurple)
                      : _king(match.playAsWhite),
                  title: Text(_matchLabel(match)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(dialogContext, match),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (mounted && selected != null) await _openChess(selected);
  }

  Widget _chessHeader(bool compact) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          widget.game.emoji,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: compact ? 40 : 48, height: 1.1),
        ),
        const SizedBox(width: 12),
        if (_matches.isEmpty)
          Flexible(
            child: Text(
              widget.game.title,
              style: Theme.of(context).textTheme.displayMedium,
            ),
          )
        else
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: _pickMatch,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.play_circle_fill),
              label: const Text('Resume Game'),
            ),
          ),
      ],
    );
  }

  Widget _buildSetup({bool compact = false}) {
    final sectionGap = compact ? 12.0 : 20.0;
    final labelGap = compact ? 6.0 : 10.0;
    final rowGap = compact ? 8.0 : 12.0;
    final heading = Theme.of(context).textTheme.headlineSmall;
    final hasSelectedSave = _matches.any(
      (m) =>
          m.mode == selectedMode &&
          (m.mode == GameMode.friendMode ||
              (m.difficulty == selectedDifficulty &&
                  m.playAsWhite == playAsWhite)),
    );
    // Let the controls take their natural height. Only overflow can scroll.
    return SingleChildScrollView(
      primary: _isChess ? false : null,
      physics: _isChess ? const ClampingScrollPhysics() : null,
      padding: _isChess
          ? EdgeInsets.symmetric(horizontal: 20, vertical: compact ? 12 : 20)
          : const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isChess)
            _chessHeader(compact)
          else
            Center(
              child: Column(
                children: [
                  Text(widget.game.emoji, style: const TextStyle(fontSize: 64)),
                  const SizedBox(height: 16),
                  Text(
                    widget.game.title,
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.game.description,
                    style: Theme.of(context).textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          SizedBox(height: _isChess ? sectionGap : 40),
          Text('Select Game Mode', style: heading),
          SizedBox(height: _isChess ? labelGap : 16),
          if (widget.game.supportsMultiplayer)
            _buildModeButton(
              context,
              AppConstants.playWithFriend,
              GameMode.friendMode,
              Icons.people,
            )
          else
            _buildDisabledModeButton(AppConstants.playWithFriend),
          SizedBox(height: rowGap),
          if (widget.game.supportsBot)
            _buildModeButton(
              context,
              AppConstants.playWithBot,
              GameMode.botMode,
              Icons.smart_toy,
            )
          else
            _buildDisabledModeButton(AppConstants.playWithBot),

          if (selectedMode == GameMode.botMode) ...[
            SizedBox(height: _isChess ? sectionGap : 32),
            Text('Select Difficulty', style: heading),
            SizedBox(height: _isChess ? labelGap : 16),
            if (_isChess) ...[
              _difficultyRow(const [
                GameDifficulty.easy,
                GameDifficulty.medium,
              ]),
              SizedBox(height: rowGap),
              _difficultyRow(const [
                GameDifficulty.hard,
                GameDifficulty.extreme,
              ]),
            ] else
              _difficultyRow(const [
                GameDifficulty.easy,
                GameDifficulty.medium,
                GameDifficulty.hard,
              ]),
          ],

          SizedBox(height: _isChess ? sectionGap : 32),
          ElevatedButton(
            style: _isChess
                ? ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 12,
                    ),
                  )
                : null,
            onPressed:
                selectedMode == null ||
                    (selectedMode == GameMode.botMode &&
                        selectedDifficulty == null)
                ? null
                : () => _startGame(context),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: _isChess ? 0 : 16),
              child: Text(
                hasSelectedSave ? 'Continue Match' : 'Start Game',
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ),

          if (_isChess && selectedMode == GameMode.botMode) ...[
            SizedBox(height: sectionGap),
            Text('Play As', style: heading),
            SizedBox(height: labelGap),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: _buildColorButton(label: 'White', isWhiteOption: true),
                ),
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
    );
  }

  Widget _difficultyRow(List<GameDifficulty> levels) => Row(
    spacing: 12,
    children: [
      for (final level in levels)
        Expanded(child: _buildDifficultyButton(level)),
    ],
  );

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
        minimumSize: _isChess ? const Size(0, 48) : null,
        padding: EdgeInsets.symmetric(vertical: _isChess ? 10 : 16),
      ),
    );
  }

  /// Build disabled mode button
  Widget _buildDisabledModeButton(String label) {
    return OutlinedButton(onPressed: null, child: Text(label));
  }

  /// Build difficulty selection button
  Widget _buildDifficultyButton(GameDifficulty difficulty) {
    final emoji = switch (difficulty) {
      GameDifficulty.easy => '😊',
      GameDifficulty.medium => '🤔',
      GameDifficulty.hard => '🧠',
      GameDifficulty.extreme => '👑',
    };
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
        minimumSize: _isChess ? const Size(0, 48) : null,
        padding: EdgeInsets.symmetric(vertical: _isChess ? 10 : 16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(difficulty.label),
            ),
          ),
        ],
      ),
    );
  }

  Widget _king(bool white) => ChessPieceWidget(
    piece: ChessPiece(
      color: white ? PieceColor.white : PieceColor.black,
      type: PieceType.king,
    ),
    size: 24,
  );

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
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _king(isWhiteOption),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
          ),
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

    if (_isChess) {
      _openChess(gameModeModel);
    } else {
      GameManager.navigateToGame(context, widget.game.id, gameModeModel);
    }
  }
}
