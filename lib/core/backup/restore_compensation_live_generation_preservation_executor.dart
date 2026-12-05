import 'dart:convert';
import 'dart:io';

import 'exclusive_file_writer.dart';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_filesystem_adapters.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_transaction_preflight.dart';
import 'restore_compensation_transaction_protocol.dart';
import 'restore_compensation_two_phase_preservation.dart';

class PreservedLiveGenerationArtifacts {
  const PreservedLiveGenerationArtifacts({
    required this.profileId,
    required this.transactionFileName,
    required this.databasePath,
    required this.databaseLength,
    required this.databaseSha256,
    required this.receiptsBundlePath,
    required this.receiptsBundleLength,
    required this.receiptsBundleSha256,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.sourceFingerprint,
    required this.summary,
  });

  final String profileId;
  final String transactionFileName;
  final String databasePath;
  final int databaseLength;
  final String databaseSha256;
  final String receiptsBundlePath;
  final int receiptsBundleLength;
  final String receiptsBundleSha256;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final CompensationArtifactFingerprint sourceFingerprint;
  final String summary;
}

/// Copies the live database and receipt tree into two exclusive files in the
/// app-private native staging directory. Each staged file is promoted to a
/// unique no-replace name using the native adapter, then re-hashed.
///
/// This preserves evidence only. It never replaces canonical files, deletes
/// artifacts, unlocks a profile, or advances beyond the two preservation
/// operations in the transaction journal.
class RestoreCompensationLiveGenerationPreservationExecutor {
  RestoreCompensationLiveGenerationPreservationExecutor({
    RestoreCompensationNativeCapabilityProbe? nativeProbe,
    VerifiedFileStagingAdapter? fileStager,
    RestoreCompensationTransactionStepRunner? stepRunner,
    Future<String> Function()? stagingDirectoryResolver,
  })  : _nativeProbe =
            nativeProbe ?? RestoreCompensationNativeCapabilityProbe(),
        _fileStager = fileStager ?? VerifiedFileStagingAdapter(),
        _stepRunner = stepRunner ?? RestoreCompensationTransactionStepRunner(),
        _stagingDirectoryResolver = stagingDirectoryResolver;

  final RestoreCompensationNativeCapabilityProbe _nativeProbe;
  final VerifiedFileStagingAdapter _fileStager;
  final RestoreCompensationTransactionStepRunner _stepRunner;
  final Future<String> Function()? _stagingDirectoryResolver;

  Future<PreservedLiveGenerationArtifacts> preserve({
    required RestoreCompensationPreservationPlan plan,
    required PreservationPhaseTwoAuthorization authorization,
    required CompensationTransactionJournalStore journalStore,
    required Future<bool> Function() isDatabaseSessionClosed,
    required Future<CompensationArtifactFingerprint> Function()
        revalidateLiveFingerprint,
  }) async {
    if (!authorization.canBeginPreservation ||
        authorization.planSha256 != plan.planSha256 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(plan.planSha256)) {
      throw StateError(
          'A matching phase-two preservation authorization is required.');
    }
    if (!await isDatabaseSessionClosed()) {
      throw StateError(
          'The profile database session must be fully closed before preservation.');
    }

    final initial = await revalidateLiveFingerprint();
    if (!_same(initial, plan.liveFingerprint)) {
      throw StateError(
          'Live artifacts changed after the preservation plan was created.');
    }

    final snapshots = await _readJournal(journalStore);
    if (snapshots.length != 1 ||
        snapshots.single.phase != CompensationTransactionPhase.prepared ||
        snapshots.single.inFlightOperation != null ||
        snapshots.single.completedOperations.isNotEmpty ||
        snapshots.single.profileId != plan.profileId ||
        snapshots.single.markerPath != plan.markerPath ||
        snapshots.single.markerDigest != plan.markerDigest ||
        snapshots.single.choice != plan.choice) {
      throw StateError(
          'The initial prepared journal does not match the preservation plan.');
    }

    final stagingPath = _stagingDirectoryResolver == null
        ? await _nativeProbe.getStagingDirectoryPath()
        : await _stagingDirectoryResolver!();
    if (stagingPath == null || stagingPath.trim().isEmpty) {
      throw StateError('Native private staging directory is unavailable.');
    }
    final stagingDirectory = Directory(p.normalize(p.absolute(stagingPath)));
    if (await FileSystemEntity.type(
          stagingDirectory.path,
          followLinks: false,
        ) !=
        FileSystemEntityType.directory) {
      throw StateError('Native staging path is not a real directory.');
    }
    if (_overlaps(stagingDirectory.path, plan.liveFingerprint.databasePath) ||
        _overlaps(
            stagingDirectory.path, plan.liveFingerprint.receiptDirectoryPath) ||
        _overlaps(
            stagingDirectory.path, plan.preservedFingerprint.databasePath) ||
        _overlaps(stagingDirectory.path,
            plan.preservedFingerprint.receiptDirectoryPath)) {
      throw StateError(
          'Native staging directory overlaps source generation data.');
    }

    final base = plan.transactionFileName.replaceFirst('.txn.jsonl', '');
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(base)) {
      throw StateError(
          'Transaction filename cannot produce safe preservation artifact names.');
    }
    final databaseStageName = '${base}_live_db.stage';
    final databaseReadyName = '${base}_live_db.ready';
    final receiptsStageName = '${base}_live_receipts.stage';
    final receiptsReadyName = '${base}_live_receipts.ready';

