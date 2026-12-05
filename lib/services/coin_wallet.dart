import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CoinWallet {
  CoinWallet._();

  static final instance = CoinWallet._();
  static const _key = 'gamenest_coin_balance';
  final _balance = ValueNotifier<int>(0);
  ValueListenable<int> get balance => _balance;

  Future<void>? _loading;
  Future<void> _pending = Future.value();

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    _balance.value = prefs.getInt(_key) ?? 0;
  }

  Future<void> credit(int amount) {
    if (amount <= 0) throw ArgumentError.value(amount, 'amount');
    return _change(amount).then((_) {});
  }

  Future<bool> spendRewardCoins() => _change(-5);

  Future<bool> _change(int amount) {
    final write = _pending.then((_) async {
      await load();
      final prefs = await SharedPreferences.getInstance();
      final next = _balance.value + amount;
      if (next < 0) return false;
      if (!await prefs.setInt(_key, next)) {
        throw StateError('Could not save coins');
      }
      _balance.value = next;
      return true;
    });
    _pending = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }
}
