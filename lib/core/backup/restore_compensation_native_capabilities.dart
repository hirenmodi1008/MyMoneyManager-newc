import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'restore_generated_name_validator.dart';
import 'restore_compensation_transaction_protocol.dart';

enum StagedPromotionRecoveryState {
  sourceOnly,
  destinationOnly,
  sourceAndDestination,
  neither,
  unsafeEntry,
  unavailable,
}

class StagedPromotionRecoveryReport {
  const StagedPromotionRecoveryReport(this.state);

  final StagedPromotionRecoveryState state;

  /// A report is evidence for manual recovery only. No state permits an
  /// automatic retry or deletion.
  bool get requiresManualReview => true;
}

/// Reports native filesystem guarantees that have been implemented and
/// verified by the platform adapter. Unknown or unavailable capabilities
/// always fail closed.
class RestoreFilesystemCapabilities {
  const RestoreFilesystemCapabilities({
    required this.platform,
    required this.platformVersion,
    required this.nativeBridgeAvailable,
    required this.atomicNoReplaceRename,
    required this.durableFileSync,
    required this.durableDirectorySync,
    required this.nativeExclusiveLock,
  });

  final String platform;
  final String platformVersion;
  final bool nativeBridgeAvailable;
  final bool atomicNoReplaceRename;
  final bool durableFileSync;
  final bool durableDirectorySync;
  final bool nativeExclusiveLock;

  static const unsupported = RestoreFilesystemCapabilities(
    platform: 'unknown',
    platformVersion: 'unknown',
    nativeBridgeAvailable: false,
    atomicNoReplaceRename: false,
    durableFileSync: false,
    durableDirectorySync: false,
    nativeExclusiveLock: false,
  );

  factory RestoreFilesystemCapabilities.fromMap(Map<Object?, Object?> map) {
    bool flag(String key) => map[key] == true;
    String safeString(String key) =>
        map[key] is String && (map[key] as String).isNotEmpty
            ? map[key] as String
            : 'unknown';

    return RestoreFilesystemCapabilities(
      platform: safeString('platform'),
      platformVersion: safeString('platformVersion'),
      nativeBridgeAvailable: flag('nativeBridgeAvailable'),
      atomicNoReplaceRename: flag('atomicNoReplaceRename'),
      durableFileSync: flag('durableFileSync'),
      durableDirectorySync: flag('durableDirectorySync'),
      nativeExclusiveLock: flag('nativeExclusiveLock'),
    );
  }

  bool get permitsDurableNoReplaceRename =>
      nativeBridgeAvailable &&
      atomicNoReplaceRename &&
      durableFileSync &&
      durableDirectorySync;
}

class ReceiptTreeDurabilitySyncResult {
  const ReceiptTreeDurabilitySyncResult({
    required this.fileCount,
    required this.directoryCount,
    required this.totalBytes,
  });

  final int fileCount;
  final int directoryCount;
  final int totalBytes;
}

class RestoreCompensationNativeCapabilityProbe {
  RestoreCompensationNativeCapabilityProbe({
    MethodChannel? channel,
  }) : _channel = channel ??
            const MethodChannel('com.hirenmodi1008/money_manager/restore_fs');

  final MethodChannel _channel;

  /// Returns the app-private restore staging directory. Native code creates
  /// and validates this directory; callers cannot select an arbitrary path.
  Future<String?> getStagingDirectoryPath() async {
    try {
      return await _channel.invokeMethod<String>('getRestoreStagingDirectory');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Inspects the two generated names after an interrupted promotion.
  /// This is read-only and never retries, renames, or deletes either entry.
  Future<StagedPromotionRecoveryReport> inspectStagedPromotion({
    required String sourceName,
    required String destinationName,
  }) async {
    final sourceSafe = RestoreGeneratedNameValidator.isStageFileName(
      sourceName,
      maximumStemLength: 120,
    );
    final destinationSafe = RestoreGeneratedNameValidator.isReadyFileName(
      destinationName,
      maximumStemLength: 120,
    );
    if (!sourceSafe || !destinationSafe) {
      throw ArgumentError('Invalid generated staging filename.');
    }
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'inspectStagedPromotion',
        {'sourceName': sourceName, 'destinationName': destinationName},
      );
      if (result == null) {
        return const StagedPromotionRecoveryReport(
          StagedPromotionRecoveryState.unavailable,
        );
      }
      final sourceExists = result['sourceExists'] == true;
      final destinationExists = result['destinationExists'] == true;
      final sourceRegular = result['sourceRegular'] == true;
      final destinationRegular = result['destinationRegular'] == true;
      if ((sourceExists && !sourceRegular) ||
          (destinationExists && !destinationRegular)) {
        return const StagedPromotionRecoveryReport(
          StagedPromotionRecoveryState.unsafeEntry,
        );
      }
      if (sourceExists && destinationExists) {
        return const StagedPromotionRecoveryReport(
          StagedPromotionRecoveryState.sourceAndDestination,
        );
      }
      if (sourceExists) {
        return const StagedPromotionRecoveryReport(
          StagedPromotionRecoveryState.sourceOnly,
        );
      }
      if (destinationExists) {
        return const StagedPromotionRecoveryReport(
          StagedPromotionRecoveryState.destinationOnly,
        );
      }
      return const StagedPromotionRecoveryReport(
        StagedPromotionRecoveryState.neither,
      );
    } on PlatformException {
      return const StagedPromotionRecoveryReport(
        StagedPromotionRecoveryState.unavailable,
      );
    } on MissingPluginException {
      return const StagedPromotionRecoveryReport(
        StagedPromotionRecoveryState.unavailable,
      );
    }
  }