    late VerifiedStagedFile databaseStaged;
    var journal = snapshots.single;
    journal = await _stepRunner.executeNext(
      journal: journal,
      operation: CompensationTransactionOperation.preserveLiveDatabase,
      store: journalStore,
      performOperation: (_) async {
        databaseStaged = await _fileStager.stage(
          source: File(plan.liveFingerprint.databasePath),
          destinationDirectory: stagingDirectory,
          stagingFileName: databaseStageName,
          expectedSha256: plan.liveFingerprint.databaseSha256,
          expectedLength: plan.liveFingerprint.databaseLength,
        );
        final promoted = await _nativeProbe.promoteStagedFileNoReplace(
          sourceName: databaseStageName,
          destinationName: databaseReadyName,
        );
        if (!promoted) {
          throw StateError(
              'Database preservation staging promotion failed. Preserve all artifacts for review.');
        }
        final ready = File(p.join(stagingDirectory.path, databaseReadyName));
        if (await ready.length() != plan.liveFingerprint.databaseLength ||
            await _sha256File(ready) != plan.liveFingerprint.databaseSha256) {
          throw StateError(
              'Preserved database failed post-promotion verification.');
        }
      },
    );

    late _ReceiptBundleResult receiptResult;
    journal = await _stepRunner.executeNext(
      journal: journal,
      operation: CompensationTransactionOperation.preserveLiveReceipts,
      store: journalStore,
      performOperation: (_) async {
        receiptResult = await _writeReceiptBundle(
          sourceDirectory: Directory(plan.liveFingerprint.receiptDirectoryPath),
          destinationDirectory: stagingDirectory,
          stageName: receiptsStageName,
          expectedFingerprint: plan.liveFingerprint,
        );
        final promoted = await _nativeProbe.promoteStagedFileNoReplace(
          sourceName: receiptsStageName,
          destinationName: receiptsReadyName,
        );
        if (!promoted) {
          throw StateError(
              'Receipt preservation staging promotion failed. Preserve all artifacts for review.');
        }
        final ready = File(p.join(stagingDirectory.path, receiptsReadyName));
        final readyLength = await ready.length();
        final readyDigest = await _sha256File(ready);
        if (readyLength != receiptResult.length ||
            readyDigest != receiptResult.sha256) {
          throw StateError(
              'Preserved receipt bundle failed post-promotion verification.');
        }
      },
    );

    if (journal.phase != CompensationTransactionPhase.liveReceiptsPreserved ||
        journal.inFlightOperation != null ||
        journal.completedOperations.length != 2) {
      throw StateError(
          'Preservation journal did not reach the expected two-operation state.');
    }
    if (!await isDatabaseSessionClosed()) {
      throw StateError(
          'Database session reopened during preservation. Keep staged artifacts for manual review.');
    }
    final after = await revalidateLiveFingerprint();
    if (!_same(after, plan.liveFingerprint)) {
      throw StateError(
          'Live source artifacts changed during preservation. Keep staged artifacts for manual review.');
    }

