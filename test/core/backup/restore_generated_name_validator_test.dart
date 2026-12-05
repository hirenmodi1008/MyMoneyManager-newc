import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_generated_name_validator.dart';

void main() {
  group('RestoreGeneratedNameValidator', () {
    test('accepts generated names within the configured boundaries', () {
      expect(RestoreGeneratedNameValidator.isStageFileName('a.stage'), isTrue);
      expect(RestoreGeneratedNameValidator.isReadyFileName('txn_01.ready'),
          isTrue);
      expect(
        RestoreGeneratedNameValidator.isTransactionJournalFileName(
          'txn_01.txn.jsonl',
        ),
        isTrue,
      );
      expect(
        RestoreGeneratedNameValidator.isExtractedReceiptsDirectoryName(
          'txn_01_receipts_extracted',
        ),
        isTrue,
      );
    });

    test('rejects traversal, separators, hidden names and wrong suffixes', () {
      for (final value in <String>[
        '../escape.stage',
        r'..\escape.stage',
        '/absolute.stage',
        '.stage',
        'a/b.stage',
        'a\\b.stage',
        '.hidden.stage',
        'a.stage/child',
        'a.txn.jsonl.stage',
        'a_receipts_extracted/..',
      ]) {
        expect(
          RestoreGeneratedNameValidator.isStageFileName(value) ||
              RestoreGeneratedNameValidator.isReadyFileName(value) ||
              RestoreGeneratedNameValidator.isTransactionJournalFileName(
                  value) ||
              RestoreGeneratedNameValidator.isExtractedReceiptsDirectoryName(
                  value),
          isFalse,
          reason: 'Should reject: $value',
        );
      }
    });

    test('enforces caller-specific maximum stem lengths', () {
      expect(
        RestoreGeneratedNameValidator.isStageFileName(
          '${'a' * 120}.stage',
          maximumStemLength: 120,
        ),
        isTrue,
      );
      expect(
        RestoreGeneratedNameValidator.isStageFileName(
          '${'a' * 121}.stage',
          maximumStemLength: 120,
        ),
        isFalse,
      );
      expect(
        RestoreGeneratedNameValidator.isTransactionJournalFileName(
          '${'a' * 128}.txn.jsonl',
          maximumStemLength: 128,
        ),
        isTrue,
      );
      expect(
        RestoreGeneratedNameValidator.isTransactionJournalFileName(
          '${'a' * 129}.txn.jsonl',
          maximumStemLength: 128,
        ),
        isFalse,
      );
    });

    test('rejects Unicode and punctuation outside the generated alphabet', () {
      for (final stem in <String>['café', 'नામ', 'name space', 'a@b', 'a.b']) {
        expect(
          RestoreGeneratedNameValidator.isStageFileName('$stem.stage'),
          isFalse,
          reason: 'Should reject stem: $stem',
        );
      }
    });
  });
}