  /// Promotes a staged regular file to a new name in the same private staging
  /// directory. Existing destinations are never overwritten.
  Future<bool> promoteStagedFileNoReplace({
    required String sourceName,
    required String destinationName,
  }) async {
    final safeName = RestoreGeneratedNameValidator.isStageFileName(
      sourceName,
      maximumStemLength: 120,
    );
    if (!safeName ||
        !RestoreGeneratedNameValidator.isReadyFileName(
          destinationName,
          maximumStemLength: 120,
        )) {
      throw ArgumentError('Invalid generated staging filename.');
    }
    try {
      return await _channel.invokeMethod<bool>(
            'promoteStagedFileNoReplace',
            {'sourceName': sourceName, 'destinationName': destinationName},
          ) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Flushes a generated staged file and its containing directory through the
  /// native platform adapter. Only generated `.stage` names are accepted.
  Future<bool> syncStagedFile(String stagingName) async {
    if (!RestoreGeneratedNameValidator.isStageFileName(
      stagingName,
      maximumStemLength: 120,
    )) {
      throw ArgumentError('Invalid generated staging filename.');
    }
    try {
      return await _channel.invokeMethod<bool>(
            'syncStagedFile',
            {'name': stagingName},
          ) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Flushes every regular file and directory in a generated extracted
  /// receipt tree, bottom-up, then flushes the private staging parent.
  /// Native implementations reject symlinks and special filesystem entries.
  Future<ReceiptTreeDurabilitySyncResult?> syncExtractedReceiptTree(
    String directoryName,
  ) async {
    if (!RestoreGeneratedNameValidator.isExtractedReceiptsDirectoryName(
      directoryName,
      maximumStemLength: 80,
    )) {
      throw ArgumentError('Invalid extracted receipt directory name.');
    }
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'syncExtractedReceiptTree',
        {'name': directoryName},
      );
      if (result == null ||
          result['fileCount'] is! int ||
          result['directoryCount'] is! int ||
          result['totalBytes'] is! int) {
        return null;
      }
      final fileCount = result['fileCount'] as int;
      final directoryCount = result['directoryCount'] as int;
      final totalBytes = result['totalBytes'] as int;
      if (fileCount < 0 ||
          directoryCount < 1 ||
          totalBytes < 0 ||
          fileCount > 10000 ||
          totalBytes > 2 * 1024 * 1024 * 1024) {
        return null;
      }
      return ReceiptTreeDurabilitySyncResult(
        fileCount: fileCount,
        directoryCount: directoryCount,
        totalBytes: totalBytes,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<RestoreFilesystemCapabilities> inspect() async {
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'getRestoreFilesystemCapabilities',
      );
      if (result == null) return RestoreFilesystemCapabilities.unsupported;
      return RestoreFilesystemCapabilities.fromMap(result);
    } on PlatformException {
      return RestoreFilesystemCapabilities.unsupported;
    } on MissingPluginException {
      return RestoreFilesystemCapabilities.unsupported;
    }
  }
}

/// Native, append-only transaction journal store.
///
/// Android uses an OS file lock plus file and directory fsync. iOS uses flock
/// plus file and directory fsync. The journal is kept in the native private
/// restore-staging directory. Partial writes are preserved and rejected during
/// read; this adapter never truncates or repairs a journal.
class NativeDurableCompensationTransactionJournalStore
    implements CompensationTransactionJournalStore {
  NativeDurableCompensationTransactionJournalStore({
    required this.transactionFileName,
    MethodChannel? channel,
  }) : _channel = channel ??
            const MethodChannel('com.hirenmodi1008/money_manager/restore_fs') {
    if (!RestoreGeneratedNameValidator.isTransactionJournalFileName(
      transactionFileName,
      maximumStemLength: 120,
    )) {
      throw ArgumentError('Invalid generated transaction journal filename.');
    }
  }

  final String transactionFileName;
  final MethodChannel _channel;

  String _line(CompensationTransactionJournal journal) =>
      '${journal.encode()}\n';

  @override
  Future<void> createExclusive(CompensationTransactionJournal journal) async {
    final created = await _channel.invokeMethod<bool>(
      'createDurableTransactionJournal',
      {'name': transactionFileName, 'contents': _line(journal)},
    );
    if (created != true) {
      throw StateError('Native durable transaction journal creation failed.');
    }
  }

  @override
  Future<void> saveDurably(CompensationTransactionJournal journal) async {
    final snapshots = await readSnapshots();
    if (snapshots.isEmpty) {
      throw StateError('Transaction journal has no valid initial snapshot.');
    }
    final previous = snapshots.last;
    if (previous.profileId != journal.profileId ||
        previous.markerPath != journal.markerPath ||
        previous.markerDigest != journal.markerDigest ||
        previous.choice != journal.choice ||
        journal.completedOperations.length <
            previous.completedOperations.length ||
        journal.completedOperations
                .take(previous.completedOperations.length)
                .join('|') !=
            previous.completedOperations.join('|')) {
      throw StateError(
          'Transaction journal identity or history cannot move backwards.');
    }
    final appended = await _channel.invokeMethod<bool>(
      'appendDurableTransactionJournal',
      {
        'name': transactionFileName,
        'expectedPreviousSnapshot': previous.encode(),
        'contents': _line(journal),
      },
    );
    if (appended != true) {
      throw StateError('Native durable transaction journal append failed.');
    }
  }

  /// Appends only if the native journal head is still the exact snapshot
  /// supplied by the caller. The native adapter compares this value while
  /// holding its cross-process journal lock.
  Future<void> appendDurablyIfHeadMatches({
    required CompensationTransactionJournal journal,
    required String expectedPreviousSnapshot,
  }) async {
    final snapshots = await readSnapshots();
    if (snapshots.isEmpty ||
        snapshots.last.encode() != expectedPreviousSnapshot) {
      throw StateError(
          'Transaction journal head changed before conditional append.');
    }
    final previous = snapshots.last;
    if (previous.profileId != journal.profileId ||
        previous.markerPath != journal.markerPath ||
        previous.markerDigest != journal.markerDigest ||
        previous.choice != journal.choice ||
        journal.completedOperations.length <
            previous.completedOperations.length ||
        journal.completedOperations
                .take(previous.completedOperations.length)
                .join('|') !=
            previous.completedOperations.join('|')) {
      throw StateError(
          'Transaction journal identity or history cannot move backwards.');
    }
    final appended = await _channel.invokeMethod<bool>(
      'appendDurableTransactionJournal',
      {
        'name': transactionFileName,
        'expectedPreviousSnapshot': expectedPreviousSnapshot,
        'contents': _line(journal),
      },
    );
    if (appended != true) {
      throw StateError('Native conditional transaction journal append failed.');
    }
  }

  Future<List<CompensationTransactionJournal>> readSnapshots() async {
    final raw = await _channel.invokeMethod<Uint8List>(
      'readDurableTransactionJournal',
      {'name': transactionFileName},
    );
    if (raw == null || raw.isEmpty || raw.length > 1024 * 1024) {
      throw const FormatException(
          'Native transaction journal is empty or oversized.');
    }
    final contents = utf8.decode(raw, allowMalformed: false);
    if (!contents.endsWith('\n')) {
      throw const FormatException(
        'Native transaction journal has a partial final record. Preserve for manual review.',
      );
    }
    final lines = contents.split('\n')..removeLast();
    if (lines.isEmpty || lines.length > 256) {
      throw const FormatException(
          'Native transaction journal record count is invalid.');
    }
    final snapshots = lines
        .map(CompensationTransactionJournal.decode)
        .toList(growable: false);
    final first = snapshots.first;
    if (first.phase != CompensationTransactionPhase.prepared ||
        first.completedOperations.isNotEmpty ||
        first.inFlightOperation != null ||
        first.lastErrorCode != null) {
      throw const FormatException(
        'Native transaction journal is missing its exact initial prepared snapshot.',
      );
    }
    for (var index = 1; index < snapshots.length; index++) {
      final previous = snapshots[index - 1];
      final current = snapshots[index];
      if (!previous.isValidSuccessor(current)) {
        throw const FormatException(
          'Native transaction journal contains a missing, duplicated, reordered, or invalid transition.',
        );
      }
    }
    return List.unmodifiable(snapshots);
  }
}
