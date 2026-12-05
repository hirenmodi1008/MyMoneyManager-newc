import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';

class DateFormatPreferences {
  DateFormatPreferences._();

  static const _storage = FlutterSecureStorage();
  static const storageKey = 'display_date_format';
  static const defaultPattern = 'dd/MM/yyyy';
  static const supportedPatterns = <String>[
    'dd/MM/yyyy',
    'MM/dd/yyyy',
    'yyyy-MM-dd',
  ];

  static Future<String> load() async {
    final saved = await _storage.read(key: storageKey);
    return supportedPatterns.contains(saved) ? saved! : defaultPattern;
  }

  static Future<void> save(String pattern) async {
    if (!supportedPatterns.contains(pattern)) {
      throw ArgumentError.value(pattern, 'pattern', 'Unsupported date format');
    }
    await _storage.write(key: storageKey, value: pattern);
  }

  static String format(DateTime date, String pattern) =>
      DateFormat(pattern).format(date);
}
