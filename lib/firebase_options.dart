import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase settings come from --dart-define values so no project keys are
/// committed. See the README for the full flutter run command, or replace this
/// file with the one `flutterfire configure` generates.
class DefaultFirebaseOptions {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');

  static bool get isConfigured => _apiKey.isNotEmpty && _projectId.isNotEmpty;

  static FirebaseOptions get currentPlatform => FirebaseOptions(
        apiKey: _apiKey,
        appId: kIsWeb ? _webAppId : _androidAppId,
        messagingSenderId: _senderId,
        projectId: _projectId,
        authDomain: '$_projectId.firebaseapp.com',
        storageBucket: '$_projectId.firebasestorage.app',
      );
}
