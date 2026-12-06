import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device-level language preference. It is deliberately independent of the
/// encrypted finance profile so switching profiles never changes the UI locale.
class AppLanguagePreferences {
  AppLanguagePreferences._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String storageKey = 'app_language_code';
  static const List<String> supportedLanguageCodes = ['en', 'gu', 'hi'];
  static final ValueNotifier<Locale> localeNotifier =
      ValueNotifier<Locale>(const Locale('en'));

  static Future<Locale> load() async {
    final code = await _storage.read(key: storageKey);
    final locale = Locale(supportedLanguageCodes.contains(code) ? code! : 'en');
    localeNotifier.value = locale;
    return locale;
  }

  static Future<void> save(String languageCode) async {
    if (!supportedLanguageCodes.contains(languageCode)) {
      throw ArgumentError.value(
          languageCode, 'languageCode', 'Unsupported language');
    }
    await _storage.write(key: storageKey, value: languageCode);
    localeNotifier.value = Locale(languageCode);
  }
}
