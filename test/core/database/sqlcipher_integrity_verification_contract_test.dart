import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';

void main() {
  group('SQLCipher integrity verification contract', () {
    test('accepts clean structural and foreign-key checks', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            {'integrity_check': 'ok'},
          ],
          foreignKeyCheckRows: const [],
        ),
        returnsNormally,
      );
    });

    test('rejects an empty integrity-check result', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: const [],
          foreignKeyCheckRows: const [],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects structural integrity errors', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            {'integrity_check': 'database disk image is malformed'},
          ],
          foreignKeyCheckRows: const [],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects foreign-key violations even when integrity_check is ok', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            {'integrity_check': 'ok'},
          ],
          foreignKeyCheckRows: [
            {
              'table': 'money_transactions',
              'rowid': 42,
              'parent': 'accounts',
              'fkid': 0,
            },
          ],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'SQLCipher database contains foreign-key integrity violations.',
        )),
      );
    });
  });
}
