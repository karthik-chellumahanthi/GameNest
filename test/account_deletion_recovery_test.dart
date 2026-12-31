import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/connectivity_helper.dart';
import 'package:game_nest/models/account_models.dart';
import 'package:game_nest/screens/profile_screen.dart';
import 'package:game_nest/services/account_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = AccountService.instance;
  const marker = 'gamenest_pending_deletion_v1_player';
  const cache = 'gamenest_pass_cache_v1';
  final player = AccountSnapshot(
    initialized: true,
    signedInUid: 'player',
    cachedCoinBalance: 95,
    effectivePass: AdFreePassState.fromMap({
      'isActive': true,
      'status': 'active',
      'passType': 'lifetime',
      'coveredGameIds': ['chess'],
    }),
  );
  late SharedPreferences prefs;
  late int requests;
  late bool online;

  Future<AccountDeletionResult> submit() => service.requestAccountDeletion(
    expectedUid: 'player',
    password: 'only-for-reauth',
  );
  Future<void> missing(String uid) async {
    throw FirebaseAuthException(code: 'user-not-found');
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({cache: 'old profile'});
    prefs = await SharedPreferences.getInstance();
    service.resetForTest();
    service.setStateForTest(player);
    online = true;
    requests = 0;
    ConnectivityHelper.debugHasInternetOverride = () async => online;
    service.debugDeletionReauthOverride = (_, _) async {};
    service.debugRequestDeletionOverride = () async {
      requests++;
      throw FirebaseFunctionsException(
        code: 'internal',
        message: 'Lost response',
      );
    };
    service.debugDeletionReloadOverride = missing;
  });
  tearDown(() {
    ConnectivityHelper.debugHasInternetOverride = null;
    service.resetForTest();
  });

  test('Auth confirms deletion after the callable response is lost', () async {
    expect(player.effectivePass.coversGame('chess'), isTrue);
    expect(await submit(), AccountDeletionResult.deleted);
    expect(requests, 1);
    expect(service.state.value.isSignedIn, isFalse);
    expect(service.state.value.coinBalance, 0);
    expect(service.state.value.effectivePass.coversGame('chess'), isFalse);
    expect(prefs.containsKey(cache), isFalse);
    expect(prefs.containsKey(marker), isFalse);
  });

  testWidgets(
    'offline after submission keeps the session and automatically rechecks',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final checks = <String>[];
      service.debugDeletionReloadOverride = (uid) async {
        checks.add(uid);
        await missing(uid);
      };
      service.debugRequestDeletionOverride = () async {
        requests++;
        online = false;
        throw TimeoutException('disconnected');
      };
      expect(await submit(), AccountDeletionResult.pending);
      expect(service.state.value.coinBalance, 95);
      expect(service.state.value.deletionPending, isTrue);
      expect(prefs.getInt(marker), isNotNull);
      expect(prefs.getKeys(), {cache, marker});
      await expectLater(submit(), throwsStateError);
      online = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(checks, ['player']);
      expect(requests, 1);
      expect(service.state.value.isSignedIn, isFalse);
      expect(prefs.containsKey(marker), isFalse);
    },
  );

  testWidgets(
    'Profile checks a pending deletion after restart without resubmitting',
    (tester) async {
      service.debugDeletionReloadOverride = (_) async =>
          throw FirebaseAuthException(code: 'network-request-failed');
      expect(await submit(), AccountDeletionResult.pending);
      service.resetForTest();
      service.setStateForTest(player);
      online = false;
      service.debugDeletionReloadOverride = missing;
      await service.restoreDeletionCheckForTest();
      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Checking account deletion'), findsOneWidget);
      expect(find.text('Delete Account'), findsNothing);
      online = true;
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();
      expect(find.text('Guest player'), findsOneWidget);
      expect(
        find.text('Your account has been permanently deleted.'),
        findsOneWidget,
      );
      expect(requests, 1);
    },
  );

  test(
    'an active account stays signed in, even after a delayed response',
    () async {
      service.debugDeletionReloadOverride = (_) async {};
      expect(await submit(), AccountDeletionResult.pending);
      await expectLater(submit(), throwsStateError);
      await prefs.setInt(marker, DateTime.now().millisecondsSinceEpoch - 65000);
      expect(await service.checkPendingDeletion(), isNull);
      expect(service.state.value.deletionPending, isFalse);
      expect(service.state.value.signedInUid, 'player');
      expect(service.state.value.coinBalance, 95);
      expect(prefs.containsKey(marker), isFalse);
      expect(prefs.containsKey(cache), isTrue);
      expect(requests, 1);
    },
  );

  test(
    'a second account ignores pending checks and late results for the first',
    () async {
      final started = Completer<void>();
      final reply = Completer<void>();
      service.debugDeletionReloadOverride = (_) {
        started.complete();
        return reply.future;
      };
      final first = submit();
      await started.future;
      final second = service.checkPendingDeletion();
      service.setStateForTest(
        const AccountSnapshot(signedInUid: 'other', cachedCoinBalance: 42),
      );
      reply.completeError(FirebaseAuthException(code: 'user-not-found'));
      await Future.wait([first, second]);
      expect(service.state.value.signedInUid, 'other');
      expect(service.state.value.coinBalance, 42);
      expect(service.state.value.deletionPending, isFalse);
      expect(prefs.containsKey(marker), isFalse);
    },
  );

  test('an expired session is never reported as confirmed deletion', () async {
    service.debugDeletionReloadOverride = (_) async =>
        throw FirebaseAuthException(code: 'user-token-expired');
    expect(await submit(), AccountDeletionResult.signedOut);
    expect(service.state.value.isSignedIn, isFalse);
    expect(prefs.containsKey(marker), isFalse);
  });

  test('rejected or canceled verification never starts recovery', () async {
    service.debugDeletionReauthOverride = (_, _) async =>
        throw StateError('Canceled');
    await expectLater(submit(), throwsStateError);
    expect(requests, 0);
    service.debugDeletionReauthOverride = (_, _) async {};
    service.debugRequestDeletionOverride = () async =>
        throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'expired',
        );
    await expectLater(submit(), throwsStateError);
    expect(service.state.value.signedInUid, 'player');
    expect(service.state.value.deletionPending, isFalse);
    expect(prefs.containsKey(marker), isFalse);
  });
}
