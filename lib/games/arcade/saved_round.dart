part of 'session.dart';

typedef RoundData = Map<String, dynamic>;

void requireSave(bool valid) {
  if (!valid) throw const FormatException('Invalid saved round');
}

int savedInt(Object? value, {int min = 0, int? max}) {
  final n = value as int;
  requireSave(n >= min && (max == null || n <= max));
  return n;
}

double savedTime(Object? value) {
  final t = (value as num).toDouble();
  requireSave(t.isFinite && t >= 0);
  return t;
}

List<int> savedInts(
  Object? value, {
  int? length,
  int min = 0,
  required int max,
}) {
  final list = List<int>.from(value as List);
  requireSave(
    (length == null || length == list.length) &&
        list.every((n) => n >= min && n <= max),
  );
  return list;
}

/// Saves belong to the device, like 2048. Cosmetic settings do not split a run.
mixin SavedRound on Session {
  RoundData snapshot();
  void restoreSnapshot(RoundData data);
  bool get savesProgress => true;

  // Captured when the puzzle is created, even if play crosses midnight.
  final String _day = today();
  static String today() => DateTime.now().toIso8601String().split('T').first;
  static bool daily(Setup setup) =>
      setup['Clock'] == 'Daily' || setup['Puzzle'] == 'Daily';

  static String keyFor(String id, Setup setup) {
    final settings = Map.of(setup)
      ..remove('Skin')
      ..remove('Markers')
      ..remove('First colour')
      ..remove('Second colour');
    if (id == 'mines') {
      for (final key in ['Rows', 'Columns', 'Mines']) {
        if (setup['Mode'] != 'Custom') {
          settings.remove(key);
        } else {
          settings[key] ??= key == 'Mines' ? '10' : '9';
        }
      }
    }
    final names = settings.keys.toList()..sort();
    return 'round_v1_${id}_${jsonEncode([for (final k in names) settings[k]])}';
  }

  static RoundData? read(SharedPreferences prefs, String id, Setup setup) {
    final key = keyFor(id, setup);
    final raw = prefs.get(key);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw as String) as RoundData;
      requireSave(
        data['state'] is RoundData && (!daily(setup) || data['day'] == today()),
      );
      return data;
    } catch (_) {
      prefs.remove(key);
      return null;
    }
  }

  static Setup? lastSetup(SharedPreferences prefs, GameSpec spec) {
    final last = prefs.get('round_last_${spec.id}');
    if (last is! String) return null;
    try {
      final settings = Setup.from(jsonDecode(last) as Map);
      if (!spec.settings.entries.every(
        (e) => e.value.contains(settings[e.key]),
      )) {
        return null;
      }
      if (read(prefs, spec.id, settings) != null) return settings;
    } catch (_) {
      prefs.remove('round_last_${spec.id}');
    }
    return null;
  }

  String get saveKey => keyFor(id, options);

  void restoreRound(RoundData data) {
    requireSave(savesProgress && (!daily(options) || data['day'] == _day));
    restoreSnapshot(data['state'] as RoundData);
    final Session session = this;
    if (session is RewardedContinue) {
      session._usedContinue = data['continued'] as bool;
    }
  }

  /// Write only on actual changes. A loss clears the slot immediately.
  /// A rewarded continuation will create a new snapshot with its flag set.
  Future<bool> saveRound({bool force = false}) async {
    if (!savesProgress) return true;
    final key = saveKey;
    if (daily(options) && today() != _day) return false;
    if (finished) {
      return !prefs.containsKey(key) || await prefs.remove(key);
    }
    final Session session = this;
    final data = jsonEncode({
      if (daily(options)) 'day': _day,
      if (session is RewardedContinue) 'continued': session._usedContinue,
      'state': snapshot(),
    });
    final lastKey = 'round_last_$id';
    final settings = jsonEncode(options);
    final writes = [
      if (force || prefs.get(key) != data) prefs.setString(key, data),
      if (prefs.get(lastKey) != settings) prefs.setString(lastKey, settings),
    ];
    return (await Future.wait(writes)).every((ok) => ok);
  }
}
