import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/services/ad_privacy.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class _Ad extends Fake implements RewardedAd {
  int disposals = 0;

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

class _Info extends Fake implements ConsentInformation {
  bool online = true;
  bool allowed = false;
  int requests = 0;

  @override
  void requestConsentInfoUpdate(
    ConsentRequestParameters params,
    void Function() success,
    void Function(FormError) failure,
  ) {
    requests++;
    if (online) {
      success();
    } else {
      failure(FormError(errorCode: 2, message: 'Offline'));
    }
  }

  @override
  Future<bool> canRequestAds() async => allowed;

  @override
  Future<PrivacyOptionsRequirementStatus>
  getPrivacyOptionsRequirementStatus() async =>
      PrivacyOptionsRequirementStatus.required;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Expired ads are disposed and a claimed ad is never refreshed', (
    t,
  ) async {
    var refreshes = 0;
    final cache = RewardedAdCache(() => refreshes++);
    final ad = _Ad();
    cache.put(ad);
    await t.pump(const Duration(minutes: 54));
    expect(cache.current, same(ad));
    await t.pump(const Duration(minutes: 1));
    expect(cache.current, isNull);
    expect(ad.disposals, 1);
    expect(refreshes, 1);

    final fresh = _Ad();
    cache.put(fresh);
    expect(cache.take(), same(fresh));
    expect(cache.take(), isNull);
    await t.pump(const Duration(hours: 1));
    expect(fresh.disposals, 0);
    expect(refreshes, 1);
  });

  testWidgets(
    'An old ad cannot be shown after sleep even before the timer fires',
    (t) async {
      var now = DateTime.utc(2026);
      final cache = RewardedAdCache(() {}, now: () => now);
      final ad = _Ad();
      cache.put(ad);
      now = now.add(const Duration(hours: 2));
      expect(cache.take(), isNull);
      expect(ad.disposals, 1);
    },
  );

  testWidgets('UMP authorizes ad requests and choices can revoke permission', (
    t,
  ) async {
    final original = ConsentInformation.instance;
    final info = _Info()..online = false;
    ConsentInformation.instance = info;
    const channel = MethodChannel('plugins.flutter.io/google_mobile_ads/ump');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final forms = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      forms.add(call.method);
      return null;
    });
    addTearDown(() {
      ConsentInformation.instance = original;
      messenger.setMockMethodCallHandler(channel, null);
    });
    final privacy = AdPrivacy();
    expect(await privacy.ensureReady(), isFalse);
    expect(forms, isEmpty);
    info.online = true;
    info.allowed = true;
    final results = await Future.wait([
      privacy.ensureReady(),
      privacy.ensureReady(),
    ]);
    expect(results, [true, true]);
    expect(await privacy.ensureReady(), isTrue);
    expect(info.requests, 2);
    expect(privacy.optionsRequired.value, isTrue);
    info.allowed = false;
    expect(await privacy.showOptions(), isTrue);
    expect(forms, [
      'UserMessagingPlatform#loadAndShowConsentFormIfRequired',
      'UserMessagingPlatform#showPrivacyOptionsForm',
    ]);
    info.online = false;
    expect(await privacy.ensureReady(), isFalse);
    info.allowed = true;
    expect(await privacy.ensureReady(), isTrue);
  });
}
