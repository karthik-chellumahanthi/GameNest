import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import '../../core/widgets/game_lifecycle.dart';
import '../../services/remote_config_service.dart';
import 'package:flutter/material.dart';
import '../../core/widgets/game_home_button.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:flutter/services.dart';
import 'game_engine.dart';
import 'models.dart';
import 'audio_service.dart';
import 'high_score_service.dart';

class EmojiPopScreen extends StatefulWidget {
  const EmojiPopScreen({
    super.key,
    this.difficulty = EmojiPopDifficulty.normal,
  });

  final EmojiPopDifficulty difficulty;

  @override
  State<EmojiPopScreen> createState() => _EmojiPopScreenState();
}

class _EmojiPopScreenState extends State<EmojiPopScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver, GamePauseListener {
  int _interruptions = 0;
  late EmojiPopGame game;
  late AnimationController _popAnimationController;
  late AnimationController _scorePopController;
  late HighScoreService highScoreService;
  late AudioService audioService;

  int? lastHighScore;
  final Map<EmojiObject, AnimationController> _emojiAnimations = {};
  bool _gameInitialized = false;
  bool _exitDialogOpen = false;
  bool _beatHighScoreThisRound = false;

  int _lastScore = 0;
  int _lastLives = 3;
  int _lastCombo = 0;
  bool _lastIsPaused = false;
  bool _lastIsGameOver = false;
  bool _lastPowerUpActive = false;

  @override
  void initState() {
    super.initState();
    highScoreService = HighScoreService();
    audioService = AudioService();
    _popAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _scorePopController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _loadHighScore();
    // Start the game loop after the first frame so listeners don't fire during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      game.addListener(_onGameStateChanged);
      game.startGame();
      if (RemoteConfigService.instance.state.value.blocksAccess) {
        pauseForInterruption();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_gameInitialized) {
      _gameInitialized = true;
      final size = MediaQuery.sizeOf(context);
      game = EmojiPopGame(
        screenWidth: size.width,
        screenHeight: size.height - 200, // Leave room for HUD
        difficulty: widget.difficulty,
      );
    }
  }

  @override
  void pauseForInterruption() {
    if (!_gameInitialized) return;
    _interruptions++;
    if (!game.gameState.isPaused && !game.gameState.isGameOver) {
      game.pauseGame();
    }
  }

  void _loadHighScore() async {
    final score = await highScoreService.getHighScore(widget.difficulty);
    if (mounted) {
      setState(() {
        lastHighScore = score;
      });
    }
  }

  void _onGameStateChanged() {
    if (!mounted) return;
    final state = game.gameState;
    final powerActive = game.powerUpState.isActive;

    // Update high score for the active difficulty if beaten
    if (state.isGameOver &&
        lastHighScore != null &&
        state.score > lastHighScore!) {
      _beatHighScoreThisRound = true;
      highScoreService.saveHighScore(state.score, widget.difficulty);
      lastHighScore = state.score;
    }

    final screenStateChanged =
        state.score != _lastScore ||
        state.lives != _lastLives ||
        state.combo != _lastCombo ||
        state.isPaused != _lastIsPaused ||
        state.isGameOver != _lastIsGameOver ||
        powerActive != _lastPowerUpActive;

    if (screenStateChanged) {
      _lastScore = state.score;
      _lastLives = state.lives;
      _lastCombo = state.combo;
      _lastIsPaused = state.isPaused;
      _lastIsGameOver = state.isGameOver;
      _lastPowerUpActive = powerActive;
      setState(() {});
    }
  }

  void _startGame() {
    _beatHighScoreThisRound = false;
    _lastScore = 0;
    _lastLives = 3;
    _lastCombo = 0;
    _lastIsPaused = false;
    _lastIsGameOver = false;
    _lastPowerUpActive = false;
    setState(() {});
    game.startGame();
  }

  void _tapEmoji(EmojiObject emoji) {
    audioService.playPopSound();
    HapticFeedback.lightImpact();

    game.tapEmoji(emoji);

    // Animate the pop
    final controller = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _emojiAnimations[emoji] = controller;

    controller.forward().then((_) {
      _emojiAnimations.remove(emoji);
      controller.dispose();
    });

    // Trigger score pop animation
    _scorePopController.forward(from: 0.0);

    setState(() {});
  }

