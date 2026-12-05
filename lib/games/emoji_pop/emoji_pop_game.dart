import 'package:flutter/material.dart';
import '../../screens/game_help_screen.dart';
import 'emoji_pop_screen.dart';
import 'high_score_service.dart';
import 'models.dart';

class EmojiPopGame extends StatelessWidget {
  const EmojiPopGame({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmojiPopStartScreen();
  }
}

class EmojiPopStartScreen extends StatefulWidget {
  const EmojiPopStartScreen({super.key});

  @override
  State<EmojiPopStartScreen> createState() => _EmojiPopStartScreenState();
}

class _EmojiPopStartScreenState extends State<EmojiPopStartScreen> {
  late HighScoreService highScoreService;
  int? topScore;
  EmojiPopDifficulty _selectedDifficulty = EmojiPopDifficulty.normal;

  @override
  void initState() {
    super.initState();
    highScoreService = HighScoreService();
    _loadTopScore();
  }

  void _loadTopScore() async {
    final difficulty = _selectedDifficulty;
    final score = await highScoreService.getHighScore(difficulty);
    if (mounted && _selectedDifficulty == difficulty) {
      setState(() {
        topScore = score;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2D1B4E), Color(0xFF0A0015)],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Top section - Title pinned to top of screen
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 44),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'EMOJI POP',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 40,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      letterSpacing: 2,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Gravity Rush 🚀',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: Colors.cyan,
                                      fontWeight: FontWeight.w300,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                              // Top Score display
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black26,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.amber,
                                    width: 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'TOP SCORE • ${_selectedDifficulty.label.toUpperCase()}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.white70,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${topScore ?? 0}',
                                      style: const TextStyle(
                                        fontSize: 24,
                                        color: Colors.amber,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 36),
                              // Middle section - Rules box (sized to content)
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.black26,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.cyan,
                                    width: 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'HOW TO PLAY:',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _buildInstruction('🍎', 'Regular', '+10 points'),
                                    const SizedBox(height: 10),
                                    _buildInstruction('⭐', 'Star', '2x for 5s'),
                                    const SizedBox(height: 10),
                                    _buildInstruction('❄️', 'Freeze', '50% slow 3s'),
                                    const SizedBox(height: 10),
                                    _buildInstruction('💣', 'Bomb', 'Game Over'),
                                    const SizedBox(height: 10),
                                    _buildInstruction('💖', 'Heart', '+1 life'),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 22),
                              // Difficulty selector & Start button
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SegmentedButton<EmojiPopDifficulty>(
                                    showSelectedIcon: false,
                                    style: SegmentedButton.styleFrom(
                                      backgroundColor: Colors.black26,
                                      foregroundColor: Colors.white70,
                                      selectedBackgroundColor: Colors.amber,
                                      selectedForegroundColor: Colors.black,
                                      side: const BorderSide(
                                        color: Colors.amber,
                                      ),
                                    ),
                                    segments: EmojiPopDifficulty.values
                                        .map(
                                          (d) => ButtonSegment(
                                            value: d,
                                            label: Text(
                                              d.label,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    selected: {_selectedDifficulty},
                                    onSelectionChanged: (selection) {
                                      setState(() {
                                        _selectedDifficulty = selection.first;
                                      });
                                      _loadTopScore();
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => EmojiPopScreen(
                                            difficulty: _selectedDifficulty,
                                          ),
                                        ),
                                      );
                                      _loadTopScore();
                                    },
                                    icon: const Icon(Icons.play_arrow, size: 28),
                                    label: const Text('START GAME'),
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 40,
                                        vertical: 14,
                                      ),
                                      backgroundColor: Colors.amber,
                                      foregroundColor: Colors.black,
                                      textStyle: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    '⚡ Difficulty increases every 30s! 🔥 Combo on 5 catches!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  );
                },
              ),
              Positioned(
                top: 4, right: 4,
                child: const GameHelpButton('emoji_pop', color: Colors.white),
              ),
              Positioned(
                top: 4,
                left: 4,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
        ),
      );
  }

  Widget _buildInstruction(String emoji, String title, String description) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 24)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                description,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
