import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/services/ad_service.dart';

void main() {
  testWidgets(
    'showGameplayDialog clears GameplayBannerSpace even with system bottom padding and supports barrier dismissal',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      tester.view.padding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: const GameplayBannerSpace(
              banner: SizedBox(width: 320, height: 100),
            ),
            body: Center(
              child: Builder(
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => showGameplayDialog<void>(
                        context: context,
                        builder: (_) => const AlertDialog(
                          title: Text('Dismissible'),
                        ),
                      ),
                      child: const Text('Open dismissible'),
                    ),
                    TextButton(
                      onPressed: () => showGameplayDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => const AlertDialog(
                          title: Text('Locked'),
                        ),
                      ),
                      child: const Text('Open locked'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final bannerTop = tester.getTopLeft(find.byType(GameplayBannerSpace)).dy;

      // Open dismissible dialog and confirm dim backdrop stays above bannerTop.
      await tester.tap(find.text('Open dismissible'));
      await tester.pumpAndSettle();

      final dimBox = find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == Colors.black54,
      );
      expect(dimBox, findsOneWidget);
      expect(tester.getBottomLeft(dimBox).dy, closeTo(bannerTop, 0.5));
      final ads = AdService.instance;
      addTearDown(() => ads.setBannersEnabled(true));
      ads.setBannersEnabled(false);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(GameplayBannerSpace)).height, 0);
      expect(tester.getBottomLeft(dimBox).dy, 740);
      ads.setBannersEnabled(true);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(dimBox).dy, closeTo(bannerTop, 0.5));

      // Tapping outside AlertDialog on the dimmed area closes dismissible dialog.
      await tester.tapAt(const Offset(12, 12));
      await tester.pumpAndSettle();
      expect(find.text('Dismissible'), findsNothing);

      // Non-dismissible dialog stays open on outside tap and leaves banner clear.
      await tester.tap(find.text('Open locked'));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(dimBox).dy, closeTo(bannerTop, 0.5));
      await tester.tapAt(const Offset(12, 12));
      await tester.pumpAndSettle();
      expect(find.text('Locked'), findsOneWidget);
    },
  );
}

