import 'dart:convert';
import 'dart:io';

import 'exclusive_file_writer.dart';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_transaction_protocol.dart';
import 'restore_generated_name_validator.dart';

/// Append-only, profile-scoped transaction journal storage.
///
/// Each snapshot is one JSON line. A partial final line is treated as
/// corruption and is never truncated or silently repaired. `flush()` asks
/// the operating system to flush buffered data, but Dart does not expose a
/// portable fsync/directory-fsync guarantee for Android and iOS.
class FileCompensationTransactionJournalStore
    implements CompensationTransactionJournalStore {
  FileCompensationTransactionJournalStore({
    required Directory journalDirectory,
    required String transactionFileName,
  })  : _journalDirectory = journalDirectory,
        _transactionFileName = transactionFileName {
    if (!RestoreGeneratedNameValidator.isTransactionJournalFileName(
      transactionFileName,
      maximumStemLength: 128,
    )) {
      throw ArgumentError.value(
        transactionFileName,
        'transactionFileName',
        'Expected a safe generated transaction filename.',
      );
    }
  }

  final Directory _journalDirectory;
  final String _transactionFileName;

  File get _journalFile =>
      File(p.join(_journalDirectory.absolute.path, _transactionFileName));

  File get _lockFile => File(
      p.join(_journalDirectory.absolute.path, '$_transactionFileName.lock'));

  Future<T> _withLock<T>(Future<T> Function() action) async {
    final rootType = await FileSystemEntity.type(
      _journalDirectory.path,
      followLinks: false,
    );
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Journal directory must already exist as a real directory.',
        _journalDirectory.path,
      );
    }
    final root = p.normalize(_journalDirectory.absolute.path);
    if (p.dirname(p.normalize(_journalFile.path)) != root ||
        p.dirname(p.normalize(_lockFile.path)) != root) {
      throw StateError('Transaction journal path escaped its directory.');
    }
    final lockType = await FileSystemEntity.type(
      _lockFile.path,
      followLinks: false,
    );
    if (lockType != FileSystemEntityType.notFound &&
        lockType != FileSystemEntityType.file) {
      throw FileSystemException(
          'Journal lock must be a regular file.', _lockFile.path);
    }
    final handle = await _lockFile.open(mode: FileMode.append);
    try {
      await handle.lock(FileLock.exclusive);
      return await action();
    } finally {
      try {
        await handle.unlock();
      } finally {
        await handle.close();
      }
    }
  }

  @override
  Future<void> createExclusive(CompensationTransactionJournal journal) =>
      _withLock(() async {
        if (journal.phase != CompensationTransactionPhase.prepared ||
            journal.completedOperations.isNotEmpty ||
            journal.inFlightOperation != null ||
            journal.lastErrorCode != null) {
          throw StateError(
            'A file transaction journal must begin with the exact initial prepared snapshot.',
          );
        }
        final existingType = await FileSystemEntity.type(
          _journalFile.path,
          followLinks: false,
        );
        if (existingType != FileSystemEntityType.notFound) {
          throw StateError(
            'Transaction journal already exists or is an unexpected filesystem entry.',
          );
        }
        final handle = await openExclusiveFileForWrite(_journalFile);
        try {
          await handle.writeString('${journal.encode()}\n');
          await handle.flush();
        } finally {
          await handle.close();
        }
      });

  @override
  Future<void> saveDurably(CompensationTransactionJournal journal) =>
      _withLock(() async {
        final type = await FileSystemEntity.type(
          _journalFile.path,
          followLinks: false,
        );
        if (type != FileSystemEntityType.file) {
          throw FileSystemException(
            'Transaction journal is missing or is not a regular file.',
            _journalFile.path,
          );
        }
        final existing = await _readSnapshotsUnlocked();
        if (existing.isEmpty) {
          throw StateError(
              'Transaction journal has no valid initial snapshot.');
        }
        final previous = existing.last;
        if (!previous.isValidSuccessor(journal)) {
          throw StateError(
            'Transaction journal append is not a valid next durable transition.',
          );
        }
        final handle = await _journalFile.open(mode: FileMode.append);
        try {
          await handle.writeString('${journal.encode()}\n');
          await handle.flush();
        } finally {
          await handle.close();
        }
      });

  Future<List<CompensationTransactionJournal>> readSnapshots() =>
      _withLock(_readSnapshotsUnlocked);

  Future<List<CompensationTransactionJournal>> _readSnapshotsUnlocked() async {
    final type = await FileSystemEntity.type(
      _journalFile.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) return const [];
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
          'Transaction journal is not a regular file.', _journalFile.path);
    }
    final handle = await _journalFile.open(mode: FileMode.read);
    late final List<int> bytes;
    try {
      bytes = await handle.read(1024 * 1024 + 1);
    } finally {
      await handle.close();
    }
    if (bytes.length > 1024 * 1024) {
      throw const FormatException('Transaction journal exceeds 1 MiB.');
    }
    final contents = utf8.decode(bytes, allowMalformed: false);
    if (!contents.endsWith('\n')) {
      throw const FormatException(
        'Transaction journal has a partial final record. Preserve it for manual recovery.',
      );
    }
    final lines = contents.split('\n');
    lines.removeLast();
    if (lines.isEmpty || lines.length > 256) {
      throw const FormatException(
          'Transaction journal record count is invalid.');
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
        'Transaction journal is missing its exact initial prepared snapshot.',
      );
    }
    for (var index = 1; index < snapshots.length; index++) {
      final previous = snapshots[index - 1];
      final current = snapshots[index];
      if (!previous.isValidSuccessor(current)) {
        throw const FormatException(
          'Transaction journal contains a missing, duplicated, reordered, or invalid transition.',
        );
      }
    }
    return List.unmodifiable(snapshots);
  }
}

