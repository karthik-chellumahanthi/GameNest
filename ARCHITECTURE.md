# GameNest - Professional Flutter Multi-Game Architecture

A professional, scalable Flutter mobile application featuring multiple mini-games with a clean architecture design. Easily add new games without modifying existing code.

## 📋 Features

### Home Screen
- Grid-based display of all available games
- Game cards with emoji icon, title, and description
- Tap to select and play any game

### Game Mode Selection
- **Play with Friend** - Two-player mode
- **Play with Bot** - Single player against AI with difficulty levels
  - **Easy** - Random bot moves
  - **Medium** - Bot remembers ~50% of seen cards
  - **Hard** - Strong memory with strategic card selection

### Implemented Games

#### 1. **Memory Card Matching Game** ✅
- 4x4 grid (16 cards) with 8 emoji pairs
- Smooth card flip animations
- Multiplayer support (2 players)
- Bot AI with 3 difficulty levels
- Score tracking
- Turn-based gameplay
- Automatic win detection
- Restart functionality

#### 2. **Chess** 🎮 (Skeleton - Ready for Implementation)
#### 3. **Sudoku** 🎮 (Skeleton - Ready for Implementation)
#### 4. **Fruit Merge** 🎮 (Skeleton - Ready for Implementation)
#### 5. **Ludo** 🎮 (Skeleton - Ready for Implementation)

## 🏗️ Architecture

### Clean Architecture Layers

```
GameNest/
├── UI Layer (Screens & Widgets)
├── Logic Layer (Controllers)
├── Data Layer (Models)
└── Services (GameManager)
```

### Project Structure

```
lib/
├── main.dart                           # App entry point & routing
├── core/
│   ├── theme/
│   │   └── app_theme.dart             # Centralized theming
│   ├── widgets/
│   │   └── game_card.dart             # Reusable game card widget
│   └── utils/
│       └── constants.dart             # App-wide constants
├── models/
│   └── game_model.dart                # Game & GameMode models
├── services/
│   └── game_manager.dart              # Game management & routing
├── screens/
│   ├── home_screen.dart               # Games grid display
│   └── game_mode_screen.dart          # Mode & difficulty selection
└── games/
    ├── memory/
    │   ├── models/
    │   │   └── memory_models.dart     # MemoryCard & MemoryPlayer models
    │   ├── controllers/
    │   │   └── memory_controller.dart # Game logic & bot AI
    │   ├── widgets/
    │   │   └── memory_card_widget.dart # Animated card widget
    │   └── screens/
    │       └── memory_game_screen.dart # Main game UI
    ├── chess/
    │   └── chess_game_screen.dart
    ├── sudoku/
    │   └── sudoku_game_screen.dart
    ├── fruit_merge/
    │   └── fruit_merge_game_screen.dart
    └── ludo/
        └── ludo_game_screen.dart
```

## 🎯 How It Works

### 1. Game Registration (GameManager)
All games are registered in `GameManager.availableGames`:

```dart
final List<GameModel> availableGames = [
  const GameModel(
    id: 'memory',
    title: 'Memory Game',
    description: 'Match pairs of cards',
    emoji: '🧠',
    supportsMultiplayer: true,
    supportsBot: true,
  ),
  // ... more games
];
```

### 2. Navigation Flow
```
HomeScreen 
  ↓ (tap game card)
GameModeScreen 
  ↓ (select mode & difficulty)
GameScreen (Memory, Chess, etc.)
```

### 3. Game Mode Selection
- User selects "Play with Friend" or "Play with Bot"
- If Bot: Select difficulty (Easy/Medium/Hard)
- Create `GameModeModel` with selections
- Navigate to game with mode data

### 4. Game Logic Pattern (Memory Game Example)
```dart
// Controller manages game state
MemoryController extends ChangeNotifier
  - initGame() - Initialize game
  - flipCard(index) - Handle card flip
  - _checkForMatch() - Check match logic
  - _makeBotMove() - Bot AI
  - restartGame() - Reset game
```

## 🚀 Adding a New Game

