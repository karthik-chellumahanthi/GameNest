import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/connectivity_helper.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/models/account_models.dart';
import 'package:game_nest/screens/profile_screen.dart';
import 'package:game_nest/screens/store_screen.dart';
import 'package:game_nest/services/account_service.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserAccountProfile _sampleProfile({
  int coinBalance = 25,
  AdFreePassState pass = AdFreePassState.empty,
  AccountDeletionState deletion = AccountDeletionState.none,
}) {
  return UserAccountProfile(
    uid: 'uid_test_1',
    accountCode: '4920184732',
    email: 'player@gamenest.app',
    displayName: 'Karthik',
    authProvider: 'password',
    coinBalance: coinBalance,
    totalCoinsPurchased: 100,
    totalCoinsSpent: 75,
    adFreePass: pass,
    deletion: deletion,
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

    // Developer excluding 'chess' in appConfig/passPolicy restores its banner.
    AccountService.instance.setStateForTest(
      AccountService.instance.state.value.copyWith(
        passPolicy: const PassPolicy(
          includeCurrentAndFutureByDefault: true,
          excludedGameIds: ['chess'],
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('fake_banner')), findsOneWidget);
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
    'ProfileScreen shows 10-digit ID and executes 3-step delete + 48h recover flow',
    (tester) async {
      AccountService.instance.setStateForTest(
        AccountSnapshot(
          initialized: true,
          signedInUid: 'uid_test_1',
          authEmail: 'player@gamenest.app',
          profile: _sampleProfile(),
        ),
      );

      var deletionRequested = false;
      var accountRecovered = false;
      AccountService.instance.debugRequestDeletionOverride = () async {
        deletionRequested = true;
        final pending = AccountDeletionState(
          status: DeletionStatus.pending,
          requestedAt: DateTime.now(),
          scheduledPurgeAt: DateTime.now().add(const Duration(hours: 48)),
        );
        AccountService.instance.setStateForTest(
          AccountService.instance.state.value.copyWith(
            profile: _sampleProfile(deletion: pending),
          ),
        );
        return pending;
      };
      AccountService.instance.debugRecoverAccountOverride = () async {
        accountRecovered = true;
        AccountService.instance.setStateForTest(
          AccountService.instance.state.value.copyWith(
            profile: _sampleProfile(deletion: AccountDeletionState.none),
          ),
        );
      };

      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('ID: 4920184732'), findsOneWidget);

      final deleteButton = find.widgetWithText(OutlinedButton, 'Delete Account');
      await tester.scrollUntilVisible(deleteButton, 150);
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

      // Step 3 shows permanent loss & 48h recovery notice
      expect(find.text('Final Notice (3 of 3)'), findsOneWidget);
      expect(find.text('48-Hour Recovery Period'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Confirm Deletion (Start 48-Hour Cooldown)'),
        120,
      );
      await tester.tap(find.text('Confirm Deletion (Start 48-Hour Cooldown)'));
      await tester.pumpAndSettle();

      expect(deletionRequested, isTrue);
      expect(find.text('Account Deletion Cooldown Active'), findsOneWidget);
      expect(find.textContaining('Time left to recover:'), findsOneWidget);

      // Recover account confirmation dialog cancels deletion
      await tester.tap(find.text('Recover Account'));
      await tester.pumpAndSettle();
      expect(find.text('Recover account?'), findsOneWidget);
      await tester.tap(find.text('Confirm Recovery'));
      await tester.pumpAndSettle();

      expect(accountRecovered, isTrue);
      expect(find.text('Account Deletion Cooldown Active'), findsNothing);
    },
  );
}

