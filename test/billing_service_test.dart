import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/models/account_models.dart';
import 'package:game_nest/screens/store_screen.dart';
import 'package:game_nest/services/account_service.dart';
import 'package:game_nest/services/billing_service.dart';
import 'package:game_nest/services/remote_config_service.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserAccountProfile _signedInProfile({int coinBalance = 0}) {
  return UserAccountProfile(
    uid: 'uid_billing_1',
    accountCode: '5182930471',
    email: 'buyer@gamenest.app',
    displayName: 'Karthik',
    authProvider: 'google',
    coinBalance: coinBalance,
    totalCoinsPurchased: coinBalance,
    totalCoinsSpent: 0,
    adFreePass: AdFreePassState.empty,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AccountService.instance.resetForTest();
    BillingService.instance.resetForTest();
  });

  tearDown(() {
    AccountService.instance.resetForTest();
    BillingService.instance.resetForTest();
  });

  testWidgets(
    'StoreScreen renders localized Google Play prices and launches purchase',
    (tester) async {
      AccountService.instance.setStateForTest(
        AccountSnapshot(
          initialized: true,
          signedInUid: 'uid_billing_1',
          authEmail: 'buyer@gamenest.app',
          profile: _signedInProfile(),
        ),
      );

      StoreOffer? launchedOffer;
      String? verifiedProduct;
      String? verifiedToken;

      BillingService.instance.debugIsAvailableOverride = () async => true;
      BillingService.instance.debugQueryProductsOverride = (_) async => [
        ProductDetails(
          id: 'ad_free_monthly',
          title: 'Monthly Pass',
          description: 'Monthly Ad-Free Pass',
          price: '\$1.99',
          rawPrice: 1.99,
          currencyCode: 'USD',
        ),
        ProductDetails(
          id: 'coins_100',
          title: '100 coins',
          description: '100 coins pack',
          price: '\$0.99',
          rawPrice: 0.99,
          currencyCode: 'USD',
        ),
      ];
      BillingService.instance.debugLaunchPurchaseOverride = (offer) async {
        launchedOffer = offer;
        await BillingService.instance.handlePurchaseUpdatesForTest([
          PurchaseDetails(
            purchaseID: 'GPA.1234-5678-9012',
            productID: offer.productId,
            verificationData: PurchaseVerificationData(
              localVerificationData: '{}',
              serverVerificationData: 'play_token_abc',
              source: 'google_play',
            ),
            transactionDate: '1796898510000',
            status: PurchaseStatus.purchased,
          ),
        ]);
        return true;
      };
      AccountService.instance.debugVerifyPlayPurchaseOverride = ({
        required productId,
        required purchaseToken,
        orderId,
      }) async {
        verifiedProduct = productId;
        verifiedToken = purchaseToken;
        return PlayPurchaseVerificationResult(
          purchaseId: 'pur_1',
          productId: productId,
          granted: true,
          balanceAfter: 100,
        );
      };

      await tester.pumpWidget(const MaterialApp(home: StoreScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Checkout is currently unavailable.'), findsNothing);
      expect(find.text('Google Play Billing ready'), findsOneWidget);
      expect(find.text('\$1.99'), findsOneWidget);
      expect(find.text('\$0.99'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('100 coins'), 120);
      await tester.tap(find.text('100 coins'));
      await tester.pumpAndSettle();

      expect(launchedOffer?.productId, 'coins_100');
      expect(verifiedProduct, 'coins_100');
      expect(verifiedToken, 'play_token_abc');
      expect(
        find.text('100 coins activated on your GameNest account!'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Deferred guest Play purchase verifies automatically after signing in and Restore works',
    (tester) async {
      await BillingService.instance.initialize();

      final verifiedCalls = <String>[];
      AccountService.instance.debugVerifyPlayPurchaseOverride = ({
        required productId,
        required purchaseToken,
        orderId,
      }) async {
        verifiedCalls.add('$productId:$purchaseToken');
        return PlayPurchaseVerificationResult(
          purchaseId: 'pur_restore_1',
          productId: productId,
          granted: true,
          restored: true,
        );
      };

      // Purchase arrives before sign-in -> deferred until sign-in
      await BillingService.instance.handlePurchaseUpdatesForTest([
        PurchaseDetails(
          purchaseID: 'GPA.9999',
          productID: 'ad_free_monthly',
          verificationData: PurchaseVerificationData(
            localVerificationData: '{}',
            serverVerificationData: 'tok_deferred',
            source: 'google_play',
          ),
          transactionDate: '1796898510000',
          status: PurchaseStatus.purchased,
        ),
      ]);
      expect(verifiedCalls, isEmpty);
      expect(
        BillingService.instance.state.value.noticeMessage,
        'Sign in or create an account to save your Google Play purchase.',
      );

      // Signing in triggers replay of deferred Play purchase automatically
      AccountService.instance.setStateForTest(
        AccountSnapshot(
          initialized: true,
          signedInUid: 'uid_billing_1',
          authEmail: 'buyer@gamenest.app',
          profile: _signedInProfile(),
        ),
      );
      await tester.pumpAndSettle();
      expect(verifiedCalls, ['ad_free_monthly:tok_deferred']);

      // Explicit Restore Purchases in Store verifies restored stream items
      var restoreTapped = false;
      BillingService.instance.debugRestoreOverride = () async {
        restoreTapped = true;
        await BillingService.instance.handlePurchaseUpdatesForTest([
          PurchaseDetails(
            purchaseID: 'GPA.8888',
            productID: 'ad_free_monthly',
            verificationData: PurchaseVerificationData(
              localVerificationData: '{}',
              serverVerificationData: 'tok_restored',
              source: 'google_play',
            ),
            transactionDate: '1796898510000',
            status: PurchaseStatus.restored,
          ),
        ]);
      };

      await tester.pumpWidget(const MaterialApp(home: StoreScreen()));
      await tester.pumpAndSettle();
      final restoreButton = find.text('Restore Purchases');
      await tester.scrollUntilVisible(restoreButton, 120);
      await tester.tap(restoreButton);
      await tester.pumpAndSettle();

      expect(restoreTapped, isTrue);
      expect(verifiedCalls, [
        'ad_free_monthly:tok_deferred',
        'ad_free_monthly:tok_restored',
      ]);
      expect(
        find.text('Monthly Pass restored to your GameNest account.'),
        findsOneWidget,
      );

      // Canceled flow clears pending cleanly without errors
      await BillingService.instance.handlePurchaseUpdatesForTest([
        PurchaseDetails(
          productID: 'coins_100',
          verificationData: PurchaseVerificationData(
            localVerificationData: '{}',
            serverVerificationData: '',
            source: 'google_play',
          ),
          transactionDate: null,
          status: PurchaseStatus.canceled,
        ),
      ]);
      await tester.pump();
      expect(find.text('Purchase canceled.'), findsOneWidget);
    },
  );

  testWidgets('Maintenance blocks a new checkout and verifies an existing payment', (tester) async {
    final billing = BillingService.instance;
    AccountService.instance.setStateForTest(AccountSnapshot(
      signedInUid: 'uid_billing_1', profile: _signedInProfile(),
    ));
    RemoteConfigService.instance.setStateForTest(const RemoteConfigSnapshot(maintenanceMode: true));
    addTearDown(RemoteConfigService.instance.resetForTest);
    billing.debugLaunchPurchaseOverride = (_) => throw StateError('Unexpected checkout');
    expect(await billing.purchaseOffer(StoreOfferCatalog.byId('coins_100')!), BillingLaunchResult.failed);
    var verified = false;
    AccountService.instance.debugVerifyPlayPurchaseOverride = ({required productId, required purchaseToken, orderId}) async {
      verified = true;
      return PlayPurchaseVerificationResult(productId: productId, purchaseId: 'done', granted: true);
    };
    await billing.handlePurchaseUpdatesForTest([PurchaseDetails(
      productID: 'coins_100', status: PurchaseStatus.purchased,
      purchaseID: 'order', transactionDate: '1',
      verificationData: PurchaseVerificationData(localVerificationData: '{}',
        serverVerificationData: 'existing_payment', source: 'google_play'),
    )]);
    expect(verified, isTrue);
    expect(billing.state.value.purchasePending, isFalse);
  });
}

