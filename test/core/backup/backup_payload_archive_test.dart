import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_payload_archive.dart';

void main() {
  late BackupPayloadArchive archive;

  setUp(() => archive = BackupPayloadArchive());

  test('round trips database and receipt entries', () {
    final entries = <String, List<int>>{
      'profile.db': [1, 2, 3, 4],
      'receipts/receipt-a.enc': [9, 8, 7],
      'keys/receipt-key.envelope': [5, 6],
    };
    final encoded = archive.encode(entries);
    final decoded = archive.decode(encoded);
    expect(decoded.keys.toSet(), entries.keys.toSet());
    for (final name in entries.keys) {
      expect(decoded[name], entries[name]);
    }
  });

  test('rejects path traversal and absolute paths', () {
    expect(
        () => archive.encode({
              '../escape': [1]
            }),
        throwsArgumentError);
    expect(
        () => archive.encode({
              '/absolute': [1]
            }),
        throwsArgumentError);
    expect(
        () => archive.encode({
              'a/../../b': [1]
            }),
        throwsArgumentError);
    expect(
        () => archive.encode({
              'a\\b': [1]
            }),
        throwsArgumentError);
  });

  test('rejects malformed and truncated archive data', () {
    expect(() => archive.decode([1, 2, 3]), throwsFormatException);
    final valid = archive.encode({
      'db': [1, 2, 3]
    });
    expect(() => archive.decode(valid.sublist(0, valid.length - 1)),
        throwsFormatException);
    final wrongVersion = List<int>.from(valid)..[4] = 8;
    expect(() => archive.decode(wrongVersion), throwsFormatException);
  });

  test('rejects duplicate names and trailing bytes', () {
    final valid = archive.encode({
      'db': [1, 2]
    });
    final withTrailing = [...valid, 0];
    expect(() => archive.decode(withTrailing), throwsFormatException);
  });

  test('rejects empty archive and empty entries', () {
    expect(() => archive.encode({}), throwsArgumentError);
    expect(() => archive.encode({'db': []}), throwsArgumentError);
  });
}
