import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_generation_authenticator.dart';
import 'restore_compensation_generation_decision_planner.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_native_journal_preparation.dart';
import 'restore_compensation_transaction_protocol.dart';

class CompensationArtifactFingerprint {
  const CompensationArtifactFingerprint({
    required this.databasePath,
    required this.databaseLength,
    required this.databaseSha256,
    required this.receiptDirectoryPath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
  });

  final String databasePath;
  final int databaseLength;
  final String databaseSha256;
  final String receiptDirectoryPath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
}

class RestoreCompensationTransactionPreflightReport {
  const RestoreCompensationTransactionPreflightReport({
    required this.verified,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.choice,
    required this.transactionFileName,
    required this.journalSnapshotCount,
    required this.liveFingerprint,
    required this.preservedFingerprint,
    required this.summary,
  });

  final bool verified;
  final String profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationRecoveryGenerationChoice choice;
  final String transactionFileName;
  final int journalSnapshotCount;
  final CompensationArtifactFingerprint liveFingerprint;
  final CompensationArtifactFingerprint preservedFingerprint;
  final String summary;
}

/// Read-only preflight immediately after durable journal preparation.
///
/// It verifies the journal snapshot and fingerprints both complete candidate
/// generations. It never invokes transaction steps or changes any artifact.
class RestoreCompensationTransactionPreflight {
  RestoreCompensationTransactionPreflight({
    Future<String> Function()? stagingDirectoryResolver,
    Future<List<CompensationTransactionJournal>> Function(String fileName)?
        journalReader,
  })  : _stagingDirectoryResolver =
            stagingDirectoryResolver ?? _defaultStagingDirectoryResolver,
        _journalReader = journalReader ?? _defaultJournalReader;

  final Future<String> Function() _stagingDirectoryResolver;
  final Future<List<CompensationTransactionJournal>> Function(String fileName)
      _journalReader;

  static Future<String> _defaultStagingDirectoryResolver() async {
    final path = await RestoreCompensationNativeCapabilityProbe()
        .getStagingDirectoryPath();
    if (path == null || path.trim().isEmpty) {
      throw StateError('Native private staging directory is unavailable.');
    }
    return path;
  }

  static Future<List<CompensationTransactionJournal>> _defaultJournalReader(
    String fileName,
  ) =>
      NativeDurableCompensationTransactionJournalStore(
        transactionFileName: fileName,
      ).readSnapshots();

  /// Recomputes one generation fingerprint without reading or changing the
  /// transaction journal. Used by the preservation executor to verify that
  /// the live source remains identical before and after staging copies.
  Future<CompensationArtifactFingerprint> fingerprintGeneration({
    required String databasePath,
    required String receiptDirectoryPath,
  }) =>
      _fingerprint(databasePath, receiptDirectoryPath);

  Future<RestoreCompensationTransactionPreflightReport> verify({
    required NativeJournalPreparationReport preparation,
    required String expectedMarkerDigest,
    required CompensationRecoveryGenerationChoice explicitChoice,
    required List<CompensationGenerationAuthentication> candidates,
  }) async {
    if (!preparation.verified ||
        preparation.profileId.isEmpty ||
        preparation.markerPath.trim().isEmpty ||
        preparation.markerDigest != expectedMarkerDigest ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedMarkerDigest) ||
        candidates.length != 2) {
      throw StateError(
          'Journal preparation or candidate identity is incomplete.');
    }

    final byKind =
        <CompensationGenerationKind, CompensationGenerationAuthentication>{
      for (final candidate in candidates) candidate.kind: candidate,
    };
    final live = byKind[CompensationGenerationKind.liveGeneration];
    final preserved =
        byKind[CompensationGenerationKind.preservedCurrentGeneration];
    if (live == null ||
        preserved == null ||
        !live.fullyAuthenticated ||
        !preserved.fullyAuthenticated ||
        live.profileId.value != preparation.profileId ||
        preserved.profileId.value != preparation.profileId ||
        live.markerDigest != expectedMarkerDigest ||
        preserved.markerDigest != expectedMarkerDigest ||
        !{
          CompensationRecoveryGenerationChoice.liveGeneration,
          CompensationRecoveryGenerationChoice.preservedCurrentGeneration,
        }.contains(explicitChoice)) {
      throw StateError(
          'Both complete authenticated generation pairs are required for preservation preflight.');
    }
    if (live.databasePath == null ||
        live.receiptDirectoryPath == null ||
        preserved.databasePath == null ||
        preserved.receiptDirectoryPath == null) {
      throw StateError('A candidate database or receipt path is missing.');
    }

    final stagingPath =
        p.normalize(p.absolute(await _stagingDirectoryResolver()));
    final markerType = await FileSystemEntity.type(
      preparation.markerPath,
      followLinks: false,
    );
    if (markerType != FileSystemEntityType.file) {
      throw StateError(
          'Compensation marker is missing or is not a regular file.');
    }
    final markerDigest = await _sha256File(File(preparation.markerPath));
    if (markerDigest != expectedMarkerDigest) {
      throw StateError(
          'Compensation marker changed after journal preparation.');
    }

