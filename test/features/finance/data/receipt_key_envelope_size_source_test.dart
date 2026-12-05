import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('encoded envelope has a strict maximum before decoding', () {
    expect(source, contains('maximumEncodedEnvelopeCharacters = 4096'));
    expect(
        source,
        contains(
            'envelope.isEmpty || envelope.length > maximumEncodedEnvelopeCharacters'));
  });

  test('portable envelope import checks size before base64 and JSON decoding',
      () {
    final start = source.indexOf('Future<void> importPortableKeyEnvelope(');
    final guard =
        source.indexOf('_requireBoundedReceiptKeyEnvelope(envelope)', start);
    final decode = source.indexOf(
        'jsonDecode(utf8.decode(base64Url.decode(envelope)))', start);
    expect(guard, greaterThan(start));
    expect(decode, greaterThan(guard));
  });

  test('recovery envelope import checks size before recovery key decoding', () {
    final start =
        source.indexOf('Future<void> importRecoveryKeyProtectedEnvelope(');
    final guard =
        source.indexOf('_requireBoundedReceiptKeyEnvelope(envelope)', start);
    final decode = source.indexOf('_decodeRecoveryKey(recoveryKey)', start);
    expect(guard, greaterThan(start));
    expect(decode, greaterThan(guard));
  });

  test('portable envelope decrypt checks size before decoding', () {
    final start =
        source.indexOf('Future<List<int>> decryptPortableReceiptKeyEnvelope(');
    final guard =
        source.indexOf('_requireBoundedReceiptKeyEnvelope(envelope)', start);
    final decode = source.indexOf(
        'jsonDecode(utf8.decode(base64Url.decode(envelope)))', start);
    expect(guard, greaterThan(start));
    expect(decode, greaterThan(guard));
  });
}
