import 'package:flutter/material.dart';
import 'emoji_pop_screen.dart';

class EmojiPopStartScreen extends StatelessWidget {
  const EmojiPopStartScreen({super.key});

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
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 48),
              // Game title with animated emoji
              const Text(
                'EMOJI POP',
                style: TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Gravity Rush 🚀',
                style: TextStyle(
                  fontSize: 24,
                  color: Colors.cyan,
                  fontWeight: FontWeight.w300,
                ),
              ),
              const SizedBox(height: 64),
              // Game intro emojis
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Text('🍎', style: TextStyle(fontSize: 48)),
                  SizedBox(width: 16),
                  Text('⭐', style: TextStyle(fontSize: 48)),
                  SizedBox(width: 16),
                  Text('💖', style: TextStyle(fontSize: 48)),
                ],
              ),
              const SizedBox(height: 64),
              // Instructions
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.cyan, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'HOW TO PLAY:',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                    ),
                    SizedBox(height: 12),
                    GameInstruction(
                      emoji: '🍎',
                      title: 'Regular Emojis',
                      description: 'Tap to catch them for +10 points',
                    ),
                    SizedBox(height: 12),
                    GameInstruction(
                      emoji: '⭐',
                      title: 'Star Power-up',
                      description: '2x multiplier for 5 seconds',
                    ),
                    SizedBox(height: 12),
                    GameInstruction(
                      emoji: '❄️',
                      title: 'Freeze Power-up',
                      description: 'Slows falling speed by 50%',
                    ),
                    SizedBox(height: 12),
                    GameInstruction(
                      emoji: '💣',
                      title: 'Bomb!',
                      description: 'Game Over immediately',
                    ),
                    SizedBox(height: 12),
                    GameInstruction(
                      emoji: '💖',
                      title: 'Heart',
                      description: 'Restore 1 life',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 48),
              // Start button
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EmojiPopScreen()),
                  );
                },
                icon: const Icon(Icons.play_arrow),
                label: const Text('START GAME'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 48,
                    vertical: 16,
                  ),
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Tips section
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '⚡ Difficulty increases every 30 seconds!\n'
                  '🔥 Get 5 consecutive catches for a COMBO!\n'
                  '📊 Try to beat your high score!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.8,
                  ),
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

class GameInstruction extends StatelessWidget {
  final String emoji;
  final String title;
  final String description;

  const GameInstruction({
    super.key,
    required this.emoji,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 28)),
        const SizedBox(width: 12),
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