    final snapshots = await _journalReader(preparation.transactionFileName);
    if (snapshots.length != 1) {
      throw StateError(
          'Expected exactly one initial durable transaction journal snapshot.');
    }
    final journal = snapshots.single;
    if (journal.phase != CompensationTransactionPhase.prepared ||
        journal.inFlightOperation != null ||
        journal.completedOperations.isNotEmpty ||
        journal.profileId.value != preparation.profileId ||
        journal.markerPath != preparation.markerPath ||
        journal.markerDigest != expectedMarkerDigest ||
        journal.choice != explicitChoice) {
      throw StateError(
          'Durable journal snapshot does not match the explicit reviewed choice.');
    }

    final liveFingerprint = await _fingerprint(
      live.databasePath!,
      live.receiptDirectoryPath!,
    );
    final preservedFingerprint = await _fingerprint(
      preserved.databasePath!,
      preserved.receiptDirectoryPath!,
    );

    if (_overlaps(stagingPath, live.databasePath!) ||
        _overlaps(stagingPath, live.receiptDirectoryPath!) ||
        _overlaps(stagingPath, preserved.databasePath!) ||
        _overlaps(stagingPath, preserved.receiptDirectoryPath!)) {
      throw StateError(
          'Native staging directory overlaps a generation artifact path.');
    }

    // Re-read fingerprints after both complete scans to catch ordinary
    // concurrent changes while the preflight was running.
    final liveAfter = await _fingerprint(
      live.databasePath!,
      live.receiptDirectoryPath!,
    );
    final preservedAfter = await _fingerprint(
      preserved.databasePath!,
      preserved.receiptDirectoryPath!,
    );
    if (!_same(liveFingerprint, liveAfter) ||
        !_same(preservedFingerprint, preservedAfter)) {
      throw StateError(
          'A database or receipt artifact changed during preservation preflight.');
    }

    return RestoreCompensationTransactionPreflightReport(
      verified: true,
      profileId: preparation.profileId,
      markerPath: preparation.markerPath,
      markerDigest: expectedMarkerDigest,
      choice: explicitChoice,
      transactionFileName: preparation.transactionFileName,
      journalSnapshotCount: snapshots.length,
      liveFingerprint: liveFingerprint,
      preservedFingerprint: preservedFingerprint,
      summary:
          'The initial durable journal snapshot matches the explicit choice. Both authenticated database/receipt generations were fingerprinted twice and remained unchanged. No transaction operation was executed.',
    );
  }

  bool _overlaps(String root, String candidate) {
    final normalized = p.normalize(p.absolute(candidate));
    return normalized == root ||
        p.isWithin(root, normalized) ||
        p.isWithin(normalized, root);
  }

  bool _same(
    CompensationArtifactFingerprint left,
    CompensationArtifactFingerprint right,
  ) =>
      left.databasePath == right.databasePath &&
      left.databaseLength == right.databaseLength &&
      left.databaseSha256 == right.databaseSha256 &&
      left.receiptDirectoryPath == right.receiptDirectoryPath &&
      left.receiptFileCount == right.receiptFileCount &&
      left.receiptTotalBytes == right.receiptTotalBytes &&
      left.receiptManifestSha256 == right.receiptManifestSha256;

  Future<CompensationArtifactFingerprint> _fingerprint(
    String databasePath,
    String receiptDirectoryPath,
  ) async {
    final dbType =
        await FileSystemEntity.type(databasePath, followLinks: false);
    final receiptsType = await FileSystemEntity.type(
      receiptDirectoryPath,
      followLinks: false,
    );
    if (dbType != FileSystemEntityType.file ||
        receiptsType != FileSystemEntityType.directory) {
      throw StateError(
          'Generation contains a missing, linked, or special artifact.');
    }
    final database = File(databasePath);
    final dbLength = await database.length();
    if (dbLength <= 0) throw StateError('Generation database is empty.');
    final dbDigest = await _sha256File(database);

    final root = Directory(receiptDirectoryPath);
    final files = <File>[];
    final pending = <Directory>[root];
    var totalBytes = 0;
    while (pending.isNotEmpty) {
      final directory = pending.removeLast();
      await for (final entity in directory.list(followLinks: false)) {
        final type =
            await FileSystemEntity.type(entity.path, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          pending.add(Directory(entity.path));
        } else if (type == FileSystemEntityType.file) {
          files.add(File(entity.path));
          totalBytes += await File(entity.path).length();
          if (files.length > 10000 || totalBytes > 2 * 1024 * 1024 * 1024) {
            throw StateError('Receipt tree exceeds preflight safety limits.');
          }
        } else {
          throw StateError('Receipt tree contains a symlink or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    final sink = Sha256().newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      final digest = await _sha256File(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000$digest\n'));
    }
    sink.close();
    final manifest = await sink.hash();
    return CompensationArtifactFingerprint(
      databasePath: databasePath,
      databaseLength: dbLength,
      databaseSha256: dbDigest,
      receiptDirectoryPath: receiptDirectoryPath,
      receiptFileCount: files.length,
      receiptTotalBytes: totalBytes,
      receiptManifestSha256: _hex(manifest.bytes),
    );
  }

  Future<String> _sha256File(File file) async {
    final sink = Sha256().newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return _hex((await sink.hash()).bytes);
  }

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
