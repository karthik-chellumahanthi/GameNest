# Emoji Pop: Gravity Rush

A polished, feature-rich Flutter game built with production-grade architecture and animations.

## 🎮 Game Overview

**Emoji Pop: Gravity Rush** is an addictive tap-to-catch game where players must catch falling emojis to score points while avoiding hazards and collecting power-ups.

## 🎯 Core Mechanics

### Spawning & Physics
- Emojis spawn at random horizontal positions at the top of the screen
- Fall at a base speed that increases by 10% every 30 seconds (difficulty ramp)
- Physics simulation runs at ~60 FPS using a game loop with delta-time updates

### Interaction
- Tap emojis to catch them before they hit the bottom
- Each emoji type has different effects and point values
- Missing regular emojis costs 1 life (3 lives total = Game Over)

## 🎲 Emoji Types & Scoring

| Emoji | Type | Effect | Points |
|-------|------|--------|--------|
| 🍎 | Standard | Regular catch | +10 |
| 🍔 | Standard | Regular catch | +10 |
| 🎈 | Standard | Regular catch | +10 |
| ⭐ | Power-up | 2x multiplier for 5s | +20 |
| ❄️ | Power-up | Slows speed by 50% for 3s | +5 |
| 💣 | Hazard | Instant Game Over | 0 |
| 💖 | Rare | Restore 1 Heart | +50 |

## 🎨 Visual Features

### UI Components
- **Deep Purple to Black Gradient Background**: Makes colorful emojis pop
- **HUD Display**: 
  - Top Left: Score counter with bounce animation
  - Top Right: Heart icons (❤️ for lives, 🖤 for empty)
  - Center: Combo indicator (appears on 5+ consecutive catches)
- **Power-up Indicator**: Bottom-left display showing active power-up with countdown timer
- **Smooth Animations**: AnimatedPositioned for falling, Transform.scale for pop effects

## 🏗️ Technical Architecture

### State Management
- `GameState`: Tracks score, lives, combo, game status, and speed multiplier
- `PowerUpState`: Manages active power-ups with duration tracking
- `EmojiObject`: Individual emoji data (position, type, speed, interaction state)
- State updates trigger UI rebuilds using `ChangeNotifier`

### Game Loop
- **Ticker/Timer-based**: Runs at ~60 FPS using `Timer.periodic()`
- **Delta-time Physics**: Smooth position updates regardless of frame rate
- **Spawn Rate**: New emoji every 1.5 seconds
- **Difficulty Scaling**: Speed increases every 30 seconds

### Model Architecture
```
lib/games/emoji_pop/
├── models.dart              # Data classes & enums
├── game_engine.dart         # Core game loop & physics
├── emoji_pop_screen.dart    # Main game UI widget
├── emoji_pop_game.dart      # Start screen & navigation
├── audio_service.dart       # Sound effects & haptics
├── high_score_service.dart  # Persistence layer
└── emoji_pop.dart           # Public exports
```

## ✨ Polish Features

### Sound & Haptics
- **Pop Sound**: Plays when catching standard emojis
- **Ding Sound**: Plays when collecting power-ups
- **Explosion Sound**: Plays when hitting a bomb
- **Light Haptic**: Vibration on successful catches
- **Heavy Haptic**: Vibration on bomb impact
- Platform-agnostic: Uses MethodChannel for native audio integration

### High Score Persistence
- Automatically saves best score using `shared_preferences`
- Displays high score on HUD and game over screen
- Shows "NEW HIGH SCORE!" message when beaten

### Animations
- **Score Pop**: Bouncy scale animation on point acquisition
- **Emoji Fall**: Smooth AnimatedPositioned for natural gravity
- **Poof Effect**: Scale-down + fade-out animation on catch
- **Combo Pulse**: Scale animation when combo activated

## 🎮 Game States

### Start Screen
- Title and thematic design
- Complete rule reference with emoji guide
- Tips about difficulty scaling and combos
- Single button to start game

### Active Game
- Real-time score and life display
- Power-up status indicator
- Pause functionality
- Home/back button

### Game Over Screen
- Final score display
- High score comparison
- "NEW HIGH SCORE!" celebration
- Play Again and Home buttons

## 🚀 Getting Started

### Installation
The Flame engine is already installed. To use Emoji Pop in your app:

```dart
import 'package:game_nest/games/emoji_pop/emoji_pop.dart';

// In your navigation:
Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const EmojiPopGame()),
);
```

### Customization

**Adjust Difficulty:**
```dart
// In game_engine.dart EmojiPopGame class
baseSpawnRate = 1.0;          // Spawn rate in seconds
baseEmojiSpeed = 150;         // Base fall speed
speedIncreaseInterval = 25;   // Difficulty ramp interval
speedIncreaseAmount = 1.15;   // Speed increase percentage
```

**Modify Point Values:**
```dart
// In models.dart EmojiType enum
apple('🍎', 15, false),  // Custom points
```

**Change Gradient Colors:**
```dart
// In emoji_pop_screen.dart Container decoration
colors: [Color(0xFF1A0033), Color(0xFF000000)],
```

## 📊 Technical Specs

- **Target FPS**: 60
- **Min Lives**: 3 (max 5 with hearts)
- **Game Over Condition**: Lives reach 0 OR bomb caught
- **Combo Threshold**: 5 consecutive catches
- **Max Speed Increase**: Unlimited (scales every 30s)
- **Animation Durations**:
  - Pop effect: 400ms
  - Score bounce: 600ms
  - Emoji scale: 300ms

## 🔧 Performance Considerations

- Efficient emoji pooling with cleanup on tap
- Minimal rebuild cycles using `ChangeNotifier`
- Delta-time physics prevents frame-rate dependent behavior
- Stack-based rendering for optimal performance

## 🎓 Code Quality

- Production-grade error handling
- Platform-agnostic audio service
- Comprehensive state management
- Well-documented with clear separation of concerns
- Extensible architecture for new emoji types

## 🌟 Future Enhancement Ideas

- Leaderboard integration
- Sound toggle option
- Different game modes (Time Attack, Endless, Campaign)
- Visual effects (particle systems, screen shake on bomb)
- Emoji progression/unlocks
- Multiplayer modes

---

**Built with ❤️ for Flutter Game Development**
