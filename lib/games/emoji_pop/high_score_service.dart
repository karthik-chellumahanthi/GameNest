import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

class HighScoreService {
  static const String _legacyHighScoreKey = 'emoji_pop_high_score';

  String _keyFor(EmojiPopDifficulty difficulty) =>
      '${_legacyHighScoreKey}_${difficulty.name}';

  Future<int> getHighScore([
    EmojiPopDifficulty difficulty = EmojiPopDifficulty.normal,
  ]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getInt(_keyFor(difficulty));
      if (stored != null) return stored;
      if (difficulty == EmojiPopDifficulty.normal) {
        return prefs.getInt(_legacyHighScoreKey) ?? 0;
      }
      return 0;
    } catch (e) {
      return 0;
    }
  }

  Future<void> saveHighScore(
    int score, [
    EmojiPopDifficulty difficulty = EmojiPopDifficulty.normal,
  ]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyFor(difficulty), score);
    } catch (e) {
      // Handle error silently
    }
  }

  Future<void> resetHighScore([
    EmojiPopDifficulty difficulty = EmojiPopDifficulty.normal,
  ]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyFor(difficulty));
    } catch (e) {
      // Handle error silently
    }
  }
}
