import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';

void main() {
  group('profile database identifier validation', () {
    test('accepts generated UUID-shaped and legacy opaque identifiers', () {
      expect(() => validateProfileDatabaseId(
        '550e8400-e29b-41d4-a716-446655440000',
      ), returnsNormally);
      expect(() => validateProfileDatabaseId('profile_01-Shop'), returnsNormally);
    });

    test('rejects empty, traversal and path separator identifiers', () {
      for (final value in [
        '',
        '.',
        '..',
        '../outside',
        r'..\outside',
        'profile/name',
        r'profile\name',
        'profile name',
      ]) {
        expect(
          () => validateProfileDatabaseId(value),
          throwsFormatException,
          reason: 'must reject unsafe profile ID: $value',
        );
      }
    });

    test('rejects identifiers longer than the supported bound', () {
      expect(
        () => validateProfileDatabaseId('a' * 129),
        throwsFormatException,
      );
    });
  });
}
