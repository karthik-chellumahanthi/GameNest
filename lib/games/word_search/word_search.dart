import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const wordSpec = GameSpec(
  'word_search',
  'Word Search',
  '🔎',
  'Drag a straight line through each hidden word.',
  {
    'Mode': ['Easy', 'Medium', 'Hard', 'Expert'],
    'Clock': ['Relax', 'Challenge', 'Daily'],
    'Collection': [
      'Animals',
      'Fruits',
      'Countries',
      'Sports',
      'Technology',
      'Movies',
      'Food',
      'Vehicles',
      'Science',
      'General',
    ],
  },
  WordSearch.new,
);

class WordSearch extends Session with RewardedContinue, SavedRound {
  @override
  RoundData snapshot() => {
    'letters': letters,
    'words': words,
    'placed': placed,
    'found': found,
    'remaining': remaining,
  };

  @override
  void restoreSnapshot(RoundData data) {
    final expected = words.length;
    letters = List<String>.from(data['letters'] as List);
    words = List<String>.from(data['words'] as List);
    requireSave(
      letters.length == columns * rows &&
          words.toSet().length == expected &&
          words.length == expected &&
          letters.every((s) => s.length == 1),
    );
    for (final (key, paths) in [('placed', placed), ('found', found)]) {
      paths.clear();
      for (final entry in (data[key] as RoundData).entries) {
        final word = entry.key;
        final path = savedInts(
          entry.value,
          length: word.length,
          max: letters.length - 1,
        );
        final text = path.map((i) => letters[i]).join();
        requireSave(
          words.contains(word) &&
              (word == text || word == text.split('').reversed.join()),
        );
        paths[word] = path;
      }
    }
    remaining = savedTime(data['remaining']);
    requireSave(remaining > 0 && placed.length == words.length && !solved);
  }

  WordSearch(super.options, super.prefs, {DateTime? date})
    : super(id: 'word_search') {
    final day = date ?? DateTime.now();
    final rng = _daily
        ? Random(day.year * 10000 + day.month * 100 + day.day)
        : random;
    final pool = (dictionary['English'][_collection] as List)
        .cast<String>()
        .where((word) => word.length <= columns)
        .toSet();
    final count = [5, 8, 12, 15][difficulty];
    words = _daily
        ? _dailyWords(pool.toList(), count, day)
        : _nextWords(pool, count);
    words.shuffle(rng);
    generate(rng);
  }

  bool get _daily => options['Clock'] == 'Daily';
  String get _collection => options['Collection']!;
  String get _historyKey => 'word_search_recent_$_collection';
  bool _recorded = false;

  List<String> _nextWords(Set<String> pool, int count) {
    // Share the most recently played words across difficulties and clocks.
    // Prefer unseen words, then recycle outside the last four boards.
    final history = prefs.getStringList(_historyKey) ?? const <String>[];
    final recent = history.where(pool.contains).toSet();
    final unseen = pool.difference(recent).toList()..shuffle(random);
    final cooldown = min(count * 4, pool.length - count);
    final older = recent.skip(cooldown).toList()..shuffle(random);
    return [...unseen, ...older].take(count).toList();
  }

  List<String> _dailyWords(List<String> pool, int count, DateTime day) {
    // A fixed shuffle and a date-based window keep Daily independent of
    // play history. A coprime step visits every start before repeating.
    final category = wordSpec.settings['Collection']!.indexOf(_collection);
    pool.shuffle(Random(category * 4 + difficulty));
    var step = count;
    while (step.gcd(pool.length) != 1) {
      step++;
    }
    final days =
        DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return List.generate(count, (i) => pool[(days * step + i) % pool.length]);
  }

  @override
  Future<bool> saveRound({bool force = false}) {
    // Setup builds a candidate before confirming a new game or restoring
    // a save. Only the board actually opened by the player counts.
    if (_daily || _recorded) return super.saveRound(force: force);
    _recorded = true;
    final previous = prefs.getStringList(_historyKey) ?? const <String>[];
    final recent = {...words, ...previous};
    return Future.wait([
      super.saveRound(force: force),
      prefs.setStringList(_historyKey, recent.toList()),
    ]).then((results) => results.first);
  }

  static late Map<String, dynamic> dictionary;
  static void read(String s) {
    dictionary = jsonDecode(s);
  }

  int get difficulty => ['Easy', 'Medium', 'Hard', 'Expert'].indexOf(mode);
  @override
  int get columns => [6, 10, 12, 15][difficulty];
  late List<String> letters, words;
  final placed = <String, List<int>>{}, found = <String, List<int>>{};
  bool get solved => found.length == words.length;

