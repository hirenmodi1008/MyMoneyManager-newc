import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('master password has a maximum UTF-16 code-unit length', () {
    expect(source,
        contains('void _requireBoundedMasterPassword(String password)'));
    expect(source, contains('password.length > 1024'));
    expect(source, contains('up to 4,096 UTF-8 bytes'));
  });

  test('portable envelope export validates password before PBKDF2', () {
    final start = source.indexOf('Future<String> exportPortableKeyEnvelope(');
    final guard = source.indexOf(
        '_requireBoundedMasterPassword(verifiedMasterPassword)', start);
    final kdf = source.indexOf('pbkdf2.deriveKey(', start);
    expect(guard, greaterThan(start));
    expect(kdf, greaterThan(guard));
  });

  test('portable envelope import validates password before PBKDF2', () {
    final start =
        source.indexOf('Future<List<int>> decryptPortableKeyEnvelope(');
    final guard = source.indexOf(
        '_requireBoundedMasterPassword(verifiedMasterPassword)', start);
    final kdf = source.indexOf('Pbkdf2(', start);
    expect(guard, greaterThan(start));
    expect(kdf, greaterThan(guard));
  });

  test('standalone decrypt validates password before PBKDF2', () {
    final start =
        source.indexOf('Future<List<int>> decryptPortableReceiptKeyEnvelope(');
    final guard =
        source.indexOf('_requireBoundedMasterPassword(masterPassword)', start);
    final kdf = source.indexOf('Pbkdf2(', start);
    expect(guard, greaterThan(start));
    expect(kdf, greaterThan(guard));
  });
}
