import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device-level appearance preference, independent of finance profiles.
class AppThemePreferences {
  AppThemePreferences._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String storageKey = 'app_theme_mode';
  static const List<String> supportedModes = ['system', 'light', 'dark'];
  static final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  static ThemeMode _parse(String? value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  static Future<ThemeMode> load() async {
    final value = await _storage.read(key: storageKey);
    final mode = _parse(value);
    themeModeNotifier.value = mode;
    return mode;
  }

  static Future<void> save(String value) async {
    if (!supportedModes.contains(value)) {
      throw ArgumentError.value(value, 'value', 'Unsupported theme mode');
    }
    await _storage.write(key: storageKey, value: value);
    themeModeNotifier.value = _parse(value);
  }

  static String valueOf(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
}