  void _handleBombTap() {
    audioService.playExplosionSound();
    HapticFeedback.heavyImpact();
  }

  Future<void> _confirmExit() async {
    if (_exitDialogOpen || !mounted) return;
    _exitDialogOpen = true;
    final interruptions = _interruptions;
    final wasPaused = game.gameState.isPaused;
    if (!wasPaused && !game.gameState.isGameOver) {
      game.pauseGame();
    }
    final shouldExit = await showGameplayDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Exit Game?'),
        content: Text(game.gameState.isGameOver
            ? 'This round is complete. Return to setup?'
            : 'This round won’t be saved. Exit the game?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Exit', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    _exitDialogOpen = false;
    if (!mounted) return;
    if (shouldExit == true) {
      Navigator.of(context).pop();
    } else if (!wasPaused &&
        game.gameState.isPaused &&
        interruptions == _interruptions) {
      game.pauseGame();
    }
  }

  @override
  void dispose() {
    game.removeListener(_onGameStateChanged);
    game.dispose();
    _popAnimationController.dispose();
    _scorePopController.dispose();
    for (var controller in _emojiAnimations.values) {
      controller.dispose();
    }
    audioService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gameOver = game.gameState.isGameOver;
    return PopScope(
      canPop: gameOver,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _confirmExit();
      },
      child: Scaffold(
        bottomNavigationBar: const GameplayBannerSpace(gameId: 'emoji_pop'),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF2D1B4E), Color(0xFF0A0015)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // HUD
                _buildHUD(),
                // Game area
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      game.screenWidth = constraints.maxWidth;
                      game.screenHeight = constraints.maxHeight;
                      return GestureDetector(
                        onTapDown: game.gameState.isPaused ? null : (_) {},
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Game field
                            Container(
                              color: Colors.transparent,
                              child: _buildGameField(),
                            ),
                            // Pause overlay
                            if (gameOver)
                              _buildGameOverScreen()
                            else if (game.gameState.isPaused)
                              Container(
                                color: Colors.black54,
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Text(
                                        'PAUSED',
                                        style: TextStyle(
                                          fontSize: 48,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 32),
                                      ElevatedButton(
                                        onPressed: () {
                                          game.pauseGame();
                                          setState(() {});
                                        },
                                        child: const Text('Resume'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHUD() {
    return Container(
      color: Colors.black38,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: _confirmExit,
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            tooltip: 'Back',
          ),
          // A combo can appear at any point. Keep the three readouts in
          // their own columns without changing the playfield or Back target.
          Expanded(
            child: SizedBox(
              height: 58,
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SCORE',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    ScaleTransition(
                      scale: Tween<double>(begin: 1.0, end: 1.2).animate(
                        CurvedAnimation(
                          parent: _scorePopController,
                          curve: Curves.elasticOut,
                        ),
                      ),
                      child: Text(
                        '${game.gameState.score}',
                        style: const TextStyle(
                          color: Colors.amber,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Combo (center)
          Expanded(
            child: game.gameState.combo == 0
                ? const SizedBox.shrink()
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 1.2, end: 1.0).animate(
                        CurvedAnimation(
                          parent: _scorePopController,
                          curve: Curves.elasticOut,
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.amber, width: 2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'COMBO x${game.gameState.combo}',
                          style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          // High score
          Expanded(
            child: SizedBox(
              height: 58,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'HIGH SCORE',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${lastHighScore ?? 0}',
                      style: const TextStyle(
                        color: Colors.cyan,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGameField() {
    return Stack(
      children: [
        // Hearts display (top right)
        Positioned(
          top: 16,
          right: 16,
          child: Row(
            children: List.generate(
              3,
              (index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  index < game.gameState.lives ? '❤️' : '🖤',
                  style: const TextStyle(fontSize: 24),
                ),
              ),
            ),
          ),
        ),
        // Power-up indicator (isolated rebuild for timer text)
        if (game.powerUpState.isActive)
          Positioned(
            bottom: 16,
            left: 16,
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) => Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.cyan, width: 2),
                ),
                child: Column(
                  children: [
                    Text(
                      game.powerUpState.type.icon,
                      style: const TextStyle(fontSize: 24),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${game.powerUpState.getTimeRemaining().toStringAsFixed(1)}s',
                      style: const TextStyle(
                        color: Colors.cyan,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        // Moving emojis layer (only this layer repaints each frame)
        Positioned.fill(
          child: RepaintBoundary(
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) => Stack(
                children: game.activeEmojis.map((emoji) {
                  final animation = _emojiAnimations[emoji];
                  return EmojiWidget(
                    key: ObjectKey(emoji),
                    emoji: emoji,
                    animation: animation,
                    size: game.difficulty.emojiSize,
                    onTap: () {
                      if (emoji.type == EmojiType.bomb) {
                        _handleBombTap();
                      }
                      _tapEmoji(emoji);
                    },
                    screenHeight: game.screenHeight,
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGameOverScreen() {
    return ColoredBox(
      color: Colors.black54,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Card(
              color: Theme.of(context).colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Game over',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.deepPurple,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      'FINAL SCORE',
                      style: TextStyle(fontSize: 20, color: Colors.black87),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${game.gameState.score}',
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: Colors.deepPurple,
                      ),
                    ),
                    if (_beatHighScoreThisRound)
                      Column(
                        children: [
                          const SizedBox(height: 24),
                          const Text(
                            '🎉 NEW HIGH SCORE! 🎉',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.deepPurple,
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 24),
                    if (game.canContinueAfterGameOver) ...[
                      const Text(
                        'Restore one life and resume on a clear field.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black87),
                      ),
                      ContinueRewardButtons(
                        gameId: 'emoji_pop',
                        reason: 'continue_round',
                        adStyle: FilledButton.styleFrom(
                          backgroundColor: Colors.blue.shade800,
                          foregroundColor: Colors.white,
                        ),
                        onReward: () {
                          game.continueAfterGameOver();
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    ElevatedButton.icon(
                      onPressed: _startGame,
                      icon: const Icon(Icons.replay),
                      label: const Text('Play Again'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 16,
                        ),
                        backgroundColor: Colors.deepPurple,
                        foregroundColor: Colors.white,
                      ),
                    ),
                    const GameHomeButton(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmojiWidget extends StatelessWidget {
  final EmojiObject emoji;
  final AnimationController? animation;
  final VoidCallback onTap;
  final double screenHeight;
  final double size;

  const EmojiWidget({
    super.key,
    required this.emoji,
    required this.animation,
    required this.onTap,
    required this.screenHeight,
    this.size = 50,
  });

  @override
  Widget build(BuildContext context) {
    // Generous invisible touch padding on catchable emojis so near-misses pop,
    // while keeping bombs tight to their visual circle.
    final hitPadding = emoji.type.isHazard ? 0.0 : 12.0;
    final hitSize = size + hitPadding * 2;
    final halfHitSize = hitSize / 2;
    final halfVisualSize = size / 2;

    if (animation != null) {
      return Positioned(
        left: emoji.x - halfVisualSize,
        top: emoji.y - halfVisualSize,
        child: ScaleTransition(
          scale: Tween<double>(begin: 1.0, end: 0.0).animate(
            CurvedAnimation(parent: animation!, curve: Curves.easeInExpo),
          ),
          child: OpacityTransition(
            opacity: Tween<double>(begin: 1.0, end: 0.0).animate(
              CurvedAnimation(parent: animation!, curve: Curves.easeInExpo),
            ),
            child: _buildEmojiBody(),
          ),
        ),
      );
    }

    return Positioned(
      left: emoji.x - halfHitSize,
      top: emoji.y - halfHitSize,
      width: hitSize,
      height: hitSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onTap(),
        child: Center(child: _buildEmojiBody()),
      ),
    );
  }

  Widget _buildEmojiBody() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: emoji.type == EmojiType.bomb ? Colors.red : Colors.cyan,
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Center(
          child: Text(emoji.type.icon, style: TextStyle(fontSize: size * 0.72)),
        ),
      ),
    );
  }
}

class OpacityTransition extends StatelessWidget {
  final Animation<double> opacity;
  final Widget child;

  const OpacityTransition({
    super.key,
    required this.opacity,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: opacity,
      builder: (context, _) => Opacity(opacity: opacity.value, child: child),
    );
  }
}
