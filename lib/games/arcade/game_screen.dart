import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../screens/game_help_screen.dart';
import 'package:flutter/scheduler.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/dialog_helper.dart';
import '../../core/widgets/game_lifecycle.dart';
import '../../core/widgets/game_header_line.dart';
import 'game_controls.dart';
import 'session.dart';
import 'level_session.dart';
import '../sliding/sliding.dart';
import '../sliding/puzzle_picture.dart';
import '../tube_sort/tube_sort.dart';
import '../jump_garden/jump_garden.dart';
import '../color_connect/color_connect.dart';
import '../bricks/bricks.dart';
import '../bubble_blast/bubble_blast.dart';
import '../connect_four/connect_four.dart';
import '../lamp_circuit/lamp_circuit.dart';
import '../pipe_garden/pipe_garden.dart';
import '../mines/mines.dart';
import '../number_merge/number_merge.dart';
import '../snake/snake.dart';
import '../tower/tower.dart';
import '../word_search/word_search.dart';
import 'package:flutter/services.dart';

class ArcadeScreen extends StatefulWidget {
  const ArcadeScreen(this.spec, {super.key});
  final GameSpec spec;
  @override
  State<ArcadeScreen> createState() => _ArcadeState();
}

class _ArcadeState extends State<ArcadeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver, GamePauseListener {
  late final Setup setup = {
    for (final e in widget.spec.settings.entries) e.key: e.value.first,
  };
  late final Ticker ticker;
  final brickRepaint = ValueNotifier<int>(0);
  Duration? previous;
  Session? game;
  List<String> activeControls = const [];
  SharedPreferences? prefs;
  bool paused = false, leaving = false;
  bool viewingBoard = false;
  bool _rewardPromptOpen = false;
  bool _galleryUnlocked = false;
  ui.Image? photo;
  Uint8List? _pictureBytes;
  bool _starting = false;
  double _sinceSave = 0;
  Offset? origin;
  int? pointer;
  final transform = TransformationController();
  @override
  void initState() {
    super.initState();
    ticker = createTicker(frame);
    load().then((p) {
      if (mounted) {
        setState(() {
          prefs = p;
          final previousSetup = SavedRound.lastSetup(p, widget.spec);
          if (previousSetup != null) setup.addAll(previousSetup);
        });
      }
    });
  }

  Future<SharedPreferences> load() async {
    if (widget.spec.id == 'color_connect') {
      ColorConnect.read(
        utf8.decode(
          (await rootBundle.load(
            'assets/arcade/color_levels.json',
          )).buffer.asUint8List(),
        ),
      );
    }
    if (widget.spec.id == 'word_search') {
      WordSearch.read(await rootBundle.loadString('assets/arcade/words.json'));
    }
    return SharedPreferences.getInstance();
  }

  void syncTicker() {
    final session = game;
    final active =
        !paused &&
        !_rewardPromptOpen &&
        session != null &&
        !session.finished &&
        session.needsTick;
    if (active == ticker.isActive) return;
    previous = null;
    if (active) {
      ticker.start();
    } else {
      ticker.stop();
    }
  }

  void frame(Duration time) {
    final last = previous;
    previous = time;
    if (last == null || paused || game == null || game!.finished) return;
    final session = game!;
    if (session is Bricks) {
      (int, int, int, String, String) hud() =>
          (session.level, session.score, session.lives, session.detail, session.result);
      final before = hud();
      session.tick((time - last).inMicroseconds / 1e6);
      syncTicker();
      brickRepaint.value++;
      if (before != hud()) setState(() {});
      return;
    }
    final before = (session.status, session.detail, session.result);
    final animate = session.continuous;
    final elapsed = (time - last).inMicroseconds / 1e6;
    session.tick(elapsed);
    syncTicker();
    if (session is SavedRound && session.savesProgress) {
      _sinceSave += elapsed;
      // Include bot moves, completed cascades and timed losses without
      // serializing the board on every animation frame.
      if (session.finished || !session.needsTick ||
          (animate && !session.continuous) || _sinceSave >= 2) {
        _save();
      }
    }
    if (animate ||
        session.continuous ||
        before != (session.status, session.detail, session.result)) {
      setState(() {});
    }
  }

