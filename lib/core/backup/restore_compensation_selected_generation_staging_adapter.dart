import 'dart:io';

import 'package:path/path.dart' as p;

import 'restore_compensation_filesystem_adapters.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';

/// Result of copying one authenticated source file into the app-private
/// native staging directory. It is not an installation or promotion receipt.
class SelectedGenerationStagedArtifact {
  const SelectedGenerationStagedArtifact({
    required this.kind,
    required this.path,
    required this.length,
    required this.sha256,
  });

  final String kind;
  final String path;
  final int length;
  final String sha256;
}

/// Copies selected-generation artifacts into isolated app-private staging.
///
/// This adapter deliberately stops before promotion to a canonical profile
/// path. Callers must provide a separately authenticated receipt archive
/// fingerprint. It never replaces, renames, deletes, or unlocks profile data.
class RestoreCompensationSelectedGenerationStagingAdapter {
  RestoreCompensationSelectedGenerationStagingAdapter({
    required RestoreCompensationNativeCapabilityProbe nativeProbe,
    VerifiedFileStagingAdapter? fileStager,
  })  : _nativeProbe = nativeProbe,
        _fileStager = fileStager ?? VerifiedFileStagingAdapter();

  final RestoreCompensationNativeCapabilityProbe _nativeProbe;
  final VerifiedFileStagingAdapter _fileStager;

  Future<List<SelectedGenerationStagedArtifact>> stage({
    required SelectedGenerationInstallationTransactionPlan plan,
    required File selectedDatabase,
    required File selectedReceiptArchive,
    required String receiptArchiveSha256,
    required int receiptArchiveLength,
    required String stagingToken,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(stagingToken) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(receiptArchiveSha256) ||
        receiptArchiveLength < 0 ||
        plan.profileId.value.isEmpty ||
        plan.sourceFingerprint.databaseLength < 0 ||
        !RegExp(r'^[0-9a-f]{64}$')
            .hasMatch(plan.sourceFingerprint.databaseSha256)) {
      throw ArgumentError(
          'Staging identity or authenticated fingerprints are invalid.');
    }

    final capabilities = await _nativeProbe.inspect();
    if (!capabilities.nativeBridgeAvailable ||
        !capabilities.durableFileSync ||
        !capabilities.durableDirectorySync) {
      throw StateError('Native durable private staging is unavailable.');
    }
    final directoryPath = await _nativeProbe.getStagingDirectoryPath();
    if (directoryPath == null || directoryPath.trim().isEmpty) {
      throw StateError('Native private staging directory is unavailable.');
    }
    final directory = Directory(directoryPath);
    if (await FileSystemEntity.type(
          directory.path,
          followLinks: false,
        ) !=
        FileSystemEntityType.directory) {
      throw StateError('Native staging path is not a real directory.');
    }

    final dbName = '${stagingToken}_selected_db.stage';
    final receiptName = '${stagingToken}_selected_receipts.stage';
    final stagedDatabase = await _fileStager.stage(
      source: selectedDatabase,
      destinationDirectory: directory,
      stagingFileName: dbName,
      expectedSha256: plan.sourceFingerprint.databaseSha256,
      expectedLength: plan.sourceFingerprint.databaseLength,
    );
    final stagedReceipts = await _fileStager.stage(
      source: selectedReceiptArchive,
      destinationDirectory: directory,
      stagingFileName: receiptName,
      expectedSha256: receiptArchiveSha256,
      expectedLength: receiptArchiveLength,
    );

    if (!await _nativeProbe.syncStagedFile(dbName) ||
        !await _nativeProbe.syncStagedFile(receiptName)) {
      throw StateError(
          'Native file and directory fsync failed. Preserve staged files for manual review.');
    }

    final root = p.normalize(directory.absolute.path);
    for (final artifact in [stagedDatabase, stagedReceipts]) {
      final normalized = p.normalize(p.absolute(artifact.path));
      if (p.dirname(normalized) != root) {
        throw StateError(
            'Staged artifact escaped the native private staging directory.');
      }
    }

    return List.unmodifiable([
      SelectedGenerationStagedArtifact(
        kind: 'selected_database',
        path: stagedDatabase.path,
        length: stagedDatabase.length,
        sha256: stagedDatabase.sha256,
      ),
      SelectedGenerationStagedArtifact(
        kind: 'selected_receipt_archive',
        path: stagedReceipts.path,
        length: stagedReceipts.length,
        sha256: stagedReceipts.sha256,
      ),
    ]);
  }

  /// Staging is evidence only. Canonical installation is intentionally absent.
  bool get canPromoteToCanonicalProfilePaths => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteStagedArtifacts => false;
}
