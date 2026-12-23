import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const slidingSpec = GameSpec(
  'sliding',
  'Sliding Puzzle',
  '🧩',
  'Slide a tile into the gap to rebuild the ordered square.',
  {
    'Mode': ['Easy', 'Medium', 'Hard', 'Expert'],
    'Tiles': ['Numbers', 'Picture'],
  },
  Sliding.new,
  picture: true,
);

class Sliding extends Session with SavedRound {
  @override
  RoundData snapshot() => {
    'tiles': tiles, 'undo': undo, 'trail': trail, 'time': time,
    if (pictureId != null) 'pictureId': pictureId,
  };

  @override
  void restoreSnapshot(RoundData data) {
    final size = columns * rows;
    tiles = savedInts(data['tiles'], length: size, max: size - 1);
    requireSave(tiles.toSet().length == size && !solved);
    undo.addAll(savedInts(data['undo'], max: size - 1));
    trail..clear()..addAll(savedInts(data['trail'], max: size - 1));
    moves = undo.length;
    time = savedTime(data['time']);
    if (data['pictureId'] != null) {
      requireSave(options['Tiles'] == 'Picture');
      pictureId = savedInt(data['pictureId']);
    }
  }

  Sliding(super.options, super.prefs) : super(id: 'sliding') {
    tiles = List.generate(
      columns * columns,
      (i) => (i + 1) % (columns * columns),
    );
    int prev = -1;
    for (var i = 0; i < columns * columns * 12 || solved; i++) {
      final choices = neighbors.where((v) => v != prev).toList();
      prev = blank;
      slide(choices[random.nextInt(choices.length)]);
    }
  }
  @override
  int get columns => 3 + ['Easy', 'Medium', 'Hard', 'Expert'].indexOf(mode);
  ui.Image? photo;
  int? pictureId;
  late List<int> tiles;
  final trail = <int>[], undo = <int>[];
  bool preview = false;
  int moves = 0;
  double time = 0;
  Offset? _pressOrigin;
  int? _pressCell;
  bool _slidOnDrag = false;
  bool get solved => Iterable<int>.generate(
    tiles.length,
  ).every((i) => tiles[i] == (i + 1) % tiles.length);
  int get blank => tiles.indexOf(0);
  Iterable<int> get neighbors => Iterable<int>.generate(
    tiles.length,
  ).where((i) => distance(i, blank) == 1);
  void slide(int i) {
    final old = blank;
    tiles[old] = tiles[i];
    tiles[i] = 0;
    if (trail.isNotEmpty && trail.last == i) {
      trail.removeLast();
    } else {
      trail.add(old);
    }
  }

  void play(int i) {
    if (!preview && distance(i, blank) == 1) {
      undo.add(blank);
      slide(i);
      moves++;
      if (solved) {
        final t = time.ceil().clamp(1, 999999);
        record(moves, lowest: true);
        final k = '${recordKey}_time';
        if (t < (prefs.getInt(k) ?? 1000000)) prefs.setInt(k, t);
        final rating =
            1 +
            (moves <= columns * columns * 6 ? 1 : 0) +
            (time <= columns * columns * 8 ? 1 : 0);
        result = 'Puzzle complete!  ${'★' * rating}${'☆' * (3 - rating)}';
      }
    }
  }

  bool _swipeTowardBlank(int fromCell, Offset d) {
    final dir = swipe(d);
    if (dir == null) return false;
    final targetCol = fromCell % columns + dir.$1;
    final targetRow = fromCell ~/ columns + dir.$2;
    if (targetCol < 0 ||
        targetCol >= columns ||
        targetRow < 0 ||
        targetRow >= rows) {
      return false;
    }
    if (targetRow * columns + targetCol == blank) {
      play(fromCell);
      return true;
    }
    return false;
  }

  @override
  void down(Offset p) {
    _pressOrigin = p;
    _pressCell = cell(p);
    _slidOnDrag = false;
  }

  @override
  void drag(Offset p) {
    if (_slidOnDrag || _pressOrigin == null || _pressCell == null) return;
    if (_swipeTowardBlank(_pressCell!, p - _pressOrigin!)) {
      _slidOnDrag = true;
    }
  }

  @override
  void cancel() {
    _pressOrigin = null;
    _pressCell = null;
    _slidOnDrag = false;
  }

  @override
  void up(Offset p, Offset d) {
    final startCell = _pressCell;
    final alreadySlid = _slidOnDrag;
    _pressOrigin = null;
    _pressCell = null;
    _slidOnDrag = false;
    if (alreadySlid) return;
    if (swipe(d) != null) {
      if (startCell != null) {
        _swipeTowardBlank(startCell, d);
      }
      return;
    }
    play(cell(p));
  }
  @override
  bool get needsTick => true;
  @override
  void tick(double dt) {
    time += dt;
  }

  @override
  String get status => '$moves moves   ·   ${time.floor()} s';
  @override
  String get detail =>
      'Best moves ${best == 0 ? '—' : best}   ·   Best time ${prefs.getInt('${recordKey}_time') ?? '—'} s';
  @override
  List<(String, VoidCallback)> get actions => finished
      ? []
      : [
          if (undo.isNotEmpty)
            (
              'Undo',
              () {
                slide(undo.removeLast());
                moves--;
              },
            ),
          if (options['Tiles'] == 'Picture')
            (preview ? 'Hide preview' : 'Preview', () => preview = !preview),
        ];
  @override
  void draw(Canvas c, Size s) {
    for (int i = 0; i < tiles.length; i++) {
      final n = preview ? (i + 1) % tiles.length : tiles[i];
      final dest = tile(i, s).deflate(1.5);
      if (n == 0 && !preview) continue;
      final src = n == 0 ? tiles.length - 1 : n - 1;
      if (options['Tiles'] == 'Picture') {
        if (photo != null) {
          final im = photo!, side = min(im.width, im.height).toDouble();
          c.drawImageRect(
            im,
            tile(
              src,
              Size.square(side),
            ).shift(Offset((im.width - side) / 2, (im.height - side) / 2)),
            dest,
            Paint(),
          );
        } else {
          c.save();
          c.clipRect(dest);
          final offset = dest.topLeft - tile(src, s).topLeft;
          c.translate(offset.dx, offset.dy);
          c.drawRect(Offset.zero & s, Paint()..color = const Color(0xffffd78b));
          c.drawCircle(
            Offset(s.width * .7, s.height * .3),
            s.width * .18,
            Paint()..color = Colors.deepOrange,
          );
          for (int j = 0; j < 3; j++) {
            c.drawOval(
              Rect.fromLTWH(
                -s.width * .4 + j * s.width * .4,
                s.height * (.4 + j * .1),
                s.width,
                s.height,
              ),
              Paint()..color = palette[j * 2],
            );
          }
          c.restore();
        }
      } else {
        c.drawRRect(
          RRect.fromRectAndRadius(dest, const Radius.circular(7)),
          Paint()..color = palette[(n - 1) ~/ columns],
        );
        caption(c, dest, '$n', Colors.white);
      }

    }
  }
}