/// An adapter-issued receipt for one staged artifact.
///
/// The constructor is library-private so callers cannot manufacture a
/// receipt from an arbitrary path and caller-selected digest. The receipt is
/// still revalidated against the filesystem before every consumption.
class VerifiedStagedFile {
  const VerifiedStagedFile._({
    required this.path,
    required this.length,
    required this.sha256,
  });

  final String path;
  final int length;
  final String sha256;
}

/// Copies a regular source file into an exclusive temporary file in the
/// destination directory, then verifies exact length and SHA-256. It does not
/// replace or rename to the canonical destination path.
class _InspectedStagedFile {
  const _InspectedStagedFile({
    required this.length,
    required this.sha256,
  });

  final int length;
  final String sha256;
}

class VerifiedFileStagingAdapter {
  bool _hasValidReceiptPath(VerifiedStagedFile staged) {
    final path = staged.path;
    if (path.isEmpty || !p.isAbsolute(path) || p.normalize(path) != path) {
      return false;
    }
    return RestoreGeneratedNameValidator.isStageFileName(
      p.basename(path),
      maximumStemLength: 128,
    );
  }

  /// Keeps receipt identity checks identical for handle and snapshot reads.
  bool _hasValidReceiptMetadata(VerifiedStagedFile staged) {
    return staged.length >= 0 &&
        _hasValidReceiptPath(staged) &&
        RegExp(r'^[0-9a-f]{64}$').hasMatch(staged.sha256);
  }

  /// Hard ceiling for in-memory snapshots, independent of caller input.
  ///
  /// Larger artifacts must be consumed through [openVerified] or a future
  /// streaming consumer rather than accumulated in memory.
  static const int maximumInMemorySnapshotBytes = 16 * 1024 * 1024;