  @override
  bool get eligibleForContinue =>
      options['Clock'] == 'Challenge' && remaining == 0 && !solved;

  @override
  String get continueDescription =>
      'Get 30 more seconds and keep your found words.';

  @override
  void restoreForContinue() {
    cancel();
    remaining = 30;
  }

  int start = -1;
  List<int> selected = [];
  double remaining = 180, flash = 0;
  void generate(Random rng) {
    final order = List.of(words)..sort((a, b) => b.length.compareTo(a.length));
    final dirs = [
      (1, 0),
      (0, 1),
      (1, 1),
      if (difficulty >= 2) ...[(-1, 0), (0, -1), (-1, -1), (1, -1), (-1, 1)],
    ];
    for (int attempt = 0; ; attempt++) {
      letters = List.filled(columns * columns, '');
      placed.clear();
      for (int w = 0; w < order.length; w++) {
        final word = order[w];
        final choices = <List<int>>[];
        if (attempt >= 12) {
          choices.add(List.generate(word.length, (i) => w * columns + i));
        } else {
          for (int j = 0; j < letters.length; j++) {
            for (final (dx, dy) in dirs) {
              final ex = j % columns + dx * (word.length - 1),
                  ey = j ~/ columns + dy * (word.length - 1);
              if (ex < 0 || ey < 0 || ex >= columns || ey >= columns) continue;
              final path = List.generate(
                word.length,
                (i) => j + i * (dy * columns + dx),
              );
              if (Iterable<int>.generate(path.length).every(
                (i) => letters[path[i]].isEmpty || letters[path[i]] == word[i],
              )) {
                choices.add(path);
              }
            }
          }
        }
        if (choices.isEmpty) break;
        final path = choices[rng.nextInt(choices.length)];
        placed[word] = path;
        for (int i = 0; i < path.length; i++) {
          letters[path[i]] = word[i];
        }
      }
      if (placed.length == words.length) break;
    }
    for (int i = 0; i < letters.length; i++) {
      if (letters[i].isEmpty) {
        letters[i] = String.fromCharCode(65 + rng.nextInt(26));
      }
    }
  }

  @override
  void down(Offset p) {
    start = cell(p);
    selected = [start];
  }

  @override
  void drag(Offset p) {
    if (start < 0) return;
    final end = cell(p),
        dx = end % columns - start % columns,
        dy = end ~/ columns - start ~/ columns;
    selected = dx != 0 && dy != 0 && dx.abs() != dy.abs()
        ? []
        : List.generate(
            max(dx.abs(), dy.abs()) + 1,
            (i) => start + i * (dx.sign + dy.sign * columns),
          );
  }

  @override
  void cancel() {
    start = -1;
    selected = [];
  }

  @override
  void up(Offset p, Offset d) {
    drag(p);
    final word = selected.map((i) => letters[i]).join(),
        reverse = word.split('').reversed.join();
    final key = words.contains(word) ? word : reverse;
    if (words.contains(key) && !found.containsKey(key)) {
      found[key] = List.of(selected);
      flash = .35;
      if (solved) result = 'All words found!';
    }
    cancel();
  }

  @override
  bool get continuous => flash > 0;
  @override
  bool get needsTick => continuous || options['Clock'] == 'Challenge';
  @override
  void tick(double dt) {
    flash = max(0, flash - dt);
    if (options['Clock'] == 'Challenge') {
      remaining = max(0, remaining - dt);
      if (remaining == 0) result = 'Time is up';
    }
  }

  @override
  String get status =>
      '${found.length} / ${words.length} found${options['Clock'] == 'Challenge' ? '   ·   ${remaining.ceil()} s' : ''}';
  @override
  String get detail =>
      words.map((w) => found.containsKey(w) ? '✓ $w' : w).join('   ');
  @override
  void draw(Canvas c, Size s) {
    grid(
      c,
      s,
      (i) {
        if (selected.contains(i)) return Colors.amber.shade300;
        int j = 0;
        for (final path in found.values) {
          if (path.contains(i)) {
            return Color.lerp(
              palette[j % palette.length],
              Colors.white,
              .55 + (j == found.length - 1 ? flash : 0),
            )!;
          }
          j++;
        }
        return const Color(0xffedf0f5);
      },
      label: (i) => letters[i],
      ink: const Color(0xff24344b),
      inset: .6,
    );
  }
}
