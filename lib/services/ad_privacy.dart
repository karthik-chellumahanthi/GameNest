import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// One consent update per launch, shared by banner and rewarded requests.
/// UMP decides whether this device needs a form. No region is forced.
class AdPrivacy {
  final optionsRequired = ValueNotifier(false);
  bool _allowed = false;
  Future<bool>? _pending;

  Future<bool> ensureReady() {
    if (_allowed) return Future.value(true);
    return _pending ??= _gather().whenComplete(() => _pending = null);
  }

  Future<bool> _gather() async {
    final updated = Completer<bool>();
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () => updated.complete(true),
        (_) => updated.complete(false),
      );
      if (await updated.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => false,
      )) {
        await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
      }
    } catch (_) {
      // Only UMP can authorize use of consent from a previous session.
    }
    return _readStatus();
  }

  Future<bool> _readStatus() async {
    final info = ConsentInformation.instance;
    try {
      optionsRequired.value =
          await info.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
      _allowed = await info.canRequestAds();
    } catch (_) {
      _allowed = false;
    }
    return _allowed;
  }

  Future<bool> showOptions() async {
    _allowed = false;
    var success = false;
    try {
      await ConsentForm.showPrivacyOptionsForm((error) {
        success = error == null;
      });
    } catch (_) {
      success = false;
    }
    await _readStatus();
    return success;
  }
}
