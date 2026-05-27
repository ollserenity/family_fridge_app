import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return linux;
      default:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDaEuNuG77KM2qSTgHq7YLElaJMKKQK2Zw',
    appId: '1:857520942227:web:646a2bd29a3872cdc8f166',
    messagingSenderId: '857520942227',
    projectId: 'family-fridge-d9662',
    authDomain: 'family-fridge-d9662.firebaseapp.com',
    storageBucket: 'family-fridge-d9662.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDaEuNuG77KM2qSTgHq7YLElaJMKKQK2Zw',
    appId: '1:857520942227:android:646a2bd29a3872cdc8f166',
    messagingSenderId: '857520942227',
    projectId: 'family-fridge-d9662',
    storageBucket: 'family-fridge-d9662.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDaEuNuG77KM2qSTgHq7YLElaJMKKQK2Zw',
    appId: '1:857520942227:ios:646a2bd29a3872cdc8f166',
    messagingSenderId: '857520942227',
    projectId: 'family-fridge-d9662',
    storageBucket: 'family-fridge-d9662.firebasestorage.app',
    iosBundleId: 'com.example.familyfridge',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyDaEuNuG77KM2qSTgHq7YLElaJMKKQK2Zw',
    appId: '1:857520942227:ios:646a2bd29a3872cdc8f166',
    messagingSenderId: '857520942227',
    projectId: 'family-fridge-d9662',
    storageBucket: 'family-fridge-d9662.firebasestorage.app',
    iosBundleId: 'com.example.familyfridge',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDaEuNuG77KM2qSTgHq7YLElaJMKKQK2Zw',
    appId: '1:857520942227:web:646a2bd29a3872cdc8f166',
    messagingSenderId: '857520942227',
    projectId: 'family-fridge-d9662',
    authDomain: 'family-fridge-d9662.firebaseapp.com',
    storageBucket: 'family-fridge-d9662.firebasestorage.app',
  );

  static const FirebaseOptions linux = FirebaseOptions(
    apiKey: 'AIzaSyDaEuNuG77KM2qSTgHq7YLElaJMKKQK2Zw',
    appId: '1:857520942227:web:646a2bd29a3872cdc8f166',
    messagingSenderId: '857520942227',
    projectId: 'family-fridge-d9662',
    authDomain: 'family-fridge-d9662.firebaseapp.com',
    storageBucket: 'family-fridge-d9662.firebasestorage.app',
  );
}
