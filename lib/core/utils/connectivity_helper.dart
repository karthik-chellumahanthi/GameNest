import 'package:flutter/services.dart';

/// Shared helper to check validated internet availability on Android and in tests.
class ConnectivityHelper {
  ConnectivityHelper._();

  static const MethodChannel _channel = MethodChannel('gamenest/connectivity');

  /// Optional test hook used by unit/widget tests to control connectivity state.
  static Future<bool> Function()? debugHasInternetOverride;

  /// Returns whether the device currently has validated internet connectivity.
  static Future<bool> hasInternet() async {
    final override = debugHasInternetOverride;
    if (override != null) return override();
    try {
      return await _channel.invokeMethod<bool>('hasInternet') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

