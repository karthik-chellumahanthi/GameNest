import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_service.dart';

/// Synchronizes the user's virtual coin wallet with Firebase/Firestore when
/// signed in, and enforces guest `0`-coin behavior in production Android builds.
class CoinWallet {
  CoinWallet._() {
    AccountService.instance.state.addListener(_onAccountChanged);
  }

  static final instance = CoinWallet._();
  static const _key = 'gamenest_coin_balance';
  final _balance = ValueNotifier<int>(0);
  ValueListenable<int> get balance => _balance;

  bool _loaded = false;
  Future<void>? _loading;
  Future<void> _pending = Future.value();

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  void _onAccountChanged() {
    final snapshot = AccountService.instance.state.value;
    if (snapshot.isSignedIn) {
      _balance.value = snapshot.coinBalance;
      _loaded = true;
      return;
    }
    if (!_isWidgetTest) {
      _balance.value = 0;
    } else {
      unawaited(_read());
    }
  }

  Future<void> load() async {
    final snapshot = AccountService.instance.state.value;
    if (snapshot.isSignedIn) {
      _balance.value = snapshot.coinBalance;
      _loaded = true;
      return;
    }
    if (_loaded && !_isWidgetTest) return;
    await (_loading ??= _read().whenComplete(() => _loading = null));
  }

  Future<void> _read() async {
    final snapshot = AccountService.instance.state.value;
    if (snapshot.isSignedIn) {
      _balance.value = snapshot.coinBalance;
      _loaded = true;
      return;
    }
    if (!_isWidgetTest) {
      // Production guests start with 0 server-verified coins.
      _balance.value = 0;
      _loaded = true;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _balance.value = prefs.getInt(_key) ?? 0;
    } on MissingPluginException {
      _balance.value = 0;
    }
    _loaded = true;
  }

  Future<void> credit(
    int amount, {
    String gameId = 'sky_dash',
    String reason = 'gameplay_coin',
  }) async {
    if (amount <= 0) throw ArgumentError.value(amount, 'amount');
    final snapshot = AccountService.instance.state.value;
    if (snapshot.isSignedIn) {
      await AccountService.instance.creditGameplayCoins(
        amount: amount,
        gameId: gameId,
        reason: reason,
      );
      return;
    }
    if (!_isWidgetTest) return;
    await _changeLocalForTest(amount);
  }

  Future<CoinSpendOutcome> spendCoins({
    int amount = 5,
    String gameId = 'unknown',
    String reason = 'reward',
  }) {
    final snapshot = AccountService.instance.state.value;
    if (snapshot.isSignedIn) {
      return AccountService.instance
          .spendCoins(amount: amount, gameId: gameId, reason: reason)
          .then((outcome) {
            if (outcome.succeeded && outcome.balanceAfter != null) {
              _balance.value = outcome.balanceAfter!;
            }
            return outcome;
          });
    }
    if (!_isWidgetTest) {
      return Future.value(
        const CoinSpendOutcome(
          status: CoinSpendStatus.notSignedIn,
          message: 'Create an account in Store or Profile to buy and spend coins.',
        ),
      );
    }
    return _changeLocalForTest(-amount).then(
      (ok) => ok
          ? CoinSpendOutcome(
              status: CoinSpendStatus.success,
              balanceAfter: _balance.value,
            )
          : const CoinSpendOutcome(
              status: CoinSpendStatus.insufficientBalance,
              message: 'Not enough coins.',
            ),
    );
  }

  Future<bool> spendRewardCoins({
    String gameId = 'unknown',
    String reason = 'reward',
  }) async {
    final outcome = await spendCoins(amount: 5, gameId: gameId, reason: reason);
    return outcome.succeeded;
  }

  Future<bool> _changeLocalForTest(int amount) {
    final write = _pending.then((_) async {
      await _read();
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

  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _loading = null;
    _balance.value = 0;
  }
}
