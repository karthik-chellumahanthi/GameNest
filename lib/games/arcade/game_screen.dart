import 'dart:convert';

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/dialog_helper.dart';
import 'session.dart';
import 'level_session.dart';
import '../sliding/sliding.dart';
import '../color_connect/color_connect.dart';
import '../word_search/word_search.dart';
import 'package:flutter/services.dart';

class ArcadeScreen extends StatefulWidget {
  const ArcadeScreen(this.spec, {super.key});
  final GameSpec spec;
  @override
  State<ArcadeScreen> createState() => _ArcadeState();
}

class _ArcadeState extends State<ArcadeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Setup setup = {
    for (final e in widget.spec.settings.entries) e.key: e.value.first,
  };
  late final Ticker ticker;
  Duration? previous;
  Session? game;
  SharedPreferences? prefs;
  bool paused = false, leaving = false;
  ui.Image? photo;
  Offset? origin;
  int? pointer;
  final transform = TransformationController();
  @override
  void initState() {
    super.initState();
    ticker = createTicker(frame);
    WidgetsBinding.instance.addObserver(this);
    load().then((p) {
      if (mounted) setState(() => prefs = p);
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

  void frame(Duration time) {
    final last = previous;
    previous = time;
    if (last == null || paused || game == null || game!.finished) return;
    final session = game!;
    final before = (session.status, session.detail, session.result);
    final animate = session.continuous;
    session.tick((time - last).inMicroseconds / 1e6);
    if (animate ||
        session.continuous ||
        before != (session.status, session.detail, session.result)) {
      setState(() {});
    }
  }

  void start() {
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
    final g = widget.spec.start(Map.of(setup), prefs!);
    if (g is Sliding) g.photo = photo;
    setState(() {
      game = g;
      paused = false;
      previous = null;
      pointer = null;
      transform.value = Matrix4.identity();
    });
    if (!ticker.isActive) ticker.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && game != null && !game!.finished) {
      game!.cancel();
      setState(() {
        paused = true;
        pointer = null;
      });
    }
  }

  Future<void> exit() async {
    if (leaving) return;
    if (game != null && !game!.finished) {
      leaving = true;
      setState(() => paused = true);
      final ok = await DialogHelper.showExitConfirmation(context);
      leaving = false;
      if (!mounted || !ok) return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    ticker.dispose();
    transform.dispose();
    photo?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> pick() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (f == null) return;
      final codec = await ui.instantiateImageCodec(await f.readAsBytes());
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() {
        photo?.dispose();
        photo = img;
        setup['Tiles'] = 'Picture';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open that picture.')),
        );
      }
    }
  }

  Widget menu() {
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        Text(widget.spec.emoji, style: const TextStyle(fontSize: 50)),
        Text(
          widget.spec.description,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final e in widget.spec.settings.entries) ...[
          const SizedBox(height: 12),
          Text(e.key),
          Wrap(
            spacing: 7,
            children: [
              for (final value in e.value)
                ChoiceChip(
                  label: Text(value),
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
        if (widget.spec.names)
          for (final k in ['Player 1', 'Player 2'])
            TextFormField(
              initialValue: setup[k] ?? k,
              decoration: InputDecoration(labelText: k),
              onChanged: (v) => setup[k] = v.trim().isEmpty ? k : v.trim(),
            ),
        if (widget.spec.custom && setup['Mode'] == 'Custom')
          for (final k in ['Rows', 'Columns', 'Mines'])
            TextFormField(
              key: ValueKey(k),
              initialValue: setup[k] ?? (k == 'Mines' ? '10' : '9'),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: k),
              onChanged: (v) => setup[k] = v,
            ),
        if (widget.spec.picture && setup['Tiles'] == 'Picture')
          TextButton.icon(
            onPressed: pick,
            icon: const Icon(Icons.photo),
            label: Text(
              photo == null
                  ? 'Choose gallery picture'
                  : 'Change gallery picture',
            ),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: prefs == null ? null : start,
          child: const Text('Play'),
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
                      setState(() => g.hold(norm(e.localPosition)));
                      origin = null;
                    }
                  },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (paused || g.finished || pointer != null) return;
                pointer = e.pointer;
                origin = norm(e.localPosition);
                setState(() => g.down(origin!));
              },
              onPointerMove: (e) {
                if (pointer == e.pointer &&
                    origin != null &&
                    !paused &&
                    !g.finished) {
                  setState(() => g.drag(norm(e.localPosition)));
                }
              },
              onPointerCancel: (_) {
                pointer = null;
                origin = null;
                g.cancel();
              },
              onPointerUp: (e) {
                if (pointer != e.pointer) return;
                pointer = null;
                final p = norm(e.localPosition);
                if (origin != null && !paused && !g.finished) {
                  setState(() => g.up(p, p - origin!));
                }
                origin = null;
              },
              child: CustomPaint(size: Size.infinite, painter: _Board(g)),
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

  @override
  Widget build(BuildContext context) {
    final g = game;
    return PopScope(
      canPop: g == null || g.finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.spec.title),
          leading: BackButton(onPressed: exit),
          actions: [
            if (g != null && !g.finished)
              IconButton(
                tooltip: paused ? 'Resume' : 'Pause',
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                onPressed: () => setState(() {
                  paused = !paused;
                  pointer = null;
                  g.cancel();
                }),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: g == null
                  ? menu()
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            g.status,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: paused
                                  ? FilledButton(
                                      onPressed: () =>
                                          setState(() => paused = false),
                                      child: const Text('Resume'),
                                    )
                                  : board(g),
                            ),
                          ),
                        ),
                        if (g.detail.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(
                              g.detail,
                              textAlign: TextAlign.center,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        if (g.finished)
                          Text(
                            g.result,
                            style: Theme.of(context).textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            if (!paused)
                              for (final a in g.actions)
                                TextButton(
                                  onPressed: () => setState(a.$2),
                                  child: Text(a.$1),
                                ),
                            if (g.finished) ...[
                              if (g is! LevelSession)
                                TextButton(
                                  onPressed: () {
                                    g.replay();
                                    start();
                                  },
                                  child: Text(
                                    g is ColorConnect &&
                                            g.options['Puzzle'] == 'Levels'
                                        ? 'Next puzzle'
                                        : 'Play again',
                                  ),
                                ),
                              TextButton(
                                onPressed: () => setState(() => game = null),
                                child: const Text('Setup'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Board extends CustomPainter {
  _Board(this.game);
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
