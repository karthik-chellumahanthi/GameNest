import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/connectivity_helper.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void configureRewardTests() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ConnectivityHelper.debugHasInternetOverride = () async => true;
    AdService.instance.debugShowRewardedOverride = () async => true;
  });
  tearDown(() {
    ConnectivityHelper.debugHasInternetOverride = null;
    AdService.instance.debugShowRewardedOverride = null;
  });
}
