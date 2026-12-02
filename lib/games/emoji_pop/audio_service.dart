import 'package:flutter/services.dart';

class AudioService {
  static const audioMethodChannel = MethodChannel(
    'com.gamenest.emoji_pop/audio',
  );

  Future<void> playPopSound() async {
    try {
      await audioMethodChannel.invokeMethod('playPopSound');
    } catch (e) {
      // Gracefully handle if platform-specific code is not available
    }
  }

  Future<void> playDingSound() async {
    try {
      await audioMethodChannel.invokeMethod('playDingSound');
    } catch (e) {
      // Gracefully handle if platform-specific code is not available
    }
  }

  Future<void> playExplosionSound() async {
    try {
      await audioMethodChannel.invokeMethod('playExplosionSound');
    } catch (e) {
      // Gracefully handle if platform-specific code is not available
    }
  }

  void dispose() {
    // Cleanup if needed
  }
}
