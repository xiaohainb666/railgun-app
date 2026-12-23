import 'package:flutter/services.dart';

/// Thin wrapper around the app's native SharedPreferences.
///
/// Keeping persistence in the Android layer avoids pulling in a native-assets
/// plugin while still making the two switches and history survive restarts.
class PrefsService {
  static const MethodChannel _channel = MethodChannel('stellar/prefs');

  Future<String> getString(String key, [String fallback = '']) async {
    try {
      final value = await _channel.invokeMethod<String>('getString', {
        'key': key,
        'default': fallback,
      });
      return value ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> setString(String key, String value) async {
    try {
      await _channel.invokeMethod<bool>('setString', {'key': key, 'value': value});
    } catch (_) {
    }
  }

  Future<bool> getBool(String key, {bool fallback = false}) async {
    try {
      final value = await _channel.invokeMethod<bool>('getBool', {
        'key': key,
        'default': fallback,
      });
      return value ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> setBool(String key, bool value) async {
    try {
      await _channel.invokeMethod<bool>('setBool', {'key': key, 'value': value});
    } catch (_) {
    }
  }
}
