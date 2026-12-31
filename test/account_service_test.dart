import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/connectivity_helper.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/models/account_models.dart';
import 'package:game_nest/screens/account_deletion_flow.dart';
import 'package:game_nest/screens/profile_screen.dart';
import 'package:game_nest/screens/store_screen.dart';
import 'package:game_nest/services/account_service.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:game_nest/widgets/auth_dialog.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserAccountProfile _sampleProfile({
  int coinBalance = 25,
  String authProvider = 'password',
  AdFreePassState pass = AdFreePassState.empty,
}) {
  return UserAccountProfile(
    uid: 'uid_test_1',
    accountCode: '4920184732',
    email: 'player@gamenest.app',
    displayName: 'Karthik',
    authProvider: authProvider,
    coinBalance: coinBalance,
    totalCoinsPurchased: 100,
    totalCoinsSpent: 75,
    adFreePass: pass,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ConnectivityHelper.debugHasInternetOverride = () async => true;
    AccountService.instance.resetForTest();
    AdService.instance.resetForTest();
    CoinWallet.instance.resetForTest();
  });

  tearDown(() {
    ConnectivityHelper.debugHasInternetOverride = null;
    AccountService.instance.resetForTest();
    AdService.instance.resetForTest();
    CoinWallet.instance.resetForTest();
  });

  test('lost debit response retries one durable transaction and the next reward uses a fresh ID', () async {
    final service = AccountService.instance;
    service.setStateForTest(AccountSnapshot(signedInUid: 'uid_test_1', profile: _sampleProfile()));
    final ledger = <String>{};
    final ids = <String>[];
    service.debugDebitTransport = (payload) async {
      final id = payload['requestId'] as String;
      ids.add(id);
      final fresh = ledger.add(id);
      if (ids.length == 1) throw StateError('Response lost after commit');
      return {'balanceAfter': 25 - ledger.length * 5, 'deduplicated': !fresh};
    };
    Future<CoinSpendOutcome> spend() => service.spendCoins(gameId: 'chess', reason: 'hint');
    expect((await spend()).succeeded, isFalse);
    expect((await spend()).balanceAfter, 20);
    expect((await spend()).balanceAfter, 15);
    expect(ids[0], ids[1]);
    expect(ids[2], isNot(ids[1]));
  });

  test('switching accounts during a debit preserves the original retry ID', () async {
    final service = AccountService.instance;
    const first = AccountSnapshot(signedInUid: 'a', cachedCoinBalance: 10);
    const second = AccountSnapshot(signedInUid: 'b', cachedCoinBalance: 95);
    service.setStateForTest(first);
    final ids = <String>[];
    service.debugDebitTransport = (payload) async {
      ids.add(payload['requestId'] as String);
      if (ids.length == 1) service.setStateForTest(second);
      return {'balanceAfter': 5, 'deduplicated': ids.length > 1};
    };
    Future<CoinSpendOutcome> spend() =>
        service.spendCoins(gameId: 'chess', reason: 'hint');
    expect((await spend()).status, CoinSpendStatus.notSignedIn);
    expect(service.state.value.coinBalance, 95);
    service.setStateForTest(first);
    expect((await spend()).succeeded, isTrue);
    expect(service.state.value.coinBalance, 5);
    expect(ids.last, ids.first);
  });

  testWidgets('Guests and signed-in players can read the privacy policy offline', (tester) async {
    for (final signedIn in [false, true]) {
      if (signedIn) {
        AccountService.instance.setStateForTest(
          const AccountSnapshot(signedInUid: 'uid_test_1'),
        );
      }
      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('GameNest Privacy Policy'), findsOneWidget);
      expect(find.text('Ad privacy choices'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Email GameNest support'), 400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('karthikch834@gmail.com'), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Purchase history never presents legacy catalogue prices as payments', (tester) async {
    AccountService.instance.setStateForTest(AccountSnapshot(
      signedInUid: 'uid_test_1',
      profile: _sampleProfile(),
      purchasesLoaded: true,
      transactionsLoaded: true,
      purchases: [
        PurchaseRecord.fromMap({
          'productId': 'coins_100',
          'priceInr': 12,
          'status': 'completed',
        }, 'receipt'),
      ],
    ));
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('View amounts paid on Google Play'), 200);
    expect(find.text('100 coins'), findsOneWidget);
    expect(find.text('₹12'), findsNothing);
  });

  testWidgets('Signed-in profile shows loading until account details arrive', (tester) async {
    final accounts = AccountService.instance;
    accounts.setStateForTest(AccountSnapshot(signedInUid: 'uid_test_1'));
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    expect(find.text('Loading account…'), findsOneWidget);
    expect(accounts.accountDetailsPending, isTrue);
    accounts.setStateForTest(AccountSnapshot(signedInUid: 'uid_test_1', profile: _sampleProfile()));
    await tester.pumpAndSettle();
    expect(find.text('Loading account…'), findsNothing);
    expect(accounts.accountDetailsPending, isFalse);
  });

  test('Missing profile keeps checkout gated until a successful retry', () async {
    final accounts = AccountService.instance;
    accounts.setStateForTest(AccountSnapshot(signedInUid: 'uid_test_1'));
    expect(await accounts.loadAccountDetails(), isFalse);
    expect(accounts.accountSetupFailed, isTrue);
    expect(accounts.state.value.signedInUid, 'uid_test_1');
    accounts.setStateForTest(AccountSnapshot(signedInUid: 'uid_test_1', profile: _sampleProfile()));
    expect(await accounts.loadAccountDetails(), isTrue);
    expect(accounts.accountDetailsPending, isFalse);
    expect(accounts.state.value.lastError, isNull);
  });

  test('AdFreePassState handles current, future, expired, and excluded games', () {
    final futureExpiry = DateTime.now().add(const Duration(days: 10));
    final pastExpiry = DateTime.now().subtract(const Duration(minutes: 5));

    final activePass = AdFreePassState(
      isActive: true,
      passType: 'monthly',
      productId: 'ad_free_monthly',
      status: 'active',
      expiresAt: futureExpiry,
      autoRenewing: true,
      includeFutureGames: true,
      coveredGameIds: const ['chess', 'sudoku'],
      excludedGameIds: const [],
    );

    expect(activePass.coversGame('chess'), isTrue);
    expect(activePass.coversGame('brand_new_future_game'), isTrue);
    expect(
      activePass.coversGame(
        'chess',
        policy: const PassPolicy(
          includeCurrentAndFutureByDefault: true,
          excludedGameIds: ['chess'],
        ),
      ),
      isTrue,
    );
    expect(
      activePass.coversGame(
        'future_game',
        policy: const PassPolicy(
          includeCurrentAndFutureByDefault: true,
          excludedGameIds: ['future_game'],
        ),
      ),
      isFalse,
    );
    expect(
      activePass.coversGame(
        'sudoku',
        policy: const PassPolicy(
          includeCurrentAndFutureByDefault: true,
          excludedGameIds: ['chess'],
        ),
      ),
      isTrue,
    );

    final gracePass = AdFreePassState(
      isActive: true,
      passType: 'monthly',
      productId: 'ad_free_monthly',
      status: 'grace_period',
      expiresAt: futureExpiry,
      autoRenewing: true,
      includeFutureGames: true,
      coveredGameIds: const ['chess'],
      excludedGameIds: const [],
    );
    expect(gracePass.isActiveNow(), isTrue);
    expect(gracePass.coversGame('chess'), isTrue);

    final expiredPass = AdFreePassState(
      isActive: true,
      passType: 'monthly',
      productId: 'ad_free_monthly',
      status: 'active',
      expiresAt: pastExpiry,
      autoRenewing: true,
      includeFutureGames: true,
      coveredGameIds: const ['chess'],
      excludedGameIds: const [],
    );
    expect(expiredPass.isActiveNow(), isFalse);
    expect(expiredPass.coversGame('chess'), isFalse);
  });

  testWidgets('GameplayBannerSpace collapses when Ad-Free Pass covers game', (
    tester,
  ) async {
    AdService.instance.debugBannerBuilder = (_) =>
        const SizedBox(key: Key('fake_banner'), width: 320, height: 90);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          bottomNavigationBar: GameplayBannerSpace(gameId: 'chess'),
          body: SizedBox.expand(),
        ),
      ),
    );

    expect(find.byKey(const Key('fake_banner')), findsOneWidget);
    final separator = find.descendant(
      of: find.byType(GameplayBannerSpace),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! DecoratedBox) return false;
        final decoration = widget.decoration;
        if (decoration is! BoxDecoration) return false;
        final border = decoration.border;
        return border is Border && border.top.style == BorderStyle.solid;
      }),
    );
    expect(separator, findsOneWidget);
    expect(tester.getSize(find.byType(GameplayBannerSpace)).height, greaterThan(0));

    AccountService.instance.setStateForTest(
      AccountSnapshot(
        initialized: true,
        signedInUid: 'uid_1',
        profile: _sampleProfile(
          pass: AdFreePassState(
            isActive: true,
            passType: 'monthly',
            productId: 'ad_free_monthly',
            status: 'active',
            expiresAt: DateTime.now().add(const Duration(days: 7)),
            autoRenewing: true,
            includeFutureGames: true,
            coveredGameIds: const ['chess'],
            excludedGameIds: const [],
          ),
        ),
        effectivePass: AdFreePassState(
          isActive: true,
          passType: 'monthly',
          productId: 'ad_free_monthly',
          status: 'active',
          expiresAt: DateTime.now().add(const Duration(days: 7)),
          autoRenewing: true,
          includeFutureGames: true,
          coveredGameIds: const ['chess'],
          excludedGameIds: const [],
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('fake_banner')), findsNothing);
    expect(tester.getSize(find.byType(GameplayBannerSpace)).height, 0);
    expect(separator, findsNothing);

    // A new exclusion cannot revoke games covered when the pass was bought.
    AccountService.instance.setStateForTest(
      AccountService.instance.state.value.copyWith(
        passPolicy: const PassPolicy(
          includeCurrentAndFutureByDefault: true,
          excludedGameIds: ['chess'],
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('fake_banner')), findsNothing);
    expect(separator, findsNothing);
    AccountService.instance.setStateForTest(const AccountSnapshot());
    await tester.pump();
    expect(find.byKey(const Key('fake_banner')), findsOneWidget);
    expect(separator, findsOneWidget);
  });

  test('overlapping grants expire independently after an offline cache round trip', () {
    final now = DateTime.utc(2026, 1, 1);
    final expiry = now.add(const Duration(hours: 2));
    final merged = AdFreePassState.fromMap({
      'isActive': true,
      'passType': 'lifetime',
      'coveredGameIds': ['chess', 'snake'],
      'activeGrants': [
        {
          'isActive': true,
          'passType': 'lifetime',
          'coveredGameIds': ['chess'],
          'includeFutureGames': false,
        },
        {
          'isActive': true,
          'passType': 'monthly',
          'coveredGameIds': ['snake'],
          'includeFutureGames': false,
          'expiresAt': expiry,
        },
      ],
    });
    final cached = AdFreePassState.fromMap(merged.toJson());
    expect(cached.currentGrants(now), hasLength(2));
    expect(cached.nextExpiry(now)?.isAtSameMomentAs(expiry), isTrue);
    expect(cached.coversGame('snake', now: now), isTrue);
    expect(cached.coversGame('snake', now: expiry), isFalse);
    expect(cached.coversGame('chess', now: expiry), isTrue);
    expect(cached.nextExpiry(expiry), isNull);
  });

  test('account deletion requires explicit server confirmation', () async {
    final service = AccountService.instance;
    service.setStateForTest(const AccountSnapshot(signedInUid: 'a'));
    service.debugDeletionReauthOverride = (_, _) async {};
    Future<void> submit() =>
        service.requestAccountDeletion(expectedUid: 'a', password: 'test');
    for (final code in ['unauthenticated', 'not-found']) {
      service.debugRequestDeletionOverride = () async =>
          throw FirebaseFunctionsException(code: code, message: 'Rejected');
      await expectLater(
        submit(),
        code == 'unauthenticated'
            ? throwsStateError
            : throwsA(isA<FirebaseFunctionsException>()),
      );
      expect(service.state.value.signedInUid, 'a');
      expect(service.state.value.busy, isFalse);
    }
    service.debugRequestDeletionOverride = () async => {'deleted': false};
    await expectLater(submit(), throwsStateError);
    expect(service.state.value.signedInUid, 'a');
  });

  test('an absent password, account change or closed screen cancels deletion', () async {
    final service = AccountService.instance;
    const account = AccountSnapshot(signedInUid: 'a');
    service.setStateForTest(account);
    var calls = 0;
    service.debugRequestDeletionOverride = () async {
      calls++;
      return {'deleted': true};
    };
    service.debugDeletionReauthOverride = (_, _) async {
      service.setStateForTest(const AccountSnapshot(signedInUid: 'b'));
    };
    await expectLater(service.requestAccountDeletion(expectedUid: 'a'), throwsStateError);
    expect(service.state.value.signedInUid, 'a');
    await expectLater(service.requestAccountDeletion(expectedUid: 'a', password: 'x'), throwsStateError);
    expect(service.state.value.signedInUid, 'b');
    await expectLater(service.requestAccountDeletion(expectedUid: 'a', password: 'x'), throwsStateError);
    service.setStateForTest(account);
    var visible = true;
    service.debugDeletionReauthOverride = (_, _) async => visible = false;
    await expectLater(service.requestAccountDeletion(
      expectedUid: 'a', password: 'x', stillConfirmed: () => visible,
    ), throwsStateError);
    expect(calls, 0);
    expect(service.state.value.busy, isFalse);
  });

  testWidgets('Google deletion stops on cancellation and accepts a verified retry', (tester) async {
    final service = AccountService.instance;
    final account = AccountSnapshot(
      initialized: true,
      signedInUid: 'uid_test_1',
      profile: _sampleProfile(authProvider: 'google'),
    );
    service.setStateForTest(account);
    var verified = false;
    var deleted = false;
    service.debugDeletionReauthOverride = (uid, password) async {
      expect(uid, account.signedInUid);
      expect(password, isNull);
      if (!verified) throw StateError('Verification canceled.');
    };
    service.debugRequestDeletionOverride = () async {
      deleted = true;
      return {'deleted': true};
    };
    await tester.pumpWidget(MaterialApp(home: Builder(
      builder: (context) => Scaffold(body: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<AccountDeletionResult>(
          builder: (_) => DeletionPermanentNoticeStepScreen(account: account),
        )),
        child: const Text('Open'),
      )),
    )));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    final button = find.text('Verify with Google and delete');
    await tester.scrollUntilVisible(button, 120);
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
    expect(find.text('Verification canceled.'), findsOneWidget);
    verified = true;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
    expect(service.state.value.isSignedIn, isFalse);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('Store guest tap opens auth gate with Google, Email, and Forgot Password', (
    tester,
  ) async {
    String? resetEmailSent;
    AccountService.instance.debugSendPasswordResetOverride = (email) async {
      resetEmailSent = email;
    };

    await tester.pumpWidget(const MaterialApp(home: StoreScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Monthly Pass'));
    await tester.pumpAndSettle();

    expect(find.text('Account required to purchase'), findsOneWidget);
    await tester.tap(find.text('Create Account / Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    final forgotBtn = find.text('Forgot password?');
    await tester.ensureVisible(forgotBtn);
    await tester.tap(forgotBtn);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'user@example.com');
    await tester.tap(find.text('Send Reset Email'));
    await tester.pumpAndSettle();

    expect(resetEmailSent, 'user@example.com');
    expect(
      find.textContaining('Password reset email sent to user@example.com'),
      findsOneWidget,
    );
  });

  testWidgets('Signed-in online coin spend logs gameId/reason; offline refuses spend', (
    tester,
  ) async {
    var currentBalance = 25;
    String? spentGameId;
    String? spentReason;

    void setSignedInProfile(int coins) {
      final profile = _sampleProfile(coinBalance: coins);
      AccountService.instance.setStateForTest(
        AccountSnapshot(
          initialized: true,
          signedInUid: profile.uid,
          authEmail: profile.email,
          profile: profile,
        ),
      );
    }

    setSignedInProfile(currentBalance);
    AccountService.instance.debugSpendCoinsOverride = ({
      required amount,
      required gameId,
      required reason,
    }) async {
      spentGameId = gameId;
      spentReason = reason;
      if (!await ConnectivityHelper.hasInternet()) {
        return const CoinSpendOutcome(
          status: CoinSpendStatus.offline,
          message: 'Connect to the internet to spend coins.',
        );
      }
      currentBalance -= amount;
      setSignedInProfile(currentBalance);
      return CoinSpendOutcome(
        status: CoinSpendStatus.success,
        balanceAfter: currentBalance,
      );
    };

    var grants = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await DialogHelper.showRewardPrompt(
                context,
                gameId: 'chess',
                reason: 'hint',
              )) {
                grants++;
              }
            },
            child: const Text('Hint'),
          ),
        ),
      ),
    );

    // Offline attempt is blocked before spending coins and does not navigate to Store.
    ConnectivityHelper.debugHasInternetOverride = () async => false;
    await tester.tap(find.text('Hint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spend 5 coins ('));
    await tester.pumpAndSettle();
    expect(find.text('Internet connection needed'), findsOneWidget);
    expect(find.text('GameNest Store'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(grants, 0);
    expect(CoinWallet.instance.balance.value, 25);

    // Online attempt debits immediately and records gameId + reason.
    ConnectivityHelper.debugHasInternetOverride = () async => true;
    await tester.tap(find.text('Hint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spend 5 coins ('));
    await tester.pumpAndSettle();

    expect(grants, 1);
    expect(spentGameId, 'chess');
    expect(spentReason, 'hint');
    expect(CoinWallet.instance.balance.value, 20);
  });

  testWidgets(
    'ProfileScreen shows 10-digit ID and executes 3-step immediate delete flow',
    (tester) async {
      AccountService.instance.setStateForTest(
        AccountSnapshot(
          initialized: true,
          signedInUid: 'uid_test_1',
          authEmail: 'player@gamenest.app',
          profile: _sampleProfile(),
        ),
      );

      var accountDeleted = false;
      AccountService.instance.debugDeletionReauthOverride = (uid, password) async {
        expect(uid, 'uid_test_1');
        if (password != 'correct password') throw StateError('Incorrect password.');
      };
      AccountService.instance.debugRequestDeletionOverride = () async {
        accountDeleted = true;
        return {'deleted': true};
      };

      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('ID: 4920184732'), findsOneWidget);

      final deleteButton = find.widgetWithText(OutlinedButton, 'Delete Account');
      await tester.scrollUntilVisible(deleteButton, 150);
      await tester.ensureVisible(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      // Step 1 confirmation screen
      expect(find.text('Delete Account (1 of 3)'), findsOneWidget);
      await tester.tap(find.text('Continue to Delete'));
      await tester.pumpAndSettle();

      // Step 2 requires typing `delete`
      expect(find.text('Verify Deletion (2 of 3)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nope');
      await tester.tap(find.text('Confirm and Continue'));
      await tester.pumpAndSettle();
      expect(
        find.text('Type the word "delete" exactly to continue.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'delete');
      await tester.tap(find.text('Confirm and Continue'));
      await tester.pumpAndSettle();

      // Step 3 warns of immediate permanent deletion with no 48-hour recovery notice
      expect(find.text('Final Notice (3 of 3)'), findsOneWidget);
      expect(find.text('What happens to your records'), findsOneWidget);
      expect(find.textContaining('prevent duplicate claims'), findsOneWidget);
      expect(find.textContaining('48'), findsNothing);
      final confirmDeleteBtn = find.text('Delete Account Permanently');
      final password = find.widgetWithText(TextField, 'Current password');
      final list = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(password, 120, scrollable: list);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(password).obscureText, isTrue);
      await tester.enterText(password, 'wrong');
      await tester.scrollUntilVisible(confirmDeleteBtn, 120, scrollable: list);
      await tester.pumpAndSettle();
      await tester.ensureVisible(confirmDeleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(confirmDeleteBtn);
      await tester.pumpAndSettle();
      expect(accountDeleted, isFalse);
      expect(find.text('Incorrect password.'), findsOneWidget);
      expect(tester.widget<TextField>(password).controller!.text, isEmpty);
      await tester.enterText(password, 'correct password');
      await tester.ensureVisible(confirmDeleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(confirmDeleteBtn);
      await tester.pumpAndSettle();

      expect(accountDeleted, isTrue);
      expect(AccountService.instance.state.value.isSignedIn, isFalse);
      expect(find.text('Guest player'), findsOneWidget);
      expect(
        find.text('Your account has been permanently deleted.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ProfileScreen lazily loads history page 1 and supports Load More + Retry',
    (tester) async {
      AccountService.instance.setStateForTest(
        AccountSnapshot(
          initialized: true,
          signedInUid: 'uid_history_1',
          authEmail: 'player@gamenest.app',
          profile: _sampleProfile(),
        ),
      );

      final purchaseCalls = <bool>[];
      final txCalls = <bool>[];
      var shouldFailInitialPurchases = true;

      List<PurchaseRecord> makePurchases(int start, int count, String tag) =>
          List.generate(
            count,
            (i) => PurchaseRecord(
              purchaseId: 'p_${start + i}',
              productId: '$tag #${start + i}',
              purchaseType: 'coins',
              status: 'completed',
              coveredGameIds: const [],
            ),
          );

      List<CoinTransactionRecord> makeTxs(int start, int count) => List.generate(
        count,
        (i) => CoinTransactionRecord(
          txId: 'tx_${start + i}',
          type: 'spend',
          amount: -5,
          balanceBefore: 100 - (start + i) * 5,
          balanceAfter: 95 - (start + i) * 5,
          gameId: 'chess',
          reason: 'hint #${start + i}',
        ),
      );

      AccountService.instance.debugLoadPurchasesOverride = ({
        required loadMore,
      }) async {
        purchaseCalls.add(loadMore);
        if (!loadMore && shouldFailInitialPurchases) {
          shouldFailInitialPurchases = false;
          throw StateError('Network unavailable');
        }
        if (!loadMore) {
          AccountService.instance.setStateForTest(
            AccountService.instance.state.value.copyWith(
              purchases: makePurchases(1, 10, 'coins_pack'),
              purchasesLoaded: true,
              purchasesLoading: false,
              hasMorePurchases: true,
              clearPurchasesError: true,
            ),
          );
        } else {
          AccountService.instance.setStateForTest(
            AccountService.instance.state.value.copyWith(
              purchases: [
                ...AccountService.instance.state.value.purchases,
                ...makePurchases(11, 2, 'ad_free_pass'),
              ],
              purchasesLoaded: true,
              purchasesLoading: false,
              hasMorePurchases: false,
              clearPurchasesError: true,
            ),
          );
        }
      };

      AccountService.instance.debugLoadTransactionsOverride = ({
        required loadMore,
      }) async {
        txCalls.add(loadMore);
        if (!loadMore) {
          AccountService.instance.setStateForTest(
            AccountService.instance.state.value.copyWith(
              transactions: makeTxs(1, 12),
              transactionsLoaded: true,
              transactionsLoading: false,
              hasMoreTransactions: true,
              clearTransactionsError: true,
            ),
          );
        } else {
          AccountService.instance.setStateForTest(
            AccountService.instance.state.value.copyWith(
              transactions: [
                ...AccountService.instance.state.value.transactions,
                ...makeTxs(13, 1),
              ],
              transactionsLoaded: true,
              transactionsLoading: false,
              hasMoreTransactions: false,
              clearTransactionsError: true,
            ),
          );
        }
      };

      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();

      Future<void> reveal(Finder finder) async {
        await tester.scrollUntilVisible(finder, 150);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
      }

      // Initial mount triggers lazy page-1 fetches once for each section.
      expect(purchaseCalls, [false]);
      expect(txCalls, [false]);

      // Purchase section shows error + Retry button on first failure; Retry loads page 1.
      final retryBtn = find.text('Retry');
      await reveal(retryBtn);
      expect(find.text('Network unavailable'), findsOneWidget);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      expect(purchaseCalls, [false, false]);
      expect(find.text('coins_pack #1'), findsOneWidget);
      expect(find.text('coins_pack #10'), findsOneWidget);
      expect(find.text('ad_free_pass #11'), findsNothing);

      // Tapping Load more purchases loads remaining purchases and hides the button.
      final loadMorePurchasesBtn = find.text('Load more purchases');
      await reveal(loadMorePurchasesBtn);
      await tester.tap(loadMorePurchasesBtn);
      await tester.pumpAndSettle();

      expect(purchaseCalls, [false, false, true]);
      await reveal(find.text('ad_free_pass #12'));
      expect(find.text('ad_free_pass #11'), findsOneWidget);
      expect(find.text('ad_free_pass #12'), findsOneWidget);
      expect(find.text('Load more purchases'), findsNothing);

      // Activity section initially displays 1..12, and Load more activity loads #13.
      await reveal(find.text('chess • hint #12'));
      expect(find.text('chess • hint #13'), findsNothing);
      final loadMoreTxBtn = find.text('Load more activity');
      await reveal(loadMoreTxBtn);
      await tester.tap(loadMoreTxBtn);
      await tester.pumpAndSettle();

      expect(txCalls, [false, true]);
      await reveal(find.text('chess • hint #13'));
      expect(find.text('chess • hint #13'), findsOneWidget);
      expect(find.text('Load more activity'), findsNothing);
    },
  );

  test('GoogleSignIn cancellation helper and friendlyErrorMessage handle edge cases', () {
    expect(
      AccountService.isUserCanceledGoogleSignIn(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'activity is cancelled by the user.',
        ),
      ),
      isTrue,
    );
    expect(
      AccountService.isUserCanceledGoogleSignIn(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[28444] Developer console is not set up correctly.',
        ),
      ),
      isFalse,
    );

    expect(
      AccountService.friendlyErrorMessage(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'No credential available: empty',
        ),
      ),
      contains('No Google account could be used on this device'),
    );
    expect(
      AccountService.friendlyErrorMessage(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.providerConfigurationError,
          description: '   ',
        ),
      ),
      contains('unavailable for this build configuration'),
    );
  });

  testWidgets('Account form stays usable on a narrow phone with the keyboard open', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.4)),
        child: child!,
      ),
      home: Builder(builder: (context) => TextButton(
        onPressed: () => showAuthDialog(context),
        child: const Text('Open account'),
      )),
    ));
    await tester.tap(find.text('Open account'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Create Account');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Please enter a valid email address.'), findsOneWidget);
  });

  testWidgets('AuthDialog informs user when Google Sign-In cancels or throws', (
    tester,
  ) async {
    AccountService.instance.debugSignInWithGoogleOverride =
        () async => GoogleSignInOutcome.canceled;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAuthDialog(context),
            child: const Text('Open Auth'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Auth'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Google sign-in did not complete'),
      findsOneWidget,
    );

    AccountService.instance.debugSignInWithGoogleOverride = () async =>
        throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'No credential available: caller not verified',
        );
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No Google account could be used on this device'),
      findsOneWidget,
    );

    AccountService.instance.debugSignInWithGoogleOverride = () async =>
        throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[16] Account reauth failed.',
        );
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google couldn’t verify this account'), findsOneWidget);
    expect(find.textContaining('[16]'), findsNothing);
  });
}

