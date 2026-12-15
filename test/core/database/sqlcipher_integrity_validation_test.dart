import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';

void main() {
  group('SQLCipher integrity result validation', () {
    test('accepts the single healthy SQLite integrity result', () {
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

    test('rejects an empty integrity result', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: const [],
          foreignKeyCheckRows: const [],
        ),
        throwsStateError,
      );
    });

    test('rejects corruption reported after an initial ok row', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            {'integrity_check': 'ok'},
            {'integrity_check': 'row 12 missing from index'},
          ],
          foreignKeyCheckRows: const [],
        ),
        throwsStateError,
      );
    });

    test('rejects malformed integrity result rows', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            {'unexpected_column': 'ok'},
          ],
          foreignKeyCheckRows: const [],
        ),
        throwsStateError,
      );
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            <String, Object?>{},
          ],
          foreignKeyCheckRows: const [],
        ),
        throwsStateError,
      );
    });

    test('rejects foreign-key violations even when SQLite integrity is ok', () {
      expect(
        () => validateSqlCipherIntegrityResults(
          integrityCheckRows: [
            {'integrity_check': 'ok'},
          ],
          foreignKeyCheckRows: [
            {'table': 'money_transactions', 'rowid': 7},
          ],
        ),
        throwsStateError,
      );
    });
  });
}