  /// Inspects a regular file through one open handle without loading it all
  /// into memory. The path check is a best-effort guard; Dart does not expose
  /// portable O_NOFOLLOW or descriptor-relative opens.
  Future<_InspectedStagedFile> _inspectRegularFile(
    File file, {
    required int expectedLength,
    required String expectedSha256,
  }) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Staged artifact must be a regular file.',
        file.path,
      );
    }
    final handle = await file.open(mode: FileMode.read);
    try {
      final sink = Sha256().newHashSink();
      var length = 0;
      await handle.setPosition(0);
      while (true) {
        final chunk = await handle.read(64 * 1024);
        if (chunk.isEmpty) break;
        length += chunk.length;
        if (length > expectedLength) {
          throw StateError(
            'Post-copy staged file exceeds the authenticated expected length.',
          );
        }
        sink.add(chunk);
      }
      sink.close();
      final hash = await sink.hash();
      final digest = hash.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      if (length != expectedLength || digest != expectedSha256) {
        throw StateError(
          'Post-copy staged file does not match the authenticated length and digest.',
        );
      }
      return _InspectedStagedFile(length: length, sha256: digest);
    } finally {
      await handle.close();
    }
  }

  Future<VerifiedStagedFile> stage({
    required File source,
    required Directory destinationDirectory,
    required String stagingFileName,
    required String expectedSha256,
    required int expectedLength,
  }) async {
    if (!RestoreGeneratedNameValidator.isStageFileName(
          stagingFileName,
          maximumStemLength: 128,
        ) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha256) ||
        expectedLength < 0) {
      throw ArgumentError(
          'Invalid staged-file identity or expected integrity values.');
    }
    final sourceType = await FileSystemEntity.type(
      source.path,
      followLinks: false,
    );
    final directoryType = await FileSystemEntity.type(
      destinationDirectory.path,
      followLinks: false,
    );
    if (sourceType != FileSystemEntityType.file ||
        directoryType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Source must be a regular file and destination must be a real directory.',
      );
    }
    final destination =
        File(p.join(destinationDirectory.absolute.path, stagingFileName));
    final destinationType = await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );
    if (destinationType != FileSystemEntityType.notFound) {
      throw StateError(
          'Staging destination already exists. Preserve it and rescan.');
    }

    // Open the source once and hash the exact byte stream copied into staging.
    // This avoids hashing one path read and then copying a second, potentially
    // different read of that path. Dart does not expose portable O_NOFOLLOW or
    // descriptor-relative opens, so the earlier path type check is not a
    // race-free symlink defense.
    final input = await source.open(mode: FileMode.read);
    RandomAccessFile? output;
    var copiedLength = 0;
    final copiedHashSink = Sha256().newHashSink();
    try {
      final openedSourceLength = await input.length();
      if (openedSourceLength != expectedLength) {
        throw StateError(
          'Source length does not match the authenticated expectation.',
        );
      }
      await input.setPosition(0);
      final stagedOutput = await openExclusiveFileForWrite(destination);
      output = stagedOutput;
      while (true) {
        final chunk = await input.read(64 * 1024);
        if (chunk.isEmpty) break;
        copiedLength += chunk.length;
        if (copiedLength > expectedLength) {
          throw StateError(
            'Source grew beyond the authenticated expected length during staging.',
          );
        }
        copiedHashSink.add(chunk);
        await stagedOutput.writeFrom(chunk);
      }
      await stagedOutput.flush();
      if (copiedLength != expectedLength) {
        throw StateError(
          'Copied source length does not match the authenticated expectation.',
        );
      }
      copiedHashSink.close();
      final copiedHash = await copiedHashSink.hash();
      final copiedDigest = copiedHash.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      if (copiedDigest != expectedSha256) {
        throw StateError(
          'Source bytes changed or do not match the authenticated expectation.',
        );
      }
    } catch (_) {
      // A partial staged file is preserved as evidence. It is never promoted.
      rethrow;
    } finally {
      try {
        await output?.close();
      } finally {
        await input.close();
      }
    }

    final inspected = await _inspectRegularFile(
      destination,
      expectedLength: expectedLength,
      expectedSha256: expectedSha256,
    );
    return VerifiedStagedFile._(
      path: p.normalize(destination.absolute.path),
      length: inspected.length,
      sha256: inspected.sha256,
    );
  }

  /// Revalidates and returns the exact open file handle that was hashed.
  /// Callers should read from this handle rather than reopening [staged.path],
  /// so ordinary path replacement after verification cannot redirect the
  /// already-open handle. The caller owns the returned handle and must close
  /// it. Dart still cannot guarantee O_NOFOLLOW at open time or eliminate the
  /// path-check/open race.
  Future<RandomAccessFile> openVerified(VerifiedStagedFile staged) async {
    if (!_hasValidReceiptMetadata(staged)) {
      throw ArgumentError('Invalid staged-file receipt.');
    }
    final file = File(staged.path);
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Staged artifact must remain a regular file.',
        file.path,
      );
    }
    final handle = await file.open(mode: FileMode.read);
    var keepOpen = false;
    try {
      final sink = Sha256().newHashSink();
      var length = 0;
      await handle.setPosition(0);
      while (true) {
        final chunk = await handle.read(64 * 1024);
        if (chunk.isEmpty) break;
        length += chunk.length;
        if (length > staged.length) {
          throw StateError('Staged file exceeds its verified receipt length.');
        }
        sink.add(chunk);
      }
      sink.close();
      final hash = await sink.hash();
      final digest = hash.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      if (length != staged.length || digest != staged.sha256) {
        throw StateError(
          'Staged file no longer matches its verified receipt. Preserve it for review.',
        );
      }
      await handle.setPosition(0);
      keepOpen = true;
      return handle;
    } finally {
      if (!keepOpen) await handle.close();
    }
  }

  /// Reads a bounded, verified snapshot into memory.
  ///
  /// Unlike returning a file handle, this gives the caller an immutable byte
  /// snapshot that cannot be redirected by later path replacement or changed
  /// by later writes to the staged file. The explicit bound prevents accidental
  /// unbounded memory use. Use [openVerified] for large files, understanding
  /// that a returned handle can still observe later writes to the same inode.
  Future<List<int>> readVerifiedBytes(
    VerifiedStagedFile staged, {
    required int maximumBytes,
  }) async {
    if (maximumBytes < 0 ||
        maximumBytes > maximumInMemorySnapshotBytes ||
        !_hasValidReceiptMetadata(staged) ||
        staged.length > maximumBytes) {
      throw ArgumentError(
        'Staged artifact exceeds the permitted in-memory bound or has an invalid receipt.',
      );
    }
    final file = File(staged.path);
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Staged artifact must remain a regular file.',
        file.path,
      );
    }
    final handle = await file.open(mode: FileMode.read);
    try {
      final builder = BytesBuilder(copy: false);
      final sink = Sha256().newHashSink();
      var length = 0;
      await handle.setPosition(0);
      while (true) {
        final chunk = await handle.read(64 * 1024);
        if (chunk.isEmpty) break;
        length += chunk.length;
        if (length > staged.length || length > maximumBytes) {
          throw StateError(
              'Staged file exceeds its verified receipt or read bound.');
        }
        builder.add(chunk);
        sink.add(chunk);
      }
      sink.close();
      final hash = await sink.hash();
      final digest = hash.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      if (length != staged.length || digest != staged.sha256) {
        throw StateError(
          'Staged file no longer matches its verified receipt. Preserve it for review.',
        );
      }
      return List<int>.unmodifiable(builder.takeBytes());
    } finally {
      await handle.close();
    }
  }

  /// Revalidates a staged artifact. Prefer [openVerified] when the caller is
  /// about to consume the bytes, and use its returned handle for that read.
  Future<void> verify(VerifiedStagedFile staged) async {
    final handle = await openVerified(staged);
    await handle.close();
  }
}
