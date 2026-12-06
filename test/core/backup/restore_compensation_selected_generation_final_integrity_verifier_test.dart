import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('selected generation final integrity verifier source contract', () {
    late String source;

    setUpAll(() async {
      source = await File(
        'lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart',
      ).readAsString();
    });

    test('rechecks selected database and receipt directory manifest', () {
      expect(source, contains('selectedSourceDatabase'));
      expect(source, contains('selectedSourceReceipts'));
      expect(source, contains('receiptFileCount'));
      expect(source, contains('receiptManifestSha256'));
    });

    test('rechecks both staged artifacts against authenticated fingerprints',
        () {
      expect(source, contains('authenticatedReceiptArchiveSha256'));
      expect(source, contains('authenticatedReceiptArchiveLength'));
      expect(source, contains('stagedDatabaseVerified'));
      expect(source, contains('stagedReceiptArchiveVerified'));
    });

    test('requires database and receipt archive to be distinct staged files',
        () {
      expect(source, contains('dbStagePath != receiptStagePath'));
    });

    test(
        'binds all verification outcomes and authenticated archive expectation into evidence digest',
        () {
      expect(source, contains('authenticatedReceiptArchiveLength.toString(),'));
      expect(source, contains('authenticatedReceiptArchiveSha256,'));
      expect(source, contains('canonicalPathsResolved.toString(),'));
      expect(source, contains('sourceDatabaseVerified.toString(),'));
      expect(source, contains('sourceReceiptsVerified.toString(),'));
      expect(source, contains('stagedDatabaseVerified.toString(),'));
      expect(source, contains('stagedReceiptArchiveVerified.toString(),'));
      expect(source, contains('stagingRootIsDirectory.toString(),'));
      expect(source,
          contains('stagingRootOutsideCanonicalDirectories.toString(),'));
      expect(source, contains('stagedArtifactsIsolated.toString(),'));
    });

    test(
        'binds canonical parent directories used by staging isolation into evidence',
        () {
      expect(source, contains('canonical.databaseDirectoryPath,'));
      expect(source, contains('canonical.receiptDirectoryPath,'));
      expect(
          source,
          contains(
              '_isSameOrDescendant(stagingRoot, canonical.databaseDirectoryPath)'));
      expect(
          source,
          contains(
              '_isSameOrDescendant(stagingRoot, canonical.receiptDirectoryPath)'));
    });

    test('exposes the canonical database parent path in the read-only report',
        () {
      expect(source, contains('required this.canonicalDatabaseDirectoryPath,'));
      expect(source, contains('final String canonicalDatabaseDirectoryPath;'));
      expect(
          source,
          contains(
              'canonicalDatabaseDirectoryPath: canonical.databaseDirectoryPath,'));
      expect(source, contains('bool get canInstall => false;'));
    });

    test(
        'uses a unique canonical path set and advances the evidence schema version',
        () {
      final evidenceStart = source.indexOf('final canonicalEvidenceFields = [');
      final evidenceEnd = source.indexOf('];', evidenceStart);
      final evidenceFields = source.substring(evidenceStart, evidenceEnd);
      expect(
        RegExp(r'canonical\.databaseDirectoryPath,').allMatches(evidenceFields),
        hasLength(1),
      );
      expect(
        RegExp(r'canonical\.receiptDirectoryPath,').allMatches(evidenceFields),
        hasLength(1),
      );
      expect(
        evidenceFields,
        contains(
            "'MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v2',"),
      );
    });

    test('prefixes the evidence stream with an explicit field count', () {
      expect(
        source,
        matches(RegExp(
          r'final fieldCountBytes\s*=\s*utf8\.encode\(canonicalEvidenceFields\.length\.toString\(\)\);',
        )),
      );
      expect(
          source,
          contains(
              "canonicalEvidence.add(utf8.encode('\${fieldCountBytes.length}:'));"));
      expect(source, contains('canonicalEvidence.add(fieldCountBytes);'));
      expect(source, contains('for (final field in canonicalEvidenceFields)'));
    });

    test('domain-separates and versions the canonical evidence digest schema',
        () {
      expect(
          source,
          contains(
              "'MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v2',"));
      expect(source, contains('final canonicalEvidenceFields = ['));
    });

    test(
        'frames evidence fields by UTF-8 byte length instead of ambiguous delimiters',
        () {
      expect(source, contains('final canonicalEvidenceFields = ['));
      expect(source,
          contains('final canonicalEvidence = BytesBuilder(copy: false);'));
      expect(source, contains("final encodedField = utf8.encode(field);"));
      expect(
          source,
          contains(
              "canonicalEvidence.add(utf8.encode('\${encodedField.length}:'));"));
      expect(source, contains('canonicalEvidence.add(encodedField);'));
      expect(source, contains('_sha256.hash(canonicalEvidence.takeBytes())'));
      expect(source, isNot(contains("].join('\\n');")));
    });

    test(
        'requires a real non-symlink staging directory before isolation passes',
        () {
      expect(source,
          contains('FileSystemEntity.type(stagingRoot, followLinks: false)'));
      expect(source, contains('FileSystemEntityType.directory'));
      expect(source, contains('stagingRootIsDirectory &&'));
    });

    test(
        'keeps staging root outside canonical database and receipt directories',
        () {
      expect(source, contains('stagingRootOutsideCanonicalDirectories'));
      expect(
          source,
          contains(
              '_isSameOrDescendant(stagingRoot, canonical.databaseDirectoryPath)'));
      expect(
          source,
          contains(
              '_isSameOrDescendant(stagingRoot, canonical.receiptDirectoryPath)'));
      expect(
          source, contains('p.isWithin(normalizedDirectory, normalizedPath)'));
    });

    test('reads file length and content through the same open handle', () {
      expect(source, contains('file.open(mode: FileMode.read)'));
      expect(source, contains('handle.length()'));
      expect(source, contains('handle.read(64 * 1024)'));
      expect(source, contains('await handle.close()'));
      expect(source, isNot(contains('file.openRead()')));
      expect(source, isNot(contains('await file.length()')));
    });

    test('checks byte count and file length stability while hashing', () {
      expect(source, contains('var bytesRead = 0;'));
      expect(source, contains('bytesRead += chunk.length;'));
      expect(source,
          contains('if (bytesRead != length || lengthAfterRead != length)'));
      expect(
          source, contains('Integrity input changed size while being hashed.'));
    });

    test('checks canonical path isolation and remains read-only', () {
      expect(source, contains('_pathResolver.resolve(plan.profileId)'));
      expect(source, contains('stagedArtifactsIsolated'));
      expect(source, contains('canInstall => false'));
      expect(source, contains('canReplaceCanonicalFiles => false'));
      expect(source, contains('canRollback => false'));
      expect(source, contains('canUnlockProfile => false'));
      expect(source, contains('canDeleteArtifacts => false'));
      expect(source, isNot(contains('.rename(')));
      expect(source, isNot(contains('.delete(')));
    });
  });
}