    final databaseReadyPath = p.join(stagingDirectory.path, databaseReadyName);
    final receiptsReadyPath = p.join(stagingDirectory.path, receiptsReadyName);
    return PreservedLiveGenerationArtifacts(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      databasePath: databaseReadyPath,
      databaseLength: plan.liveFingerprint.databaseLength,
      databaseSha256: plan.liveFingerprint.databaseSha256,
      receiptsBundlePath: receiptsReadyPath,
      receiptsBundleLength: receiptResult.length,
      receiptsBundleSha256: receiptResult.sha256,
      receiptFileCount: receiptResult.fileCount,
      receiptTotalBytes: receiptResult.totalBytes,
      sourceFingerprint: plan.liveFingerprint,
      summary:
          'The live database and receipt tree were copied into two exclusive app-private staging artifacts, promoted without replacing an existing destination, and verified by SHA-256. The journal records both preservation operations. Canonical files were not changed.',
    );
  }

  Future<List<CompensationTransactionJournal>> _readJournal(
    CompensationTransactionJournalStore store,
  ) async {
    if (store is NativeDurableCompensationTransactionJournalStore) {
      return store.readSnapshots();
    }
    if (store is FileCompensationTransactionJournalStore) {
      return store.readSnapshots();
    }
    throw StateError(
        'The supplied journal store does not expose verified snapshot read-back.');
  }

  Future<_ReceiptBundleResult> _writeReceiptBundle({
    required Directory sourceDirectory,
    required Directory destinationDirectory,
    required String stageName,
    required CompensationArtifactFingerprint expectedFingerprint,
  }) async {
    final files = await _listReceiptFiles(sourceDirectory);
    final initialManifest = await _receiptManifest(sourceDirectory, files);
    if (initialManifest.$1 != expectedFingerprint.receiptManifestSha256 ||
        files.length != expectedFingerprint.receiptFileCount ||
        initialManifest.$2 != expectedFingerprint.receiptTotalBytes) {
      throw StateError(
          'Receipt tree no longer matches the authenticated preservation plan.');
    }

    final stageFile = File(p.join(destinationDirectory.path, stageName));
    final output = await openExclusiveFileForWrite(stageFile);
    try {
      await output.writeFrom(utf8.encode('MMMRCPT1'));
      final count = ByteData(4)..setUint32(0, files.length, Endian.big);
      await output.writeFrom(count.buffer.asUint8List());
      for (final file in files) {
        final relative = p.relative(file.path, from: sourceDirectory.path);
        if (p.isAbsolute(relative) ||
            relative
                .split(p.separator)
                .any((part) => part.isEmpty || part == '.' || part == '..')) {
          throw StateError('Receipt path is not a safe relative path.');
        }
        final pathBytes = utf8.encode(relative);
        if (pathBytes.isEmpty || pathBytes.length > 4096) {
          throw StateError('Receipt relative path exceeds archive limits.');
        }
        final length = await file.length();
        final pathLength = ByteData(4)
          ..setUint32(0, pathBytes.length, Endian.big);
        final fileLength = ByteData(8)..setUint64(0, length, Endian.big);
        await output.writeFrom(pathLength.buffer.asUint8List());
        await output.writeFrom(fileLength.buffer.asUint8List());
        await output.writeFrom(pathBytes);
        await for (final chunk in file.openRead()) {
          await output.writeFrom(chunk);
        }
      }
      await output.flush();
    } catch (_) {
      // A partial bundle is evidence. It is intentionally not deleted.
      rethrow;
    } finally {
      await output.close();
    }

    final digest = await _sha256File(stageFile);
    final length = await stageFile.length();
    final afterFiles = await _listReceiptFiles(sourceDirectory);
    final afterManifest = await _receiptManifest(sourceDirectory, afterFiles);
    if (afterManifest.$1 != expectedFingerprint.receiptManifestSha256 ||
        afterFiles.length != expectedFingerprint.receiptFileCount ||
        afterManifest.$2 != expectedFingerprint.receiptTotalBytes) {
      throw StateError(
          'Receipt source changed while its preservation bundle was written.');
    }
    return _ReceiptBundleResult(
      length: length,
      sha256: digest,
      fileCount: files.length,
      totalBytes: initialManifest.$2,
    );
  }

  Future<List<File>> _listReceiptFiles(Directory root) async {
    if (await FileSystemEntity.type(root.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Receipt source is missing or is not a real directory.');
    }
    final files = <File>[];
    final pending = <Directory>[root];
    var totalBytes = 0;
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      await for (final entity in current.list(followLinks: false)) {
        final type =
            await FileSystemEntity.type(entity.path, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          pending.add(Directory(entity.path));
        } else if (type == FileSystemEntityType.file) {
          final file = File(entity.path);
          files.add(file);
          totalBytes += await file.length();
          if (files.length > 10000 || totalBytes > 2 * 1024 * 1024 * 1024) {
            throw StateError(
                'Receipt tree exceeds preservation safety limits.');
          }
        } else {
          throw StateError('Receipt tree contains a symlink or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    return files;
  }

  Future<(String, int)> _receiptManifest(
    Directory root,
    List<File> files,
  ) async {
    final sink = Sha256().newHashSink();
    var total = 0;
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      total += length;
      final digest = await _sha256File(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000$digest\n'));
    }
    sink.close();
    final hash = await sink.hash();
    return (_hex(hash.bytes), total);
  }

  bool _same(
    CompensationArtifactFingerprint a,
    CompensationArtifactFingerprint b,
  ) =>
      a.databasePath == b.databasePath &&
      a.databaseLength == b.databaseLength &&
      a.databaseSha256 == b.databaseSha256 &&
      a.receiptDirectoryPath == b.receiptDirectoryPath &&
      a.receiptFileCount == b.receiptFileCount &&
      a.receiptTotalBytes == b.receiptTotalBytes &&
      a.receiptManifestSha256 == b.receiptManifestSha256;

  bool _overlaps(String root, String candidate) {
    final a = p.normalize(p.absolute(root));
    final b = p.normalize(p.absolute(candidate));
    return a == b || p.isWithin(a, b) || p.isWithin(b, a);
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

class _ReceiptBundleResult {
  const _ReceiptBundleResult({
    required this.length,
    required this.sha256,
    required this.fileCount,
    required this.totalBytes,
  });

  final int length;
  final String sha256;
  final int fileCount;
  final int totalBytes;
}