### Step 1: Create Game Folder
```
lib/games/your_game/
  ├── models/
  │   └── your_game_models.dart
  ├── controllers/
  │   └── your_game_controller.dart
  ├── widgets/
  │   └── (custom widgets)
  └── screens/
      └── your_game_screen.dart
```

### Step 2: Register in GameManager
Edit `lib/services/game_manager.dart`:

```dart
final List<GameModel> availableGames = [
  // ... existing games
  const GameModel(
    id: 'your_game',
    title: 'Your Game Title',
    description: 'Brief description',
    emoji: '🎮',
    supportsMultiplayer: true,
    supportsBot: false,
  ),
];
```

### Step 3: Add Route in main.dart
```dart
case 'your_game':
  final gameMode = settings.arguments as GameModeModel;
  return MaterialPageRoute(
    builder: (context) => YourGameScreen(gameMode: gameMode),
  );
```

### Step 4: Implement Your Game
- Extend `StatefulWidget` for main screen
- Create controller with game logic
- Use `ChangeNotifier` for state management
- Handle both player vs player and player vs bot

Done! Your game will automatically appear in the home grid.

## 🎮 Game Controller Pattern

Every game controller should:

1. **Extend ChangeNotifier** - For state management
2. **Implement initGame()** - Initialize game state
3. **Support Multiplayer** - Handle two players
4. **Support Bot** - Implement AI logic
5. **Track Score** - Update player scores
6. **Detect Win** - Check game completion

Example structure:
```dart
class YourGameController extends ChangeNotifier {
  void initGame({required String player1Name, required String player2Name, ...}) {}
  void playerMove(int move) {}
  void _makeBotMove() {}
  void endGame() {}
  void restartGame() {}
}
```

## 🤖 Memory Game Bot AI

### Easy Mode
- Completely random moves
- No memory of cards

### Medium Mode
- 50% chance to use memory
- Remembers some seen cards
- Can match known pairs

### Hard Mode
- Perfect memory
- Always matches pairs when possible
- Strategic card selection

## 🎨 Theming

All colors, fonts, and styles are centralized in `AppTheme`:

```dart
AppTheme.lightTheme        // Complete theme
AppTheme.primaryColor      // Deep Purple
AppTheme.accentColor       // Amber
AppTheme.successColor      // Green
AppTheme.errorColor        // Red
```

Modify appearance globally by editing `lib/core/theme/app_theme.dart`.

## 📦 Dependencies

```yaml
provider: ^6.0.0  # State management for game controllers
```

## 🔧 State Management

The app uses **Provider** pattern with `ChangeNotifier`:

```dart
Consumer<MemoryController>(
  builder: (context, controller, _) {
    // Rebuild when controller notifies
  },
)
```

## ✨ Key Design Principles

1. **Scalability** - Add games without touching core code
2. **Modularity** - Each game is independent
3. **Reusability** - Shared widgets and theme
4. **Clean Code** - Clear separation of concerns
5. **Responsive** - Works on different screen sizes
6. **Maintainability** - Well-documented and organized

## 🎯 Future Enhancements

- [ ] Persistent game state (saved games)
- [ ] Multiplayer online support
- [ ] Leaderboards and achievements
- [ ] Sound effects and music
- [ ] Difficulty levels for all games
- [ ] Game statistics and analytics
- [ ] Dark theme support
- [ ] Internationalization (i18n)

## 📝 Code Comments

Every file includes:
- Class-level documentation
- Method documentation
- Important logic explanations
- Architecture notes

## 🧪 Testing

Update existing tests or create new ones:

```dart
testWidgets('Memory game initialization', (WidgetTester tester) async {
  await tester.pumpWidget(const GameNestApp());
  expect(find.text('Memory Game'), findsOneWidget);
});
```

## 📱 Responsive Design

- Adapts to different screen sizes
- GridView scales based on device width
- Touch-friendly card sizes
- Landscape and portrait support

## 🎓 Learning Points

This codebase demonstrates:
- Clean architecture in Flutter
- State management with Provider
- Animation with AnimationController
- Scalable game architecture
- Bot AI implementation
- Navigator and routing
- Custom widgets
- Theme management

---

**Happy Coding! 🚀**

Built with ❤️ using Flutter & Dart
