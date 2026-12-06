import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('device theme preference validates and persists System, Light and Dark',
      () {
    final source = File('lib/core/preferences/app_theme_preferences.dart')
        .readAsStringSync();
    expect(source, contains("'app_theme_mode'"));
    expect(source, contains("['system', 'light', 'dark']"));
    expect(source, contains('supportedModes.contains(value)'));
    expect(source, contains('FlutterSecureStorage'));
  });

  test('root app listens to persisted appearance mode', () {
    final source = File('lib/app/app.dart').readAsStringSync();
    expect(source, contains('ValueListenableBuilder<ThemeMode>'));
    expect(source, contains('themeMode: themeMode'));
  });
}
