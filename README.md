# GameNest

GameNest is a Flutter game collection for Android. Search by title on the home screen or browse the grid. Each game opens its own setup or play screen. Chess, Ludo, Memory, TicTacToe, Connect Four and Dots and Boxes support local multiplayer and computer opponents.

## Games

| Board and number puzzles | Arcade and strategy | Action and timing |
| --- | --- | --- |
| Chess | Snake | Fruit Merge |
| Sudoku | Color Connect | Emoji Pop |
| Ludo | Word Search | Brick Breaker |
| TicTacToe | Lamp Circuit | Tower Stack |
| Memory Game | Pipe Garden | Orbit Hop |
| 2048 Number Puzzle | Shadow Courier | Pocket Curling |
| Connect Four | Jump Garden | Signal Sort |
| Minesweeper | Parcel Sprint | Beat Echo |
| Sliding Puzzle | Dots and Boxes | Balance Cargo |

Android stores game records locally. Sudoku saves the next unlocked level for each difficulty. The 2048 puzzle saves the current board and last move separately for each mode. In Fruit Merge, two jackfruits disappear when they merge.

## Run on Android

Install the Flutter and Android SDKs, then connect an Android phone with USB debugging enabled or start an Android emulator. From the project directory, run:

```sh
flutter pub get
flutter devices
flutter run -d <android-device-id>
```

## Verify and build

```sh
flutter analyze
flutter test
flutter build apk --debug
```

The debug APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

## Project layout

Game rules and screens live in `lib/games/`. The `arcade/` directory contains the shared setup screen, input handling, frame loop and catalog used by twenty games. Their individual rules and rendering live in sibling game directories. Home-screen metadata is assembled in `lib/services/game_manager.dart`. The test suite is in `test/`.
