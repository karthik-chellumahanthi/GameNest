import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'ludo_controller.dart';
import 'ludo_models.dart';

class LudoSave {
  LudoSave(this.prefs);
  final SharedPreferences prefs;
  static const _key = 'ludo_match_v1';

  bool get hasMatch => prefs.containsKey(_key);

  LudoController? read() {
    if (!hasMatch) return null;
    try {
      return LudoController.restore(jsonDecode(prefs.getString(_key)!));
    } catch (_) {
      prefs.remove(_key);
      return null;
    }
  }

  Future<bool> write(LudoController match) {
    if (match.status == GameStatus.gameOver) return prefs.remove(_key);
    return prefs.setString(_key, jsonEncode(match.snapshot()));
  }
}
