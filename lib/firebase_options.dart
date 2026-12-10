import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Default [FirebaseOptions] for GameNest on Android.
class DefaultFirebaseOptions {
  static const String webClientId =
      '724545657409-cc1hgjhcqeioih3ci4c55232snsn8f65.apps.googleusercontent.com';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions are not configured for web in GameNest.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are only configured for Android.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBPyZp4yIlrQnfhyMNai2VIjYn94F-ZZT4',
    appId: '1:724545657409:android:1daac5fe31c4b3219c44c0',
    messagingSenderId: '724545657409',
    projectId: 'gamenest-834',
    storageBucket: 'gamenest-834.firebasestorage.app',
  );
}