  Future<bool> _save({bool force = false}) async {
    final g = game;
    if (g is Bricks && force) return g.confirmCheckpoint();
    // 2048 saves on each move. Verify a fresh write before promising a resume.
    if (g is NumberMerge && force) return g.save();
    if (g is! SavedRound || !g.savesProgress) return true;
    _sinceSave = 0;
    try {
      final saved = await g.saveRound(force: force);
      if (saved && g is Sliding && g.finished && g.pictureId != null) {
        final id = g.pictureId!;
        g.pictureId = null;
        await PuzzlePicture.remove(id);
      }
      return saved;
    } catch (error) {
      debugPrint('Could not save ${g.id}: $error');
      return false;
    }
  }

  void _change(VoidCallback action) {
    setState(action);
    _save();
  }

  Future<ui.Image> _decodePicture(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> start({bool fresh = false}) async {
    if (_starting || prefs == null) return;
    if (widget.spec.custom && setup['Mode'] == 'Custom') {
      final rows = int.tryParse(setup['Rows'] ?? '9') ?? 0,
          cols = int.tryParse(setup['Columns'] ?? '9') ?? 0,
          mines = int.tryParse(setup['Mines'] ?? '10') ?? 0;
      if (rows < 2 ||
          cols < 2 ||
          rows > 40 ||
          cols > 40 ||
          mines < 1 ||
          mines >= rows * cols) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Use 2–40 rows and columns, with at least one mine and one safe square.',
            ),
          ),
        );
        return;
      }
    }
    final settings = Map.of(setup);
    final saved = SavedRound.read(prefs!, widget.spec.id, settings);
    final resume = saved != null && !fresh;
    final g = widget.spec.start(settings, prefs!);
    int? replacedPicture;
    if (g is SavedRound && g.savesProgress) {
      _starting = true;
      try {
        if (fresh && saved != null) {
          final confirmed = await DialogHelper.showRestartConfirmation(
            context,
            preserveBanner: false,
            title: 'Start a new game?',
            message: 'This will replace your saved game for these settings.',
            confirmLabel: 'New game',
          );
          if (!confirmed || !mounted) return;
          if (g is Sliding && saved['state']['pictureId'] is int) {
            replacedPicture = saved['state']['pictureId'] as int;
          }
        }
        if (resume) {
          try {
            g.restoreRound(saved);
          } catch (_) {
            prefs!.remove(g.saveKey);
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('This save could not be restored. Please start a new game.'),
            ));
            return;
          }
        }
        if (g is Sliding && settings['Tiles'] == 'Picture') {
          if (resume) {
            final id = g.pictureId;
            final bytes = id == null ? null : await PuzzlePicture.load(id);
            final image = bytes == null ? null : await _decodePicture(bytes);
            if (!mounted) {
              image?.dispose();
              return;
            }
            photo?.dispose();
            photo = image;
            _pictureBytes = bytes;
          } else if (_pictureBytes != null) {
            g.pictureId = await PuzzlePicture.store(_pictureBytes!);
            if (!mounted) {
              await PuzzlePicture.remove(g.pictureId!);
              return;
            }
          }
          g.photo = photo;
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not open the puzzle picture. Try again or start a new game.'),
          ));
        }
        return;
      } finally {
        _starting = false;
        if (mounted) setState(() {});
      }
    }
    setState(() {
      game = g;
      viewingBoard = false;
      activeControls = const [];
      paused = gameplayBlocked || (resume && g is Snake);
      previous = null;
      pointer = null;
      transform.value = Matrix4.identity();
    });
    syncTicker();
    if (await _save() && replacedPicture != null) {
      await PuzzlePicture.remove(replacedPicture);
    }
  }

  @override
  void pauseForInterruption() {
    if (game != null && !game!.finished && !paused) {
      game!.cancel();
      _save();
      setState(() {
        paused = true;
        pointer = null;
        origin = null;
        previous = null;
      });
      syncTicker();
    }
  }

  Future<void> exit() async {
    if (leaving) return;
    if (game != null && !game!.finished) {
      leaving = true;
      setState(() => paused = true);
      game!.cancel();
      syncTicker();
      final saved = await _save(force: true);
      if (!mounted) return;
      final message = switch (game) {
        NumberMerge() => saved
            ? 'Your game is saved. You can continue where you left off.'
            : 'Could not save your latest progress. Leave anyway?',
        SavedRound g when g.savesProgress && SavedRound.daily(g.options) =>
          saved ? 'Your daily puzzle is saved on this device. Resume it before midnight today.'
              : 'This daily puzzle cannot be saved. Leave it anyway?',
        SavedRound g when g.savesProgress =>
          saved ? 'Your game is saved on this device. Choose Resume with the same settings to continue.'
              : 'Could not save your latest progress. Leave anyway?',
        LevelSession() => 'Unlocked levels are saved. Your current board won’t be saved.',
        Bricks g => saved
            ? 'Your next game starts at level ${g.level} with a fresh board, one heart and zero points. Your best score is kept.'
            : 'Could not save your latest level. Leave anyway?',
        _ => 'This round won’t be saved. Exit the game?',
      };
      final ok = await DialogHelper.showExitConfirmation(context, message: message);
      leaving = false;
      if (!mounted || !ok) return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    if (!leaving && game?.finished == false) _save();
    game?.dispose();
    ticker.dispose();
    brickRepaint.dispose();
    transform.dispose();
    photo?.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    if (_rewardPromptOpen) return;
    setState(() => _rewardPromptOpen = true);
    try {
      // A cancelled picker or unreadable file shouldn't cost a second reward.
      if (!_galleryUnlocked) {
        _galleryUnlocked = await DialogHelper.showRewardPrompt(
          context,
          preserveBanner: false,
          gameId: widget.spec.id,
          reason: 'gallery_picture',
          title: 'Choose a gallery picture',
          message: 'Choose a picture for a new puzzle. A private copy stays on this device until the puzzle is finished or replaced.',
        );
        if (!_galleryUnlocked || !mounted) return;
      }

      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      final img = await _decodePicture(bytes);
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() {
        _galleryUnlocked = false;
        photo?.dispose();
        photo = img;
        _pictureBytes = bytes;
        setup['Tiles'] = 'Picture';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open that picture.')),
        );
      }
    } finally {
      if (mounted) setState(() => _rewardPromptOpen = false);
    }
  }

  Widget menu() {
    final hasSave = prefs != null && SavedRound.read(prefs!, widget.spec.id, setup) != null;
    final newPicture = hasSave && setup['Tiles'] == 'Picture' && _pictureBytes != null;
    final busy = prefs == null || _starting || _rewardPromptOpen;
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        if (widget.spec.iconAsset case final iconAsset?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  iconAsset,
                  width: 72,
                  height: 72,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          )
        else
          Text(widget.spec.emoji, style: const TextStyle(fontSize: 50)),
        Text(
          widget.spec.description,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (widget.spec == bubbleBlastSpec && prefs != null && setup['Mode'] != 'Endless')
          Text('Highest unlocked: Level ${1 + LevelSession.highestUnlocked(prefs!, 'bubble_blast', BubbleBlast.openings.length)}'),
        if (widget.spec == brickSpec && prefs != null)
          Text('Starting level: ${Bricks.startingLevel(prefs!)}'),
        for (final e in widget.spec.settings.entries) ...[
          const SizedBox(height: 12),
          Text(e.key),
          Wrap(
            spacing: 7,
            children: [
              for (final value in e.value)
                ChoiceChip(
                  label: Text(value),
                  avatar: widget.spec.id == snakeSpec.id && e.key == 'Skin'
                      ? CircleAvatar(backgroundColor: Snake.skins[value])
                      : null,
                  selected: setup[e.key] == value,
                  onSelected: (_) => setState(() {
                    if (playerColourSettings.containsKey(e.key)) {
                      final other = e.key == 'First colour'
                          ? 'Second colour'
                          : 'First colour';
                      if (setup[other] == value) setup[other] = setup[e.key]!;
                    }
                    setup[e.key] = value;
                  }),
                ),
            ],
          ),
        ],
        if (widget.spec.custom && setup['Mode'] == 'Custom')
          for (final k in ['Rows', 'Columns', 'Mines'])
            TextFormField(
              key: ValueKey(k),
              initialValue: setup[k] ?? (k == 'Mines' ? '10' : '9'),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: k),
              onChanged: (v) => setState(() => setup[k] = v),
            ),
        if (widget.spec.picture && setup['Tiles'] == 'Picture')
          FilledButton.tonalIcon(
            onPressed: busy ? null : pick,
            icon: const Icon(Icons.photo),
            label: Text(
              photo == null
                  ? 'Choose gallery picture'
                  : 'Change gallery picture',
            ),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: busy ? null : () => start(fresh: newPicture),
          child: Text(newPicture ? 'Play with this picture' : hasSave ? 'Resume' : 'Play'),
        ),
        if (hasSave)
          TextButton(
            onPressed: busy ? null : () => start(fresh: !newPicture),
            child: Text(newPicture ? 'Resume saved puzzle' : 'New game'),
          ),
      ],
    );
  }

  Widget board(Session g) {
    return AspectRatio(
      aspectRatio: g.aspect,
      child: LayoutBuilder(
        builder: (context, b) {
          Offset norm(Offset p) => Offset(
            (p.dx / b.maxWidth).clamp(0, 0.999999),
            (p.dy / b.maxHeight).clamp(0, 0.999999),
          );
          final surface = GestureDetector(
            key: ValueKey('board_${g.id}'),
            onLongPressStart: !g.zoom
                ? null
                : (e) {
                    if (!paused && !g.finished) {
                      _change(() => g.hold(norm(e.localPosition)));
                      origin = null;
                    }
                  },
            child: _swipeListener(
              behavior: HitTestBehavior.opaque,
              enabled: !g.screenSwipe && !paused && !g.finished,
              session: g,
              norm: norm,
              child: g is Bricks
                  ? RepaintBoundary(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _Board(g, repaint: brickRepaint),
                      ),
                    )
                  : CustomPaint(size: Size.infinite, painter: _Board(g)),
            ),
          );
          return g.zoom
              ? InteractiveViewer(
                  transformationController: transform,
                  maxScale: 5,
                  panEnabled: transform.value.getMaxScaleOnAxis() > 1.01,
                  onInteractionStart: (e) {
                    if (e.pointerCount > 1) {
                      pointer = null;
                      origin = null;
                    }
                  },
                  onInteractionEnd: (_) => setState(() {}),
                  child: surface,
                )
              : surface;
        },
      ),
    );
  }

  Widget playArea(Session game) {
    final showingResult = !paused && game.roundResult.isNotEmpty;
    final actions = paused ? <(String, VoidCallback)>[] : game.actions;
    if (!showingResult && !paused) {
      activeControls = [for (final (label, _) in actions) label];
    }
    final controls = <String, VoidCallback?>{
      // These games expose Undo only after the first move. Keep its slot even
      // when the history is empty so using the last undo cannot move the board.
      if (!paused &&
          (game is Sliding ||
              game is NumberMerge ||
              game is JumpGarden ||
              (game is Four && game.options['Match'] == 'Casual')))
        'Undo': null,
      if (showingResult)
        for (final label in activeControls) label: null,
      for (final (label, run) in actions)
        if (!showingResult || (!viewingBoard && game is NumberMerge && label == 'Undo'))
          label: switch (label) {
            'Undo (1)' || TubeSort.rewardedUndoLabel when game is TubeSort && !game.canUndo => null,
            'Hint' when !game.canOfferHint => null,
            TubeSort.rewardedUndoLabel || 'Hint' || '+1 Tube' || 'Restart' || 'Reset' || 'Clear' || 'New deal' =>
              () => _confirmAction(game, label, run),
            _ => () => _change(run),
          },
    };
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final detail = game.detail;
    final undoInStatusRow = game is Four && controls.containsKey('Undo');
    final toolbar = <String, VoidCallback?>{
      for (final action in controls.entries) ...{
        if (game is TubeSort &&
            action.key == 'Reset' &&
            !controls.containsKey('+1 Tube'))
          'Added': null,
        if (!undoInStatusRow || action.key != 'Undo') action.key: action.value,
      },
    };
    final hintLine =
        game is LampCircuit || game is PipeGarden || game is JumpGarden;
    final status = GameHeaderLine(
      paddingHeight: 12,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          for (final item in game.status.split('·'))
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(
                  item.trim(),
                  textAlign: TextAlign.center,
                  style: textTheme.labelLarge?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight * .52),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(12, 10, 12, hintLine ? 0 : 16),
              child: Column(
                children: [
                  if (undoInStatusRow)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(child: status),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          tooltip: 'Undo',
                          onPressed: controls['Undo'],
                          icon: const Icon(Icons.undo),
                        ),
                      ],
                    )
                  else
                    status,
                  if (toolbar.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ArcadeControls(actions: toolbar),
                    ),
                  if (hintLine)
                    // Use the existing gap for a hint instead of inserting a
                    // new row after the player has already studied the board.
                    SizedBox(
                      height: 48,
                      child: LayoutBuilder(
                        builder: (_, bounds) => FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: bounds.maxWidth,
                            child: Text(
                              detail,
                              style: textTheme.labelLarge,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (detail.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: DefaultTextStyle.merge(
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        child: _detailLine(game, detail),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                8,
                hintLine ? 0 : game is Bricks ? 8 : 32,
                8,
                0,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!paused)
                    Align(
                      alignment: Alignment.topCenter,
                      child: IgnorePointer(
                        ignoring: showingResult,
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            color: showingResult && !viewingBoard
                                ? Colors.black.withValues(alpha: 0.40)
                                : Colors.transparent,
                          ),
                          child: board(game),
                        ),
                      ),
                    ),
                  if (showingResult && !viewingBoard)
                    LayoutBuilder(
                      builder: (context, bounds) {
                        final height = (bounds.maxWidth / game.aspect).clamp(
                          0.0,
                          bounds.maxHeight,
                        );
                        // Shallow boards still need room for the result buttons.
                        final minimum = 220.0.clamp(0.0, bounds.maxHeight);
                        return Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            height: height < minimum ? minimum : height,
                            child: Center(child: resultPanel(game, actions)),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailLine(Session game, String detail) {
    final text = Text(detail, textAlign: TextAlign.center);
    if (game is Bricks) {
      return Stack(
        alignment: Alignment.center,
        children: [
          if (detail != Bricks.powerUpGuide)
            const Visibility.maintain(
              visible: false,
              child: Text(Bricks.powerUpGuide, textAlign: TextAlign.center),
            ),
          text,
        ],
      );
    }
    if (game is WordSearch) {
      // Reserve each check mark from the start so finding a word can never
      // send the last word onto a new line.
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 2,
        children: [
          for (final word in game.words)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 16,
                  child: game.found.containsKey(word)
                      ? const Icon(Icons.check, size: 16, semanticLabel: 'Found')
                      : null,
                ),
                Text(word),
              ],
            ),
        ],
      );
    }
    // Match history and the courier guide are fixed for the current board.
    if (game is Four || game.id == 'shadow_courier') return text;
    return GameHeaderLine(child: text);
  }

  Widget resultPanel(Session game, List<(String, VoidCallback)> actions) {
    final dailyCompleted = switch (game) {
      WordSearch g => g.options['Clock'] == 'Daily' && g.solved,
      ColorConnect g => g.options['Puzzle'] == 'Daily' && g.finished,
      _ => false,
    };
    final VoidCallback? continueGame = switch (game) {
      Snake snake when snake.canContinueAfterGameOver =>
        snake.continueAfterGameOver,
      NumberMerge numberMerge when numberMerge.canContinueAfterGameOver =>
        numberMerge.continueAfterGameOver,
      Four four when four.canContinueAfterGameOver =>
        four.continueAfterGameOver,
      Mines mines when mines.canContinueAfterGameOver =>
        mines.continueAfterGameOver,
      Bricks bricks when bricks.canContinueAfterGameOver =>
        bricks.continueAfterGameOver,
      Tower tower when tower.canContinueAfterGameOver =>
        tower.continueAfterGameOver,
      RewardedContinue reward when reward.canContinueAfterGameOver =>
        reward.continueAfterGameOver,
      _ => null,
    };
    final choices = <(String, VoidCallback)>[];
    if (game is LevelSession) {
      final canAdvance = game.level < game.unlocked;
      if (canAdvance && game.levelComplete) {
        choices.add((
          'Next level',
          () => setState(() => game.select(game.level + 1)),
        ));
      }
      if (game is! BubbleBlast || !canAdvance || !game.levelComplete) {
        choices.add((
          'Play again',
          () => _change(() => game.select(game.level)),
        ));
      }
      if (canAdvance && !game.levelComplete && game is! BubbleBlast) {
        choices.add((
          'Next level',
          () => setState(() => game.select(game.level + 1)),
        ));
      }
      if (game.level > 0 && game is! BubbleBlast) {
        choices.add((
          'Previous',
          () => setState(() => game.select(game.level - 1)),
        ));
      }
    } else {
      for (final (label, run) in actions) {
        if (label == 'Continue' || label == 'Next round') {
          choices.add((label, () => setState(run)));
        }
      }
      if (game.finished && !dailyCompleted) {
        final replayLabel = switch (game) {
          WordSearch wordSearch when wordSearch.solved => 'Play next',
          LampCircuit() => 'Play next',
          ColorConnect colorConnect
              when colorConnect.options['Puzzle'] == 'Levels' =>
            'Next puzzle',
          _ => 'Play again',
        };
        choices.add((
          replayLabel,
          () {
            game.replay();
            game.dispose();
            start(fresh: true);
          },
        ));
      }
    }
    choices.add(('Home', () async {
      // A single round can end before a best-of-three series is decided.
      if (!game.finished) {
        final confirmed = await DialogHelper.showExitConfirmation(
          context,
          message: 'Return to setup? Your unfinished series will be lost.',
        );
        if (!mounted || !confirmed || this.game != game) return;
      }
      setState(() {
        game.dispose();
        this.game = null;
      });
    }));

    final theme = Theme.of(context);
    const buttonStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(108, 48)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      shape: WidgetStatePropertyAll(StadiumBorder()),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Card(
          color: theme.colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  game.roundResult,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                if (continueGame != null) ...[
                  if (game is RewardedContinue) ...[
                    Text(game.continueDescription, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                  ],
                  ContinueRewardButtons(
                    gameId: widget.spec.id,
                    reason: 'continue_round',
                    onReward: () => _change(() {
                      pointer = null;
                      origin = null;
                      previous = null;
                      continueGame();
                      paused = gameplayBlocked;
                    }),
                  ),
                  const SizedBox(height: 8),
                ],
                if (game.roundResult.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => setState(() => viewingBoard = true),
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('View board'),
                  ),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (dailyCompleted)
                      const Chip(
                        avatar: Icon(Icons.check_circle_outline),
                        label: Text('Task completed'),
                      ),
                    FilledButton(
                      style: buttonStyle,
                      onPressed: choices.first.$2,
                      child: Text(choices.first.$1),
                    ),
                    for (final (label, run) in choices.skip(1))
                      OutlinedButton(
                        style: buttonStyle,
                        onPressed: run,
                        child: Text(label),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _swipeListener({
    required HitTestBehavior behavior,
    required bool enabled,
    required Session? session,
    required Offset Function(Offset) norm,
    required Widget child,
  }) {
    final active = enabled && session != null;
    return Listener(
      behavior: behavior,
      onPointerDown: !active
          ? null
          : (e) {
              if (pointer != null) return;
              pointer = e.pointer;
              origin = norm(e.localPosition);
              if (session is Bricks) {
                session.down(origin!);
                brickRepaint.value++;
              } else {
                setState(() => session.down(origin!));
                if (session.finished) _save();
              }
            },
      onPointerMove: !active
          ? null
          : (e) {
              if (pointer == e.pointer && origin != null) {
                if (session is Bricks) {
                  session.drag(norm(e.localPosition));
                  brickRepaint.value++;
                } else {
                  setState(() => session.drag(norm(e.localPosition)));
                  if (session.finished) _save();
                }
              }
            },
      onPointerCancel: !active
          ? null
          : (_) {
              pointer = null;
              origin = null;
              session.cancel();
              _save();
            },
      onPointerUp: !active
          ? null
          : (e) {
              if (pointer != e.pointer) return;
              pointer = null;
              final p = norm(e.localPosition);
              if (origin != null) {
                _change(() => session.up(p, p - origin!));
              }
              origin = null;
            },
      child: child,
    );
  }

  Future<void> _confirmAction(Session session, String label, VoidCallback run) async {
    if (_rewardPromptOpen || (label == 'Hint' && !session.canOfferHint)) return;
    _rewardPromptOpen = true;
    syncTicker();
    if (label == 'Hint' && session is JumpGarden) {
      final before = (session.level, session.pegs.fold(0, (bits, i) => bits | (1 << i)));
      final jump = await session.findHint();
      if (!mounted) return;
      final current = (session.level, session.pegs.fold(0, (bits, i) => bits | (1 << i)));
      if (game != session || paused || session.finished || current != before || jump == null) {
        _rewardPromptOpen = false;
        if (game == session && current == before && jump == null) {
          setState(() => session.deadEnd = true);
        }
        syncTicker();
        return;
      }
      final select = run;
      run = () { session.hintJump = jump; select(); };
    }
    if (!mounted) return;
    final dialogContext = context;
    if (!dialogContext.mounted) return;
    final paidUndo = label == TubeSort.rewardedUndoLabel;
    final rewarded = paidUndo || label == 'Hint' || label == '+1 Tube';
    final decision = rewarded
        ? DialogHelper.showRewardPrompt(
            dialogContext,
            gameId: widget.spec.id,
            reason: paidUndo
                ? 'undo_pour'
                : label == '+1 Tube'
                ? 'extra_tube'
                : 'hint',
            title: paidUndo
                ? 'Undo the last pour?'
                : label == '+1 Tube'
                ? 'Add an extra tube?'
                : 'Get a hint',
            message: paidUndo
                ? 'Watch an ad or spend 5 coins to undo one pour.'
                : label == '+1 Tube'
                ? 'Watch an ad to add one empty tube to this puzzle.'
                : session is Mines
                ? 'Watch an ad to reveal a safe square.'
                : 'Watch an ad to unlock a hint.',
          )
        : DialogHelper.showRestartConfirmation(
            dialogContext,
            title: switch (label) {
              'Clear' => 'Clear your marks?',
              'New deal' => 'Start a new deal?',
              'Reset' => 'Reset this puzzle?',
              _ => 'Restart game?',
            },
            message: switch (label) {
              'Clear' => 'Erase all marks on this board?',
              'New deal' => 'Replace your saved deal and shuffle a new one?',
              'Reset' => 'Reset this puzzle and restore your free undo? This replaces your saved moves and removes any extra tube.',
              _ when session is SavedRound && session.savesProgress =>
                'Start over and replace this saved game?',
              _ => 'Start the current round over?',
            },
            confirmLabel: label,
          );
    final accepted = await decision;
    if (!mounted) return;
    _rewardPromptOpen = false;
    // An earned reward belongs to this attempt even if Android paused it
    // while waiting for payment. Leave the timer stopped until Resume.
    if (accepted && game == session && (rewarded || !paused) && !session.finished) {
      _change(run);
    }
    syncTicker();
  }

  @override
  Widget build(BuildContext context) {
    syncTicker();
    final g = game;
    return PopScope(
      canPop: g == null || g.finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) exit();
      },
      child: Scaffold(
        bottomNavigationBar: (g != null)
            ? GameplayBannerSpace(gameId: widget.spec.id)
            : null,
        appBar: AppBar(
          title: Text(widget.spec.title),
          leading: BackButton(onPressed: exit),
          actions: [
            if (g == null) GameHelpButton(widget.spec.id),
            if (g != null && viewingBoard)
              TextButton(
                onPressed: () => setState(() => viewingBoard = false),
                child: Text('Show result', style: TextStyle(color: Theme.of(context).appBarTheme.foregroundColor)),
              ),
            if (g != null && !g.finished && !viewingBoard)
              IconButton(
                tooltip: paused ? 'Resume' : 'Pause',
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                onPressed: () => _change(() {
                  paused = !paused;
                  pointer = null;
                  g.cancel();
                }),
              ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final unit = max(1.0, min(bounds.maxWidth, bounds.maxHeight));
              return _swipeListener(
                behavior: HitTestBehavior.translucent,
                enabled: g != null && !paused && !g.finished && g.screenSwipe,
                session: g,
                norm: (p) => Offset(p.dx / unit, p.dy / unit),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        child: g == null ? menu() : playArea(g),
                      ),
                    ),
                    if (g != null && paused)
                      Center(
                        child: FilledButton(
                          onPressed: () => setState(() => paused = false),
                          child: const Text('Resume'),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Board extends CustomPainter {
  _Board(this.game, {super.repaint});
  final Session game;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    game.draw(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Board old) => true;
}
