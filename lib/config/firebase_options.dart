import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Placeholder Firebase configuration for VibeDeck.
///
/// Replace these values using `flutterfire configure`, or paste values from
/// your Firebase Console along with replacing:
/// - `android/app/google-services.json`
/// - `ios/Runner/GoogleService-Info.plist`
class DefaultFirebaseOptions {
  static const String _placeholderPrefix = 'REPLACE_WITH';

  /// Returns `true` only once placeholder strings have been replaced with real
  /// Firebase project credentials for the current mobile platform.
  static bool get isConfigured {
    if (kIsWeb) return false;
    try {
      final options = currentPlatform;
      return !options.apiKey.startsWith(_placeholderPrefix) &&
          !options.appId.contains(_placeholderPrefix) &&
          !options.projectId.startsWith(_placeholderPrefix) &&
          (options.databaseURL != null &&
              !options.databaseURL!.contains('REPLACE-WITH'));
    } on UnsupportedError {
      return false;
    }
  }

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'VibeDeck targets Android and iOS. Add web FirebaseOptions if needed.',
      );
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => throw UnsupportedError(
        'DefaultFirebaseOptions are not configured for $defaultTargetPlatform.',
      ),
    };
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'REPLACE_WITH_ANDROID_API_KEY',
    appId: '1:REPLACE_WITH_PROJECT_NUMBER:android:REPLACE_WITH_APP_ID',
    messagingSenderId: 'REPLACE_WITH_PROJECT_NUMBER',
    projectId: 'REPLACE_WITH_PROJECT_ID',
    databaseURL:
        'https://REPLACE-WITH-YOUR-PROJECT-default-rtdb.firebaseio.com',
    storageBucket: 'REPLACE_WITH_PROJECT_ID.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'REPLACE_WITH_IOS_API_KEY',
    appId: '1:REPLACE_WITH_PROJECT_NUMBER:ios:REPLACE_WITH_APP_ID',
    messagingSenderId: 'REPLACE_WITH_PROJECT_NUMBER',
    projectId: 'REPLACE_WITH_PROJECT_ID',
    databaseURL:
        'https://REPLACE-WITH-YOUR-PROJECT-default-rtdb.firebaseio.com',
    storageBucket: 'REPLACE_WITH_PROJECT_ID.firebasestorage.app',
    iosBundleId: 'com.vibedeck.vibeDeck',
  );
}
