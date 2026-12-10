import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../profiles/profile_id.dart';
import 'profile_database.dart';
import 'finance_schema.dart';
import 'profile_database_operation_gate.dart';

/// Validates an opaque profile identifier before it is used in a file name.
/// The allow-list prevents path separators, traversal segments and platform
/// special characters from escaping the database directory.
void validateProfileDatabaseId(String profileId) {
  final match = RegExp(r'^[A-Za-z0-9_-]{1,128}').firstMatch(profileId);
  if (match == null || match.end != profileId.length) {
    throw FormatException('Invalid profile database identifier.');
  }
}

void validateSqlCipherIntegrityResults({
  required List<Map<String, Object?>> integrityCheckRows,
  required List<Map<String, Object?>> foreignKeyCheckRows,
}) {
  // A healthy SQLite integrity_check returns one row containing "ok".
  // Corruption can produce multiple rows; never accept only the first.
  final isHealthy = integrityCheckRows.length == 1 &&
      integrityCheckRows.single.length == 1 &&
      integrityCheckRows.single['integrity_check'] == 'ok';
  if (!isHealthy) {
    throw StateError('SQLCipher database integrity check failed.');
  }
  if (foreignKeyCheckRows.isNotEmpty) {
    throw StateError(
      'SQLCipher database contains foreign-key integrity violations.',
    );
  }
}


/// Structural state of a canonical SQLCipher database and its restore files.
/// It is not evidence that any candidate is authentic or usable.
enum RestoreDatabaseArtifactLayout {
  clean,
  targetAndStage,
  targetAndRollback,
  targetAndStageAndRollback,
  targetMissingWithStage,
  targetMissingWithRollback,
  targetMissingWithStageAndRollback,
  sidecarsOnly,
  ambiguous,
}

/// Structural snapshot only. It does not authenticate, open, promote, rename,
/// or delete any candidate database. A non-clean layout always requires
/// profile-key authentication and integrity verification before any recovery.
class RestoreDatabaseArtifactLayoutSnapshot {
  const RestoreDatabaseArtifactLayoutSnapshot({
    required this.profileId,
    required this.layout,
    required this.targetPresent,
    required this.stagePresent,
    required this.rollbackPresent,
    required this.stageSidecars,
    required this.rollbackSidecars,
    required this.unrecognizedNames,
    required this.nonRegularNames,
  });

  final ProfileId profileId;
  final RestoreDatabaseArtifactLayout layout;
  final bool targetPresent;
  final bool stagePresent;
  final bool rollbackPresent;
  final List<String> stageSidecars;
  final List<String> rollbackSidecars;
  final List<String> unrecognizedNames;
  final List<String> nonRegularNames;

  bool get requiresManualReview =>
      layout != RestoreDatabaseArtifactLayout.clean;
}

/// Read-only inventory entry for a file-level interrupted SQLCipher restore.
/// Artifact names are relative labels only; absolute database paths are never
/// exposed to presentation code.
class RestoreDatabaseFileArtifact {
  const RestoreDatabaseFileArtifact({
    required this.profileId,
    required this.artifactNames,
  });

  final ProfileId profileId;
  final List<String> artifactNames;

  bool get hasArtifacts => artifactNames.isNotEmpty;
}

/// SQLCipher-backed, one-file-per-profile database factory for Android and iOS.
/// The profile ID is opaque; no profile name is used in the file path.
class SqlCipherProfileDatabaseFactory implements ProfileDatabaseFactory {
  static const schemaVersion = FinanceSchema.version;
  static const _metadataTable = 'mmm_profile_metadata';

  /// Number of currently registered native database handles.
  int get openHandlesCount => _openHandles.length;

  final Map<String, SqlCipherProfileDatabaseHandle> _openHandles = {};
  final Map<String, Future<ProfileDatabaseHandle>> _openingHandles = {};
  final Set<String> _mutatingProfiles = {};
  final Map<String, Future<void>> _profileMutations = {};
  bool _closingAll = false;
  Future<void>? _closeAllOperation;

  Future<String> _databasePath(ProfileId id) async {
    validateProfileDatabaseId(id.value);
    final root = await cipher.getDatabasesPath();
    return p.join(root, 'p_${id.value}.db');
  }

  /// Lists interrupted file-level restore artifacts without following links
  /// or changing any file. Includes stage/rollback files and their SQLite
    /// sidecars, even when the entry is a symlink or special filesystem object.
  /// Kept separate from the plugin path lookup so filesystem behavior can be
  /// tested with temporary directories.
  static Future<List<RestoreDatabaseFileArtifact>>
      inspectSqlCipherRestoreArtifactsInDirectory(Directory root) async {
  final rootType = await FileSystemEntity.type(
    root.path,
    followLinks: false,
  );
  if (rootType == FileSystemEntityType.notFound) return const [];
  if (rootType != FileSystemEntityType.directory) {
    throw FileSystemException(
      'Database directory is not a real directory.',
      root.path,
    );
  }

  final artifactsByProfile = <String, Set<String>>{};
  // Include unknown restore-shaped suffixes so they cannot bypass manual
  // review or the profile-open safety gate.
  final pattern = RegExp(
    r'^p_([A-Za-z0-9_-]{1,128})\.db\.restore-(.+)$',
  );
  await for (final entity in root.list(followLinks: false)) {
    final name = p.basename(entity.path);
    final match = pattern.firstMatch(name);
    if (match == null) continue;
    final profileId = match.group(1)!;
    artifactsByProfile.putIfAbsent(profileId, () => <String>{}).add(name);
  }

  final result = artifactsByProfile.entries
      .map((entry) => RestoreDatabaseFileArtifact(
            profileId: ProfileId(entry.key),
            artifactNames: List.unmodifiable(entry.value.toList()..sort()),
          ))
      .toList()
    ..sort((a, b) => a.profileId.value.compareTo(b.profileId.value));
  return List.unmodifiable(result);
}

  /// Classifies the canonical database and its known restore artifacts
  /// without following links or changing filesystem state. This is only a
  /// structural layout classification: file existence never proves that a
  /// SQLCipher candidate is complete, authentic, or belongs to [profileId].
  static Future<RestoreDatabaseArtifactLayoutSnapshot>
      inspectSqlCipherRestoreLayoutInDirectory(
    Directory root,
    ProfileId profileId,
  ) async {
    validateProfileDatabaseId(profileId.value);
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) {
      return RestoreDatabaseArtifactLayoutSnapshot(
        profileId: profileId,
        layout: RestoreDatabaseArtifactLayout.clean,
        targetPresent: false,
        stagePresent: false,
        rollbackPresent: false,
        stageSidecars: const [],
        rollbackSidecars: const [],
        unrecognizedNames: const [],
        nonRegularNames: const [],
      );
    }
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }

    final targetName = 'p_${profileId.value}.db';
    final stageName = '$targetName.restore-stage';
    final rollbackName = '$targetName.restore-rollback';
    final stageSidecarNames = <String>[
      '$stageName-wal',
      '$stageName-shm',
      '$stageName-journal',
    ];
    final rollbackSidecarNames = <String>[
      '$rollbackName-wal',
      '$rollbackName-shm',
      '$rollbackName-journal',
    ];
    final expectedNames = <String>{
      targetName,
      stageName,
      rollbackName,
      ...stageSidecarNames,
      ...rollbackSidecarNames,
    };
    final entries = <String, FileSystemEntityType>{};
    final unrecognized = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name != targetName && !name.startsWith('$targetName.restore-')) {
        continue;
      }
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );
      entries[name] = type;
      if (!expectedNames.contains(name)) unrecognized.add(name);
    }

    final nonRegular = entries.entries
        .where((entry) => entry.value != FileSystemEntityType.file)
        .map((entry) => entry.key)
        .toList()
      ..sort();
    final target = entries.containsKey(targetName);
    final stage = entries.containsKey(stageName);
    final rollback = entries.containsKey(rollbackName);
    final stageSidecars = stageSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();
    final rollbackSidecars = rollbackSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();

    late final RestoreDatabaseArtifactLayout layout;
    if (unrecognized.isNotEmpty || nonRegular.isNotEmpty) {
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    } else if (!stage && !rollback &&
        stageSidecars.isEmpty && rollbackSidecars.isEmpty) {
      layout = RestoreDatabaseArtifactLayout.clean;
    } else if (!stage && !rollback &&
        (stageSidecars.isNotEmpty || rollbackSidecars.isNotEmpty)) {
      layout = RestoreDatabaseArtifactLayout.sidecarsOnly;
    } else if (target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndStageAndRollback;
    } else if (!target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStageAndRollback;
    } else if (target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetAndStage;
    } else if (target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndRollback;
    } else if (!target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStage;
    } else if (!target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithRollback;
    } else {
      // Any remaining known-artifact combination is represented by one of
      // the explicit target-present or target-missing states above.
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    }

    return RestoreDatabaseArtifactLayoutSnapshot(
      profileId: profileId,
      layout: layout,
      targetPresent: target,
      stagePresent: stage,
      rollbackPresent: rollback,
      stageSidecars: List.unmodifiable(stageSidecars),
      rollbackSidecars: List.unmodifiable(rollbackSidecars),
      unrecognizedNames: List.unmodifiable(unrecognized..sort()),
      nonRegularNames: List.unmodifiable(nonRegular),
    );
  }

  Future<List<RestoreDatabaseFileArtifact>> inspectRestoreArtifacts() async {
    final rootPath = await cipher.getDatabasesPath();
    return SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
      Directory(rootPath),
    );
  }

  Future<List<String>> _restoreArtifactNamesForProfile(
    ProfileId profileId,
  ) async {
    final targetPath = await _databasePath(profileId);
    final root = Directory(p.dirname(targetPath));
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) return const [];
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }
    final prefix = '${p.basename(targetPath)}.restore-';
    final names = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name.startsWith(prefix)) names.add(name);
    }
    names.sort();
    return names;
  }

  Future<void> _ensureNoInterruptedRestoreArtifacts(
    ProfileId profileId,
  ) async {
    final artifacts = await _restoreArtifactNamesForProfile(profileId);
    if (artifacts.isNotEmpty) {
      throw StateError(
        'Profile database has interrupted restore artifacts and is blocked '
        'until manual recovery review: ${artifacts.join(', ')}',
      );
    }
  }

  String _password(List<int> key) {
    if (key.length != 32) {
      throw ArgumentError.value(key.length, 'databaseKey.length',
          'A 256-bit profile key is required.');
    }
    // SQLCipher accepts a passphrase string. Base64 encodes all 256 random bits
    // without lossy conversion; it is not a human-selected password.
    return base64UrlEncode(key);
  }

  @override
  Future<ProfileDatabaseHandle> open(
    ProfileId profileId,
    List<int> databaseKey,
  ) {
    if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
      return Future.error(
          StateError('Profile database is undergoing a lifecycle operation.'));
    }
    final existing = _openHandles[profileId.value];
    if (existing != null) {
      assertProfileOwnership(requested: profileId, handle: existing);
      return Future.value(existing);
    }

    // sqflite calls are asynchronous. Without an in-flight guard, two callers
    // can both observe an empty handle map and open two connections for the
    // same profile. Share one opening future per profile instead.
    final pending = _openingHandles[profileId.value];
    if (pending != null) return pending;

    final opening = _openAndRegister(profileId, List<int>.from(databaseKey));
    _openingHandles[profileId.value] = opening;
    return opening.whenComplete(() {
      if (identical(_openingHandles[profileId.value], opening)) {
        _openingHandles.remove(profileId.value);
      }
    });
  }

  Future<ProfileDatabaseHandle> _openAndRegister(
    ProfileId profileId,
    List<int> databaseKey,
  ) async {
    try {
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (!await File(path).exists()) {
        throw StateError('No database file exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      late final SqlCipherProfileDatabaseHandle handle;
      handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {
        if (identical(_openHandles[profileId.value], handle)) {
          _openHandles.remove(profileId.value);
        }
      });
      try {
        await handle.verifyIntegrity();
        if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
          throw StateError(
              'Database opening was cancelled by a lifecycle operation.');
        }
        _openHandles[profileId.value] = handle;
        return handle;
      } catch (_) {
        await db.close();
        rethrow;
      }
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  @override
  Future<void> createEmpty(ProfileId profileId, List<int> databaseKey) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* A failed open leaves no live handle. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await File(path).exists()) {
        throw StateError('A database file already exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onCreate: (database, version) async {
          await FinanceSchema.create(database, profileId.value);
        },
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      final handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {});
      try {
        await handle.verifyIntegrity();
      } finally {
        await handle.close();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  @override
  Future<void> delete(ProfileId profileId) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* Continue deleting after failed open. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      await cipher.deleteDatabase(await _databasePath(profileId));
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exports a profile database file only when its SQLCipher connection is
  /// closed. The caller must first close the profile session and stop all
  /// writers. This copies the already-encrypted SQLCipher file byte-for-byte.
  ///
  /// This is a database-file primitive, not a complete application backup.
  Future<void> exportClosedEncryptedDatabase({
    required ProfileId profileId,
    required String destinationPath,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile database session before export.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final sourcePath = await _databasePath(profileId);
      final source = File(sourcePath);
      if (!await source.exists()) {
        throw StateError('No database file exists for this profile.');
      }
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final sidecar = File('$sourcePath$suffix');
        if (await sidecar.exists() && await sidecar.length() > 0) {
          throw StateError(
              'Database sidecar is not empty. Reopen and close the database cleanly before export.');
        }
      }
      final destination = File(destinationPath);
      if (await destination.exists()) {
        throw StateError('Export destination already exists.');
      }
      await destination.parent.create(recursive: true);
      final temporary = File('$destinationPath.tmp');
      try {
        await source.copy(temporary.path);
        if (await temporary.length() != await source.length()) {
          throw StateError(
              'Encrypted database export size verification failed.');
        }
        await temporary.rename(destination.path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Restores a byte-for-byte SQLCipher database file after validating it with
  /// the supplied profile key and embedded profile metadata. Existing target
  /// databases are preserved as a rollback file until the staged DB verifies.
  Future<void> restoreEncryptedDatabase({
    required ProfileId profileId,
    required String sourcePath,
    required List<int> databaseKey,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile session before restore.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    // A failed native close leaves ownership of the staged/replacement file
    // uncertain. Preserve recovery artifacts rather than unlinking or renaming
    // a database that may still be held by an open SQLCipher connection.
    var preserveStageForRecovery = false;
    var preserveReplacementAndRollback = false;
    try {
      if (databaseKey.length != 32) {
        throw ArgumentError('A 256-bit profile database key is required.');
      }
      final source = File(sourcePath);
      if (!await source.exists() || await source.length() == 0) {
        throw StateError('Encrypted database source is missing or empty.');
      }
      final targetPath = await _databasePath(profileId);
      final target = File(targetPath);
      final stage = File('$targetPath.restore-stage');
      final rollback = File('$targetPath.restore-rollback');
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await stage.exists() || await rollback.exists()) {
        throw StateError(
            'A previous interrupted restore needs manual recovery.');
      }
      await target.parent.create(recursive: true);
      try {
        await source.copy(stage.path);
        // Verify key, SQLCipher integrity, and the embedded profile ID before
        // touching the current database.
        final probe = await cipher.openDatabase(
          stage.path,
          password: _password(databaseKey),
          version: schemaVersion,
        );
        try {
          final integrity = await probe.rawQuery('PRAGMA integrity_check');
          final foreignKeys = await probe.rawQuery('PRAGMA foreign_key_check');
          validateSqlCipherIntegrityResults(
            integrityCheckRows: integrity,
            foreignKeyCheckRows: foreignKeys,
          );
          final metadata = await probe.query(
            _metadataTable,
            columns: ['profile_id'],
            limit: 1,
          );
          if (metadata.length != 1 ||
              metadata.first['profile_id'] != profileId.value) {
            throw StateError(
                'Restored database belongs to a different profile.');
          }
        } finally {
          try {
            await probe.close();
          } catch (_) {
            preserveStageForRecovery = true;
            rethrow;
          }
        }
        if (await target.exists()) await target.rename(rollback.path);
        try {
          await stage.rename(target.path);
          // Verify the replacement directly while the profile lifecycle guard
          // is held. Calling open() here would correctly reject the operation.
          final verified = await cipher.openDatabase(
            target.path,
            password: _password(databaseKey),
            version: schemaVersion,
          );
          try {
            final integrity = await verified.rawQuery('PRAGMA integrity_check');
            final foreignKeys =
                await verified.rawQuery('PRAGMA foreign_key_check');
            validateSqlCipherIntegrityResults(
              integrityCheckRows: integrity,
              foreignKeyCheckRows: foreignKeys,
            );
            final metadata = await verified.query(
              _metadataTable,
              columns: ['profile_id'],
              limit: 1,
            );
            if (metadata.length != 1 ||
                metadata.first['profile_id'] != profileId.value) {
              throw StateError('Restored database failed final verification.');
            }
          } finally {
            try {
              await verified.close();
            } catch (_) {
              preserveReplacementAndRollback = true;
              rethrow;
            }
          }
          if (await rollback.exists()) await rollback.delete();
        } catch (_) {
          if (preserveReplacementAndRollback) {
            // Do not unlink/rename a replacement while its native connection
            // may still be open. Keep both target and rollback for recovery.
            throw StateError(
              'Restored database verification connection could not be closed. '
              'The replacement and rollback files were preserved for manual recovery.',
            );
          }
          final failed = File(target.path);
          if (await failed.exists()) await failed.delete();
          if (await rollback.exists()) await rollback.rename(target.path);
          rethrow;
        }
      } finally {
        if (!preserveStageForRecovery && await stage.exists()) {
          await stage.delete();
        }
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exposes the opaque profile database path to the recovery verifier only.
  /// Callers must not persist or display this path.
  Future<String> databaseFilePathForRecovery(ProfileId profileId) async {
    return _databasePath(profileId);
  }

  /// Returns whether this profile currently has a database file.
  Future<bool> databaseFileExists(ProfileId profileId) async {
    return File(await _databasePath(profileId)).exists();
  }

  Future<void> closeAll() {
    final active = _closeAllOperation;
    if (active != null) return active;
    final operation = _closeAllAndWaitForOpening();
    _closeAllOperation = operation;
    return operation.whenComplete(() {
      if (identical(_closeAllOperation, operation)) _closeAllOperation = null;
    });
  }

  Future<void> _closeAllAndWaitForOpening() async {
    _closingAll = true;
    try {
      // Prevent a pending native open from registering a new live handle after
      // the lock operation has already taken its snapshot of open handles.
      final opening = _openingHandles.values.toList(growable: false);
      for (final future in opening) {
        try {
          await future;
        } catch (_) {/* Failed/cancelled opens own no handle. */}
      }
      final mutations = _profileMutations.values.toList(growable: false);
      for (final future in mutations) {
        try {
          await future;
        } catch (_) {/* Mutation cleanup runs in finally. */}
      }
      // Keep handles registered until their native close succeeds. Each
      // handle's onClose callback removes only that exact registered instance;
      // failed closes therefore remain discoverable for a later closeAll retry.
      final handles = _openHandles.entries.toList(growable: false);
      Object? firstError;
      for (final entry in handles) {
        final handle = entry.value;
        try {
          await handle.close();
          if (identical(_openHandles[entry.key], handle)) {
            _openHandles.remove(entry.key);
          }
        } catch (error) {
          firstError ??= error;
        }
      }
      if (firstError != null) {
        throw StateError(
            'One or more profile databases could not be closed: $firstError');
      }
    } finally {
      _closingAll = false;
    }
  }
}

class SqlCipherProfileDatabaseHandle implements ProfileDatabaseHandle {
  SqlCipherProfileDatabaseHandle._(
      this.ownerProfileId, this._database, this._onClose);

  final void Function() _onClose;

  @override
  final ProfileId ownerProfileId;
  final cipher.Database _database;
  final ProfileDatabaseOperationGate _operationGate =
      ProfileDatabaseOperationGate();

  @override
  Future<void> verifyIntegrity() => _operationGate.run(() async {
        final integrityRows =
            await _database.rawQuery('PRAGMA integrity_check');
        final foreignKeyRows =
            await _database.rawQuery('PRAGMA foreign_key_check');
        validateSqlCipherIntegrityResults(
          integrityCheckRows: integrityRows,
          foreignKeyCheckRows: foreignKeyRows,
        );
        final metadata = await _database.query(
          'mmm_profile_metadata',
          columns: ['profile_id'],
          limit: 1,
        );
        if (metadata.length != 1 ||
            metadata.first['profile_id'] != ownerProfileId.value) {
          throw StateError('Database belongs to a different profile.');
        }
      });

  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _operationGate.run(() => _database.insert(table, values));

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _operationGate.run(() => _database.query(
            table,
            columns: columns,
            where: where,
            whereArgs: whereArgs,
            orderBy: orderBy,
            limit: limit,
          ));

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () =>
            _database.update(table, values, where: where, whereArgs: whereArgs),
      );

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () => _database.delete(table, where: where, whereArgs: whereArgs),
      );

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.execute(sql, arguments));

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.rawQuery(sql, arguments));

  @override
  Future<T> transaction<T>(
    Future<T> Function(ProfileDatabaseHandle txn) action,
  ) =>
      _operationGate.run(() => _database.transaction((txn) async {
            final adapter = _TransactionHandle(ownerProfileId, txn);
            return action(adapter);
          }));

  @override
  Future<void> close() => _operationGate.close(() async {
        await _database.close();
        _onClose();
      });
}

class _TransactionHandle implements ProfileDatabaseHandle {
  _TransactionHandle(this.ownerProfileId, this._txn);

  @override
  final ProfileId ownerProfileId;
  final cipher.Transaction _txn;

  @override
  Future<void> close() async {}
  @override
  Future<void> verifyIntegrity() async {}
  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _txn.insert(table, values);
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _txn.query(table,
          columns: columns,
          where: where,
          whereArgs: whereArgs,
          orderBy: orderBy,
          limit: limit);
  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.update(table, values, where: where, whereArgs: whereArgs);
  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.delete(table, where: where, whereArgs: whereArgs);
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _txn.execute(sql, arguments);
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _txn.rawQuery(sql, arguments);
  @override
  Future<T> transaction<T>(
          Future<T> Function(ProfileDatabaseHandle txn) action) =>
      throw UnsupportedError('Nested transactions are not supported.');
}
).hasMatch(profileId)) {
    throw FormatException('Invalid profile database identifier.');
  }
}
/// Validates SQLite's structural and relational integrity diagnostics.
void validateSqlCipherIntegrityResults({
  required List<Map<String, Object?>> integrityCheckRows,
  required List<Map<String, Object?>> foreignKeyCheckRows,
}) {
  // A healthy SQLite integrity_check returns one row containing "ok".
  // Corruption can produce multiple rows; never accept only the first.
  final isHealthy = integrityCheckRows.length == 1 &&
      integrityCheckRows.single.length == 1 &&
      integrityCheckRows.single['integrity_check'] == 'ok';
  if (!isHealthy) {
    throw StateError('SQLCipher database integrity check failed.');
  }
  if (foreignKeyCheckRows.isNotEmpty) {
    throw StateError(
      'SQLCipher database contains foreign-key integrity violations.',
    );
  }
}


/// Structural state of a canonical SQLCipher database and its restore files.
/// It is not evidence that any candidate is authentic or usable.
enum RestoreDatabaseArtifactLayout {
  clean,
  targetAndStage,
  targetAndRollback,
  targetAndStageAndRollback,
  targetMissingWithStage,
  targetMissingWithRollback,
  targetMissingWithStageAndRollback,
  sidecarsOnly,
  ambiguous,
}

/// Structural snapshot only. It does not authenticate, open, promote, rename,
/// or delete any candidate database. A non-clean layout always requires
/// profile-key authentication and integrity verification before any recovery.
class RestoreDatabaseArtifactLayoutSnapshot {
  const RestoreDatabaseArtifactLayoutSnapshot({
    required this.profileId,
    required this.layout,
    required this.targetPresent,
    required this.stagePresent,
    required this.rollbackPresent,
    required this.stageSidecars,
    required this.rollbackSidecars,
    required this.unrecognizedNames,
    required this.nonRegularNames,
  });

  final ProfileId profileId;
  final RestoreDatabaseArtifactLayout layout;
  final bool targetPresent;
  final bool stagePresent;
  final bool rollbackPresent;
  final List<String> stageSidecars;
  final List<String> rollbackSidecars;
  final List<String> unrecognizedNames;
  final List<String> nonRegularNames;

  bool get requiresManualReview =>
      layout != RestoreDatabaseArtifactLayout.clean;
}

/// Read-only inventory entry for a file-level interrupted SQLCipher restore.
/// Artifact names are relative labels only; absolute database paths are never
/// exposed to presentation code.
class RestoreDatabaseFileArtifact {
  const RestoreDatabaseFileArtifact({
    required this.profileId,
    required this.artifactNames,
  });

  final ProfileId profileId;
  final List<String> artifactNames;

  bool get hasArtifacts => artifactNames.isNotEmpty;
}

/// SQLCipher-backed, one-file-per-profile database factory for Android and iOS.
/// The profile ID is opaque; no profile name is used in the file path.
class SqlCipherProfileDatabaseFactory implements ProfileDatabaseFactory {
  static const schemaVersion = FinanceSchema.version;
  static const _metadataTable = 'mmm_profile_metadata';

  /// Number of currently registered native database handles.
  int get openHandlesCount => _openHandles.length;

  final Map<String, SqlCipherProfileDatabaseHandle> _openHandles = {};
  final Map<String, Future<ProfileDatabaseHandle>> _openingHandles = {};
  final Set<String> _mutatingProfiles = {};
  final Map<String, Future<void>> _profileMutations = {};
  bool _closingAll = false;
  Future<void>? _closeAllOperation;

  Future<String> _databasePath(ProfileId id) async {
    final root = await cipher.getDatabasesPath();
    return p.join(root, 'p_${id.value}.db');
  }

  /// Lists interrupted file-level restore artifacts without following links
  /// or changing any file. Includes stage/rollback files and their SQLite
    /// sidecars, even when the entry is a symlink or special filesystem object.
  /// Kept separate from the plugin path lookup so filesystem behavior can be
  /// tested with temporary directories.
  static Future<List<RestoreDatabaseFileArtifact>>
      inspectSqlCipherRestoreArtifactsInDirectory(Directory root) async {
  final rootType = await FileSystemEntity.type(
    root.path,
    followLinks: false,
  );
  if (rootType == FileSystemEntityType.notFound) return const [];
  if (rootType != FileSystemEntityType.directory) {
    throw FileSystemException(
      'Database directory is not a real directory.',
      root.path,
    );
  }

  final artifactsByProfile = <String, Set<String>>{};
  // Include unknown restore-shaped suffixes so they cannot bypass manual
  // review or the profile-open safety gate.
  final pattern = RegExp(
    r'^p_([A-Za-z0-9_-]{1,128})\\.db\\.restore-(.+)$',
  );
  await for (final entity in root.list(followLinks: false)) {
    final name = p.basename(entity.path);
    final match = pattern.firstMatch(name);
    if (match == null) continue;
    final profileId = match.group(1)!;
    artifactsByProfile.putIfAbsent(profileId, () => <String>{}).add(name);
  }

  final result = artifactsByProfile.entries
      .map((entry) => RestoreDatabaseFileArtifact(
            profileId: ProfileId(entry.key),
            artifactNames: List.unmodifiable(entry.value.toList()..sort()),
          ))
      .toList()
    ..sort((a, b) => a.profileId.value.compareTo(b.profileId.value));
  return List.unmodifiable(result);
}

  /// Classifies the canonical database and its known restore artifacts
  /// without following links or changing filesystem state. This is only a
  /// structural layout classification: file existence never proves that a
  /// SQLCipher candidate is complete, authentic, or belongs to [profileId].
  static Future<RestoreDatabaseArtifactLayoutSnapshot>
      inspectSqlCipherRestoreLayoutInDirectory(
    Directory root,
    ProfileId profileId,
  ) async {
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) {
      return RestoreDatabaseArtifactLayoutSnapshot(
        profileId: profileId,
        layout: RestoreDatabaseArtifactLayout.clean,
        targetPresent: false,
        stagePresent: false,
        rollbackPresent: false,
        stageSidecars: const [],
        rollbackSidecars: const [],
        unrecognizedNames: const [],
        nonRegularNames: const [],
      );
    }
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }

    final targetName = 'p_${profileId.value}.db';
    final stageName = '$targetName.restore-stage';
    final rollbackName = '$targetName.restore-rollback';
    final stageSidecarNames = <String>[
      '$stageName-wal',
      '$stageName-shm',
      '$stageName-journal',
    ];
    final rollbackSidecarNames = <String>[
      '$rollbackName-wal',
      '$rollbackName-shm',
      '$rollbackName-journal',
    ];
    final expectedNames = <String>{
      targetName,
      stageName,
      rollbackName,
      ...stageSidecarNames,
      ...rollbackSidecarNames,
    };
    final entries = <String, FileSystemEntityType>{};
    final unrecognized = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name != targetName && !name.startsWith('$targetName.restore-')) {
        continue;
      }
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );
      entries[name] = type;
      if (!expectedNames.contains(name)) unrecognized.add(name);
    }

    final nonRegular = entries.entries
        .where((entry) => entry.value != FileSystemEntityType.file)
        .map((entry) => entry.key)
        .toList()
      ..sort();
    final target = entries.containsKey(targetName);
    final stage = entries.containsKey(stageName);
    final rollback = entries.containsKey(rollbackName);
    final stageSidecars = stageSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();
    final rollbackSidecars = rollbackSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();

    late final RestoreDatabaseArtifactLayout layout;
    if (unrecognized.isNotEmpty || nonRegular.isNotEmpty) {
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    } else if (!stage && !rollback &&
        stageSidecars.isEmpty && rollbackSidecars.isEmpty) {
      layout = RestoreDatabaseArtifactLayout.clean;
    } else if (!stage && !rollback &&
        (stageSidecars.isNotEmpty || rollbackSidecars.isNotEmpty)) {
      layout = RestoreDatabaseArtifactLayout.sidecarsOnly;
    } else if (target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndStageAndRollback;
    } else if (!target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStageAndRollback;
    } else if (target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetAndStage;
    } else if (target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndRollback;
    } else if (!target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStage;
    } else if (!target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithRollback;
    } else {
      // Any remaining known-artifact combination is represented by one of
      // the explicit target-present or target-missing states above.
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    }

    return RestoreDatabaseArtifactLayoutSnapshot(
      profileId: profileId,
      layout: layout,
      targetPresent: target,
      stagePresent: stage,
      rollbackPresent: rollback,
      stageSidecars: List.unmodifiable(stageSidecars),
      rollbackSidecars: List.unmodifiable(rollbackSidecars),
      unrecognizedNames: List.unmodifiable(unrecognized..sort()),
      nonRegularNames: List.unmodifiable(nonRegular),
    );
  }

  Future<List<RestoreDatabaseFileArtifact>> inspectRestoreArtifacts() async {
    final rootPath = await cipher.getDatabasesPath();
    return SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
      Directory(rootPath),
    );
  }

  Future<List<String>> _restoreArtifactNamesForProfile(
    ProfileId profileId,
  ) async {
    final targetPath = await _databasePath(profileId);
    final root = Directory(p.dirname(targetPath));
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) return const [];
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }
    final prefix = '${p.basename(targetPath)}.restore-';
    final names = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name.startsWith(prefix)) names.add(name);
    }
    names.sort();
    return names;
  }

  Future<void> _ensureNoInterruptedRestoreArtifacts(
    ProfileId profileId,
  ) async {
    final artifacts = await _restoreArtifactNamesForProfile(profileId);
    if (artifacts.isNotEmpty) {
      throw StateError(
        'Profile database has interrupted restore artifacts and is blocked '
        'until manual recovery review: ${artifacts.join(', ')}',
      );
    }
  }

  String _password(List<int> key) {
    if (key.length != 32) {
      throw ArgumentError.value(key.length, 'databaseKey.length',
          'A 256-bit profile key is required.');
    }
    // SQLCipher accepts a passphrase string. Base64 encodes all 256 random bits
    // without lossy conversion; it is not a human-selected password.
    return base64UrlEncode(key);
  }

  @override
  Future<ProfileDatabaseHandle> open(
    ProfileId profileId,
    List<int> databaseKey,
  ) {
    if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
      return Future.error(
          StateError('Profile database is undergoing a lifecycle operation.'));
    }
    final existing = _openHandles[profileId.value];
    if (existing != null) {
      assertProfileOwnership(requested: profileId, handle: existing);
      return Future.value(existing);
    }

    // sqflite calls are asynchronous. Without an in-flight guard, two callers
    // can both observe an empty handle map and open two connections for the
    // same profile. Share one opening future per profile instead.
    final pending = _openingHandles[profileId.value];
    if (pending != null) return pending;

    final opening = _openAndRegister(profileId, List<int>.from(databaseKey));
    _openingHandles[profileId.value] = opening;
    return opening.whenComplete(() {
      if (identical(_openingHandles[profileId.value], opening)) {
        _openingHandles.remove(profileId.value);
      }
    });
  }

  Future<ProfileDatabaseHandle> _openAndRegister(
    ProfileId profileId,
    List<int> databaseKey,
  ) async {
    try {
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (!await File(path).exists()) {
        throw StateError('No database file exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      late final SqlCipherProfileDatabaseHandle handle;
      handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {
        if (identical(_openHandles[profileId.value], handle)) {
          _openHandles.remove(profileId.value);
        }
      });
      try {
        await handle.verifyIntegrity();
        if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
          throw StateError(
              'Database opening was cancelled by a lifecycle operation.');
        }
        _openHandles[profileId.value] = handle;
        return handle;
      } catch (_) {
        await db.close();
        rethrow;
      }
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  @override
  Future<void> createEmpty(ProfileId profileId, List<int> databaseKey) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* A failed open leaves no live handle. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await File(path).exists()) {
        throw StateError('A database file already exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onCreate: (database, version) async {
          await FinanceSchema.create(database, profileId.value);
        },
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      final handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {});
      try {
        await handle.verifyIntegrity();
      } finally {
        await handle.close();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  @override
  Future<void> delete(ProfileId profileId) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* Continue deleting after failed open. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      await cipher.deleteDatabase(await _databasePath(profileId));
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exports a profile database file only when its SQLCipher connection is
  /// closed. The caller must first close the profile session and stop all
  /// writers. This copies the already-encrypted SQLCipher file byte-for-byte.
  ///
  /// This is a database-file primitive, not a complete application backup.
  Future<void> exportClosedEncryptedDatabase({
    required ProfileId profileId,
    required String destinationPath,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile database session before export.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final sourcePath = await _databasePath(profileId);
      final source = File(sourcePath);
      if (!await source.exists()) {
        throw StateError('No database file exists for this profile.');
      }
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final sidecar = File('$sourcePath$suffix');
        if (await sidecar.exists() && await sidecar.length() > 0) {
          throw StateError(
              'Database sidecar is not empty. Reopen and close the database cleanly before export.');
        }
      }
      final destination = File(destinationPath);
      if (await destination.exists()) {
        throw StateError('Export destination already exists.');
      }
      await destination.parent.create(recursive: true);
      final temporary = File('$destinationPath.tmp');
      try {
        await source.copy(temporary.path);
        if (await temporary.length() != await source.length()) {
          throw StateError(
              'Encrypted database export size verification failed.');
        }
        await temporary.rename(destination.path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Restores a byte-for-byte SQLCipher database file after validating it with
  /// the supplied profile key and embedded profile metadata. Existing target
  /// databases are preserved as a rollback file until the staged DB verifies.
  Future<void> restoreEncryptedDatabase({
    required ProfileId profileId,
    required String sourcePath,
    required List<int> databaseKey,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile session before restore.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    // A failed native close leaves ownership of the staged/replacement file
    // uncertain. Preserve recovery artifacts rather than unlinking or renaming
    // a database that may still be held by an open SQLCipher connection.
    var preserveStageForRecovery = false;
    var preserveReplacementAndRollback = false;
    try {
      if (databaseKey.length != 32) {
        throw ArgumentError('A 256-bit profile database key is required.');
      }
      final source = File(sourcePath);
      if (!await source.exists() || await source.length() == 0) {
        throw StateError('Encrypted database source is missing or empty.');
      }
      final targetPath = await _databasePath(profileId);
      final target = File(targetPath);
      final stage = File('$targetPath.restore-stage');
      final rollback = File('$targetPath.restore-rollback');
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await stage.exists() || await rollback.exists()) {
        throw StateError(
            'A previous interrupted restore needs manual recovery.');
      }
      await target.parent.create(recursive: true);
      try {
        await source.copy(stage.path);
        // Verify key, SQLCipher integrity, and the embedded profile ID before
        // touching the current database.
        final probe = await cipher.openDatabase(
          stage.path,
          password: _password(databaseKey),
          version: schemaVersion,
        );
        try {
          final integrity = await probe.rawQuery('PRAGMA integrity_check');
          final foreignKeys = await probe.rawQuery('PRAGMA foreign_key_check');
          validateSqlCipherIntegrityResults(
            integrityCheckRows: integrity,
            foreignKeyCheckRows: foreignKeys,
          );
          final metadata = await probe.query(
            _metadataTable,
            columns: ['profile_id'],
            limit: 1,
          );
          if (metadata.length != 1 ||
              metadata.first['profile_id'] != profileId.value) {
            throw StateError(
                'Restored database belongs to a different profile.');
          }
        } finally {
          try {
            await probe.close();
          } catch (_) {
            preserveStageForRecovery = true;
            rethrow;
          }
        }
        if (await target.exists()) await target.rename(rollback.path);
        try {
          await stage.rename(target.path);
          // Verify the replacement directly while the profile lifecycle guard
          // is held. Calling open() here would correctly reject the operation.
          final verified = await cipher.openDatabase(
            target.path,
            password: _password(databaseKey),
            version: schemaVersion,
          );
          try {
            final integrity = await verified.rawQuery('PRAGMA integrity_check');
            final foreignKeys =
                await verified.rawQuery('PRAGMA foreign_key_check');
            validateSqlCipherIntegrityResults(
              integrityCheckRows: integrity,
              foreignKeyCheckRows: foreignKeys,
            );
            final metadata = await verified.query(
              _metadataTable,
              columns: ['profile_id'],
              limit: 1,
            );
            if (metadata.length != 1 ||
                metadata.first['profile_id'] != profileId.value) {
              throw StateError('Restored database failed final verification.');
            }
          } finally {
            try {
              await verified.close();
            } catch (_) {
              preserveReplacementAndRollback = true;
              rethrow;
            }
          }
          if (await rollback.exists()) await rollback.delete();
        } catch (_) {
          if (preserveReplacementAndRollback) {
            // Do not unlink/rename a replacement while its native connection
            // may still be open. Keep both target and rollback for recovery.
            throw StateError(
              'Restored database verification connection could not be closed. '
              'The replacement and rollback files were preserved for manual recovery.',
            );
          }
          final failed = File(target.path);
          if (await failed.exists()) await failed.delete();
          if (await rollback.exists()) await rollback.rename(target.path);
          rethrow;
        }
      } finally {
        if (!preserveStageForRecovery && await stage.exists()) {
          await stage.delete();
        }
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exposes the opaque profile database path to the recovery verifier only.
  /// Callers must not persist or display this path.
  Future<String> databaseFilePathForRecovery(ProfileId profileId) async {
    return _databasePath(profileId);
  }

  /// Returns whether this profile currently has a database file.
  Future<bool> databaseFileExists(ProfileId profileId) async {
    return File(await _databasePath(profileId)).exists();
  }

  Future<void> closeAll() {
    final active = _closeAllOperation;
    if (active != null) return active;
    final operation = _closeAllAndWaitForOpening();
    _closeAllOperation = operation;
    return operation.whenComplete(() {
      if (identical(_closeAllOperation, operation)) _closeAllOperation = null;
    });
  }

  Future<void> _closeAllAndWaitForOpening() async {
    _closingAll = true;
    try {
      // Prevent a pending native open from registering a new live handle after
      // the lock operation has already taken its snapshot of open handles.
      final opening = _openingHandles.values.toList(growable: false);
      for (final future in opening) {
        try {
          await future;
        } catch (_) {/* Failed/cancelled opens own no handle. */}
      }
      final mutations = _profileMutations.values.toList(growable: false);
      for (final future in mutations) {
        try {
          await future;
        } catch (_) {/* Mutation cleanup runs in finally. */}
      }
      // Keep handles registered until their native close succeeds. Each
      // handle's onClose callback removes only that exact registered instance;
      // failed closes therefore remain discoverable for a later closeAll retry.
      final handles = _openHandles.entries.toList(growable: false);
      Object? firstError;
      for (final entry in handles) {
        final handle = entry.value;
        try {
          await handle.close();
          if (identical(_openHandles[entry.key], handle)) {
            _openHandles.remove(entry.key);
          }
        } catch (error) {
          firstError ??= error;
        }
      }
      if (firstError != null) {
        throw StateError(
            'One or more profile databases could not be closed: $firstError');
      }
    } finally {
      _closingAll = false;
    }
  }
}

class SqlCipherProfileDatabaseHandle implements ProfileDatabaseHandle {
  SqlCipherProfileDatabaseHandle._(
      this.ownerProfileId, this._database, this._onClose);

  final void Function() _onClose;

  @override
  final ProfileId ownerProfileId;
  final cipher.Database _database;
  final ProfileDatabaseOperationGate _operationGate =
      ProfileDatabaseOperationGate();

  @override
  Future<void> verifyIntegrity() => _operationGate.run(() async {
        final integrityRows =
            await _database.rawQuery('PRAGMA integrity_check');
        final foreignKeyRows =
            await _database.rawQuery('PRAGMA foreign_key_check');
        validateSqlCipherIntegrityResults(
          integrityCheckRows: integrityRows,
          foreignKeyCheckRows: foreignKeyRows,
        );
        final metadata = await _database.query(
          'mmm_profile_metadata',
          columns: ['profile_id'],
          limit: 1,
        );
        if (metadata.length != 1 ||
            metadata.first['profile_id'] != ownerProfileId.value) {
          throw StateError('Database belongs to a different profile.');
        }
      });

  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _operationGate.run(() => _database.insert(table, values));

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _operationGate.run(() => _database.query(
            table,
            columns: columns,
            where: where,
            whereArgs: whereArgs,
            orderBy: orderBy,
            limit: limit,
          ));

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () =>
            _database.update(table, values, where: where, whereArgs: whereArgs),
      );

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () => _database.delete(table, where: where, whereArgs: whereArgs),
      );

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.execute(sql, arguments));

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.rawQuery(sql, arguments));

  @override
  Future<T> transaction<T>(
    Future<T> Function(ProfileDatabaseHandle txn) action,
  ) =>
      _operationGate.run(() => _database.transaction((txn) async {
            final adapter = _TransactionHandle(ownerProfileId, txn);
            return action(adapter);
          }));

  @override
  Future<void> close() => _operationGate.close(() async {
        await _database.close();
        _onClose();
      });
}

class _TransactionHandle implements ProfileDatabaseHandle {
  _TransactionHandle(this.ownerProfileId, this._txn);

  @override
  final ProfileId ownerProfileId;
  final cipher.Transaction _txn;

  @override
  Future<void> close() async {}
  @override
  Future<void> verifyIntegrity() async {}
  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _txn.insert(table, values);
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _txn.query(table,
          columns: columns,
          where: where,
          whereArgs: whereArgs,
          orderBy: orderBy,
          limit: limit);
  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.update(table, values, where: where, whereArgs: whereArgs);
  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.delete(table, where: where, whereArgs: whereArgs);
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _txn.execute(sql, arguments);
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _txn.rawQuery(sql, arguments);
  @override
  Future<T> transaction<T>(
          Future<T> Function(ProfileDatabaseHandle txn) action) =>
      throw UnsupportedError('Nested transactions are not supported.');
}
,
  );
  await for (final entity in root.list(followLinks: false)) {
    final name = p.basename(entity.path);
    final match = pattern.firstMatch(name);
    if (match == null) continue;
    final profileId = match.group(1)!;
    artifactsByProfile.putIfAbsent(profileId, () => <String>{}).add(name);
  }

  final result = artifactsByProfile.entries
      .map((entry) => RestoreDatabaseFileArtifact(
            profileId: ProfileId(entry.key),
            artifactNames: List.unmodifiable(entry.value.toList()..sort()),
          ))
      .toList()
    ..sort((a, b) => a.profileId.value.compareTo(b.profileId.value));
  return List.unmodifiable(result);
}

  /// Classifies the canonical database and its known restore artifacts
  /// without following links or changing filesystem state. This is only a
  /// structural layout classification: file existence never proves that a
  /// SQLCipher candidate is complete, authentic, or belongs to [profileId].
  static Future<RestoreDatabaseArtifactLayoutSnapshot>
      inspectSqlCipherRestoreLayoutInDirectory(
    Directory root,
    ProfileId profileId,
  ) async {
    validateProfileDatabaseId(profileId.value);
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) {
      return RestoreDatabaseArtifactLayoutSnapshot(
        profileId: profileId,
        layout: RestoreDatabaseArtifactLayout.clean,
        targetPresent: false,
        stagePresent: false,
        rollbackPresent: false,
        stageSidecars: const [],
        rollbackSidecars: const [],
        unrecognizedNames: const [],
        nonRegularNames: const [],
      );
    }
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }

    final targetName = 'p_${profileId.value}.db';
    final stageName = '$targetName.restore-stage';
    final rollbackName = '$targetName.restore-rollback';
    final stageSidecarNames = <String>[
      '$stageName-wal',
      '$stageName-shm',
      '$stageName-journal',
    ];
    final rollbackSidecarNames = <String>[
      '$rollbackName-wal',
      '$rollbackName-shm',
      '$rollbackName-journal',
    ];
    final expectedNames = <String>{
      targetName,
      stageName,
      rollbackName,
      ...stageSidecarNames,
      ...rollbackSidecarNames,
    };
    final entries = <String, FileSystemEntityType>{};
    final unrecognized = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name != targetName && !name.startsWith('$targetName.restore-')) {
        continue;
      }
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );
      entries[name] = type;
      if (!expectedNames.contains(name)) unrecognized.add(name);
    }

    final nonRegular = entries.entries
        .where((entry) => entry.value != FileSystemEntityType.file)
        .map((entry) => entry.key)
        .toList()
      ..sort();
    final target = entries.containsKey(targetName);
    final stage = entries.containsKey(stageName);
    final rollback = entries.containsKey(rollbackName);
    final stageSidecars = stageSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();
    final rollbackSidecars = rollbackSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();

    late final RestoreDatabaseArtifactLayout layout;
    if (unrecognized.isNotEmpty || nonRegular.isNotEmpty) {
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    } else if (!stage && !rollback &&
        stageSidecars.isEmpty && rollbackSidecars.isEmpty) {
      layout = RestoreDatabaseArtifactLayout.clean;
    } else if (!stage && !rollback &&
        (stageSidecars.isNotEmpty || rollbackSidecars.isNotEmpty)) {
      layout = RestoreDatabaseArtifactLayout.sidecarsOnly;
    } else if (target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndStageAndRollback;
    } else if (!target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStageAndRollback;
    } else if (target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetAndStage;
    } else if (target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndRollback;
    } else if (!target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStage;
    } else if (!target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithRollback;
    } else {
      // Any remaining known-artifact combination is represented by one of
      // the explicit target-present or target-missing states above.
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    }

    return RestoreDatabaseArtifactLayoutSnapshot(
      profileId: profileId,
      layout: layout,
      targetPresent: target,
      stagePresent: stage,
      rollbackPresent: rollback,
      stageSidecars: List.unmodifiable(stageSidecars),
      rollbackSidecars: List.unmodifiable(rollbackSidecars),
      unrecognizedNames: List.unmodifiable(unrecognized..sort()),
      nonRegularNames: List.unmodifiable(nonRegular),
    );
  }

  Future<List<RestoreDatabaseFileArtifact>> inspectRestoreArtifacts() async {
    final rootPath = await cipher.getDatabasesPath();
    return SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
      Directory(rootPath),
    );
  }

  Future<List<String>> _restoreArtifactNamesForProfile(
    ProfileId profileId,
  ) async {
    final targetPath = await _databasePath(profileId);
    final root = Directory(p.dirname(targetPath));
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) return const [];
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }
    final prefix = '${p.basename(targetPath)}.restore-';
    final names = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name.startsWith(prefix)) names.add(name);
    }
    names.sort();
    return names;
  }

  Future<void> _ensureNoInterruptedRestoreArtifacts(
    ProfileId profileId,
  ) async {
    final artifacts = await _restoreArtifactNamesForProfile(profileId);
    if (artifacts.isNotEmpty) {
      throw StateError(
        'Profile database has interrupted restore artifacts and is blocked '
        'until manual recovery review: ${artifacts.join(', ')}',
      );
    }
  }

  String _password(List<int> key) {
    if (key.length != 32) {
      throw ArgumentError.value(key.length, 'databaseKey.length',
          'A 256-bit profile key is required.');
    }
    // SQLCipher accepts a passphrase string. Base64 encodes all 256 random bits
    // without lossy conversion; it is not a human-selected password.
    return base64UrlEncode(key);
  }

  @override
  Future<ProfileDatabaseHandle> open(
    ProfileId profileId,
    List<int> databaseKey,
  ) {
    if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
      return Future.error(
          StateError('Profile database is undergoing a lifecycle operation.'));
    }
    final existing = _openHandles[profileId.value];
    if (existing != null) {
      assertProfileOwnership(requested: profileId, handle: existing);
      return Future.value(existing);
    }

    // sqflite calls are asynchronous. Without an in-flight guard, two callers
    // can both observe an empty handle map and open two connections for the
    // same profile. Share one opening future per profile instead.
    final pending = _openingHandles[profileId.value];
    if (pending != null) return pending;

    final opening = _openAndRegister(profileId, List<int>.from(databaseKey));
    _openingHandles[profileId.value] = opening;
    return opening.whenComplete(() {
      if (identical(_openingHandles[profileId.value], opening)) {
        _openingHandles.remove(profileId.value);
      }
    });
  }

  Future<ProfileDatabaseHandle> _openAndRegister(
    ProfileId profileId,
    List<int> databaseKey,
  ) async {
    try {
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (!await File(path).exists()) {
        throw StateError('No database file exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      late final SqlCipherProfileDatabaseHandle handle;
      handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {
        if (identical(_openHandles[profileId.value], handle)) {
          _openHandles.remove(profileId.value);
        }
      });
      try {
        await handle.verifyIntegrity();
        if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
          throw StateError(
              'Database opening was cancelled by a lifecycle operation.');
        }
        _openHandles[profileId.value] = handle;
        return handle;
      } catch (_) {
        await db.close();
        rethrow;
      }
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  @override
  Future<void> createEmpty(ProfileId profileId, List<int> databaseKey) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* A failed open leaves no live handle. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await File(path).exists()) {
        throw StateError('A database file already exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onCreate: (database, version) async {
          await FinanceSchema.create(database, profileId.value);
        },
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      final handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {});
      try {
        await handle.verifyIntegrity();
      } finally {
        await handle.close();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  @override
  Future<void> delete(ProfileId profileId) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* Continue deleting after failed open. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      await cipher.deleteDatabase(await _databasePath(profileId));
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exports a profile database file only when its SQLCipher connection is
  /// closed. The caller must first close the profile session and stop all
  /// writers. This copies the already-encrypted SQLCipher file byte-for-byte.
  ///
  /// This is a database-file primitive, not a complete application backup.
  Future<void> exportClosedEncryptedDatabase({
    required ProfileId profileId,
    required String destinationPath,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile database session before export.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final sourcePath = await _databasePath(profileId);
      final source = File(sourcePath);
      if (!await source.exists()) {
        throw StateError('No database file exists for this profile.');
      }
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final sidecar = File('$sourcePath$suffix');
        if (await sidecar.exists() && await sidecar.length() > 0) {
          throw StateError(
              'Database sidecar is not empty. Reopen and close the database cleanly before export.');
        }
      }
      final destination = File(destinationPath);
      if (await destination.exists()) {
        throw StateError('Export destination already exists.');
      }
      await destination.parent.create(recursive: true);
      final temporary = File('$destinationPath.tmp');
      try {
        await source.copy(temporary.path);
        if (await temporary.length() != await source.length()) {
          throw StateError(
              'Encrypted database export size verification failed.');
        }
        await temporary.rename(destination.path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Restores a byte-for-byte SQLCipher database file after validating it with
  /// the supplied profile key and embedded profile metadata. Existing target
  /// databases are preserved as a rollback file until the staged DB verifies.
  Future<void> restoreEncryptedDatabase({
    required ProfileId profileId,
    required String sourcePath,
    required List<int> databaseKey,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile session before restore.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    // A failed native close leaves ownership of the staged/replacement file
    // uncertain. Preserve recovery artifacts rather than unlinking or renaming
    // a database that may still be held by an open SQLCipher connection.
    var preserveStageForRecovery = false;
    var preserveReplacementAndRollback = false;
    try {
      if (databaseKey.length != 32) {
        throw ArgumentError('A 256-bit profile database key is required.');
      }
      final source = File(sourcePath);
      if (!await source.exists() || await source.length() == 0) {
        throw StateError('Encrypted database source is missing or empty.');
      }
      final targetPath = await _databasePath(profileId);
      final target = File(targetPath);
      final stage = File('$targetPath.restore-stage');
      final rollback = File('$targetPath.restore-rollback');
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await stage.exists() || await rollback.exists()) {
        throw StateError(
            'A previous interrupted restore needs manual recovery.');
      }
      await target.parent.create(recursive: true);
      try {
        await source.copy(stage.path);
        // Verify key, SQLCipher integrity, and the embedded profile ID before
        // touching the current database.
        final probe = await cipher.openDatabase(
          stage.path,
          password: _password(databaseKey),
          version: schemaVersion,
        );
        try {
          final integrity = await probe.rawQuery('PRAGMA integrity_check');
          final foreignKeys = await probe.rawQuery('PRAGMA foreign_key_check');
          validateSqlCipherIntegrityResults(
            integrityCheckRows: integrity,
            foreignKeyCheckRows: foreignKeys,
          );
          final metadata = await probe.query(
            _metadataTable,
            columns: ['profile_id'],
            limit: 1,
          );
          if (metadata.length != 1 ||
              metadata.first['profile_id'] != profileId.value) {
            throw StateError(
                'Restored database belongs to a different profile.');
          }
        } finally {
          try {
            await probe.close();
          } catch (_) {
            preserveStageForRecovery = true;
            rethrow;
          }
        }
        if (await target.exists()) await target.rename(rollback.path);
        try {
          await stage.rename(target.path);
          // Verify the replacement directly while the profile lifecycle guard
          // is held. Calling open() here would correctly reject the operation.
          final verified = await cipher.openDatabase(
            target.path,
            password: _password(databaseKey),
            version: schemaVersion,
          );
          try {
            final integrity = await verified.rawQuery('PRAGMA integrity_check');
            final foreignKeys =
                await verified.rawQuery('PRAGMA foreign_key_check');
            validateSqlCipherIntegrityResults(
              integrityCheckRows: integrity,
              foreignKeyCheckRows: foreignKeys,
            );
            final metadata = await verified.query(
              _metadataTable,
              columns: ['profile_id'],
              limit: 1,
            );
            if (metadata.length != 1 ||
                metadata.first['profile_id'] != profileId.value) {
              throw StateError('Restored database failed final verification.');
            }
          } finally {
            try {
              await verified.close();
            } catch (_) {
              preserveReplacementAndRollback = true;
              rethrow;
            }
          }
          if (await rollback.exists()) await rollback.delete();
        } catch (_) {
          if (preserveReplacementAndRollback) {
            // Do not unlink/rename a replacement while its native connection
            // may still be open. Keep both target and rollback for recovery.
            throw StateError(
              'Restored database verification connection could not be closed. '
              'The replacement and rollback files were preserved for manual recovery.',
            );
          }
          final failed = File(target.path);
          if (await failed.exists()) await failed.delete();
          if (await rollback.exists()) await rollback.rename(target.path);
          rethrow;
        }
      } finally {
        if (!preserveStageForRecovery && await stage.exists()) {
          await stage.delete();
        }
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exposes the opaque profile database path to the recovery verifier only.
  /// Callers must not persist or display this path.
  Future<String> databaseFilePathForRecovery(ProfileId profileId) async {
    return _databasePath(profileId);
  }

  /// Returns whether this profile currently has a database file.
  Future<bool> databaseFileExists(ProfileId profileId) async {
    return File(await _databasePath(profileId)).exists();
  }

  Future<void> closeAll() {
    final active = _closeAllOperation;
    if (active != null) return active;
    final operation = _closeAllAndWaitForOpening();
    _closeAllOperation = operation;
    return operation.whenComplete(() {
      if (identical(_closeAllOperation, operation)) _closeAllOperation = null;
    });
  }

  Future<void> _closeAllAndWaitForOpening() async {
    _closingAll = true;
    try {
      // Prevent a pending native open from registering a new live handle after
      // the lock operation has already taken its snapshot of open handles.
      final opening = _openingHandles.values.toList(growable: false);
      for (final future in opening) {
        try {
          await future;
        } catch (_) {/* Failed/cancelled opens own no handle. */}
      }
      final mutations = _profileMutations.values.toList(growable: false);
      for (final future in mutations) {
        try {
          await future;
        } catch (_) {/* Mutation cleanup runs in finally. */}
      }
      // Keep handles registered until their native close succeeds. Each
      // handle's onClose callback removes only that exact registered instance;
      // failed closes therefore remain discoverable for a later closeAll retry.
      final handles = _openHandles.entries.toList(growable: false);
      Object? firstError;
      for (final entry in handles) {
        final handle = entry.value;
        try {
          await handle.close();
          if (identical(_openHandles[entry.key], handle)) {
            _openHandles.remove(entry.key);
          }
        } catch (error) {
          firstError ??= error;
        }
      }
      if (firstError != null) {
        throw StateError(
            'One or more profile databases could not be closed: $firstError');
      }
    } finally {
      _closingAll = false;
    }
  }
}

class SqlCipherProfileDatabaseHandle implements ProfileDatabaseHandle {
  SqlCipherProfileDatabaseHandle._(
      this.ownerProfileId, this._database, this._onClose);

  final void Function() _onClose;

  @override
  final ProfileId ownerProfileId;
  final cipher.Database _database;
  final ProfileDatabaseOperationGate _operationGate =
      ProfileDatabaseOperationGate();

  @override
  Future<void> verifyIntegrity() => _operationGate.run(() async {
        final integrityRows =
            await _database.rawQuery('PRAGMA integrity_check');
        final foreignKeyRows =
            await _database.rawQuery('PRAGMA foreign_key_check');
        validateSqlCipherIntegrityResults(
          integrityCheckRows: integrityRows,
          foreignKeyCheckRows: foreignKeyRows,
        );
        final metadata = await _database.query(
          'mmm_profile_metadata',
          columns: ['profile_id'],
          limit: 1,
        );
        if (metadata.length != 1 ||
            metadata.first['profile_id'] != ownerProfileId.value) {
          throw StateError('Database belongs to a different profile.');
        }
      });

  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _operationGate.run(() => _database.insert(table, values));

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _operationGate.run(() => _database.query(
            table,
            columns: columns,
            where: where,
            whereArgs: whereArgs,
            orderBy: orderBy,
            limit: limit,
          ));

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () =>
            _database.update(table, values, where: where, whereArgs: whereArgs),
      );

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () => _database.delete(table, where: where, whereArgs: whereArgs),
      );

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.execute(sql, arguments));

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.rawQuery(sql, arguments));

  @override
  Future<T> transaction<T>(
    Future<T> Function(ProfileDatabaseHandle txn) action,
  ) =>
      _operationGate.run(() => _database.transaction((txn) async {
            final adapter = _TransactionHandle(ownerProfileId, txn);
            return action(adapter);
          }));

  @override
  Future<void> close() => _operationGate.close(() async {
        await _database.close();
        _onClose();
      });
}

class _TransactionHandle implements ProfileDatabaseHandle {
  _TransactionHandle(this.ownerProfileId, this._txn);

  @override
  final ProfileId ownerProfileId;
  final cipher.Transaction _txn;

  @override
  Future<void> close() async {}
  @override
  Future<void> verifyIntegrity() async {}
  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _txn.insert(table, values);
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _txn.query(table,
          columns: columns,
          where: where,
          whereArgs: whereArgs,
          orderBy: orderBy,
          limit: limit);
  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.update(table, values, where: where, whereArgs: whereArgs);
  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.delete(table, where: where, whereArgs: whereArgs);
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _txn.execute(sql, arguments);
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _txn.rawQuery(sql, arguments);
  @override
  Future<T> transaction<T>(
          Future<T> Function(ProfileDatabaseHandle txn) action) =>
      throw UnsupportedError('Nested transactions are not supported.');
}
).hasMatch(profileId)) {
    throw FormatException('Invalid profile database identifier.');
  }
}
/// Validates SQLite's structural and relational integrity diagnostics.
void validateSqlCipherIntegrityResults({
  required List<Map<String, Object?>> integrityCheckRows,
  required List<Map<String, Object?>> foreignKeyCheckRows,
}) {
  // A healthy SQLite integrity_check returns one row containing "ok".
  // Corruption can produce multiple rows; never accept only the first.
  final isHealthy = integrityCheckRows.length == 1 &&
      integrityCheckRows.single.length == 1 &&
      integrityCheckRows.single['integrity_check'] == 'ok';
  if (!isHealthy) {
    throw StateError('SQLCipher database integrity check failed.');
  }
  if (foreignKeyCheckRows.isNotEmpty) {
    throw StateError(
      'SQLCipher database contains foreign-key integrity violations.',
    );
  }
}


/// Structural state of a canonical SQLCipher database and its restore files.
/// It is not evidence that any candidate is authentic or usable.
enum RestoreDatabaseArtifactLayout {
  clean,
  targetAndStage,
  targetAndRollback,
  targetAndStageAndRollback,
  targetMissingWithStage,
  targetMissingWithRollback,
  targetMissingWithStageAndRollback,
  sidecarsOnly,
  ambiguous,
}

/// Structural snapshot only. It does not authenticate, open, promote, rename,
/// or delete any candidate database. A non-clean layout always requires
/// profile-key authentication and integrity verification before any recovery.
class RestoreDatabaseArtifactLayoutSnapshot {
  const RestoreDatabaseArtifactLayoutSnapshot({
    required this.profileId,
    required this.layout,
    required this.targetPresent,
    required this.stagePresent,
    required this.rollbackPresent,
    required this.stageSidecars,
    required this.rollbackSidecars,
    required this.unrecognizedNames,
    required this.nonRegularNames,
  });

  final ProfileId profileId;
  final RestoreDatabaseArtifactLayout layout;
  final bool targetPresent;
  final bool stagePresent;
  final bool rollbackPresent;
  final List<String> stageSidecars;
  final List<String> rollbackSidecars;
  final List<String> unrecognizedNames;
  final List<String> nonRegularNames;

  bool get requiresManualReview =>
      layout != RestoreDatabaseArtifactLayout.clean;
}

/// Read-only inventory entry for a file-level interrupted SQLCipher restore.
/// Artifact names are relative labels only; absolute database paths are never
/// exposed to presentation code.
class RestoreDatabaseFileArtifact {
  const RestoreDatabaseFileArtifact({
    required this.profileId,
    required this.artifactNames,
  });

  final ProfileId profileId;
  final List<String> artifactNames;

  bool get hasArtifacts => artifactNames.isNotEmpty;
}

/// SQLCipher-backed, one-file-per-profile database factory for Android and iOS.
/// The profile ID is opaque; no profile name is used in the file path.
class SqlCipherProfileDatabaseFactory implements ProfileDatabaseFactory {
  static const schemaVersion = FinanceSchema.version;
  static const _metadataTable = 'mmm_profile_metadata';

  /// Number of currently registered native database handles.
  int get openHandlesCount => _openHandles.length;

  final Map<String, SqlCipherProfileDatabaseHandle> _openHandles = {};
  final Map<String, Future<ProfileDatabaseHandle>> _openingHandles = {};
  final Set<String> _mutatingProfiles = {};
  final Map<String, Future<void>> _profileMutations = {};
  bool _closingAll = false;
  Future<void>? _closeAllOperation;

  Future<String> _databasePath(ProfileId id) async {
    final root = await cipher.getDatabasesPath();
    return p.join(root, 'p_${id.value}.db');
  }

  /// Lists interrupted file-level restore artifacts without following links
  /// or changing any file. Includes stage/rollback files and their SQLite
    /// sidecars, even when the entry is a symlink or special filesystem object.
  /// Kept separate from the plugin path lookup so filesystem behavior can be
  /// tested with temporary directories.
  static Future<List<RestoreDatabaseFileArtifact>>
      inspectSqlCipherRestoreArtifactsInDirectory(Directory root) async {
  final rootType = await FileSystemEntity.type(
    root.path,
    followLinks: false,
  );
  if (rootType == FileSystemEntityType.notFound) return const [];
  if (rootType != FileSystemEntityType.directory) {
    throw FileSystemException(
      'Database directory is not a real directory.',
      root.path,
    );
  }

  final artifactsByProfile = <String, Set<String>>{};
  // Include unknown restore-shaped suffixes so they cannot bypass manual
  // review or the profile-open safety gate.
  final pattern = RegExp(
    r'^p_([A-Za-z0-9_-]{1,128})\\.db\\.restore-(.+)$',
  );
  await for (final entity in root.list(followLinks: false)) {
    final name = p.basename(entity.path);
    final match = pattern.firstMatch(name);
    if (match == null) continue;
    final profileId = match.group(1)!;
    artifactsByProfile.putIfAbsent(profileId, () => <String>{}).add(name);
  }

  final result = artifactsByProfile.entries
      .map((entry) => RestoreDatabaseFileArtifact(
            profileId: ProfileId(entry.key),
            artifactNames: List.unmodifiable(entry.value.toList()..sort()),
          ))
      .toList()
    ..sort((a, b) => a.profileId.value.compareTo(b.profileId.value));
  return List.unmodifiable(result);
}

  /// Classifies the canonical database and its known restore artifacts
  /// without following links or changing filesystem state. This is only a
  /// structural layout classification: file existence never proves that a
  /// SQLCipher candidate is complete, authentic, or belongs to [profileId].
  static Future<RestoreDatabaseArtifactLayoutSnapshot>
      inspectSqlCipherRestoreLayoutInDirectory(
    Directory root,
    ProfileId profileId,
  ) async {
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) {
      return RestoreDatabaseArtifactLayoutSnapshot(
        profileId: profileId,
        layout: RestoreDatabaseArtifactLayout.clean,
        targetPresent: false,
        stagePresent: false,
        rollbackPresent: false,
        stageSidecars: const [],
        rollbackSidecars: const [],
        unrecognizedNames: const [],
        nonRegularNames: const [],
      );
    }
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }

    final targetName = 'p_${profileId.value}.db';
    final stageName = '$targetName.restore-stage';
    final rollbackName = '$targetName.restore-rollback';
    final stageSidecarNames = <String>[
      '$stageName-wal',
      '$stageName-shm',
      '$stageName-journal',
    ];
    final rollbackSidecarNames = <String>[
      '$rollbackName-wal',
      '$rollbackName-shm',
      '$rollbackName-journal',
    ];
    final expectedNames = <String>{
      targetName,
      stageName,
      rollbackName,
      ...stageSidecarNames,
      ...rollbackSidecarNames,
    };
    final entries = <String, FileSystemEntityType>{};
    final unrecognized = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name != targetName && !name.startsWith('$targetName.restore-')) {
        continue;
      }
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );
      entries[name] = type;
      if (!expectedNames.contains(name)) unrecognized.add(name);
    }

    final nonRegular = entries.entries
        .where((entry) => entry.value != FileSystemEntityType.file)
        .map((entry) => entry.key)
        .toList()
      ..sort();
    final target = entries.containsKey(targetName);
    final stage = entries.containsKey(stageName);
    final rollback = entries.containsKey(rollbackName);
    final stageSidecars = stageSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();
    final rollbackSidecars = rollbackSidecarNames
        .where(entries.containsKey)
        .toList()
      ..sort();

    late final RestoreDatabaseArtifactLayout layout;
    if (unrecognized.isNotEmpty || nonRegular.isNotEmpty) {
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    } else if (!stage && !rollback &&
        stageSidecars.isEmpty && rollbackSidecars.isEmpty) {
      layout = RestoreDatabaseArtifactLayout.clean;
    } else if (!stage && !rollback &&
        (stageSidecars.isNotEmpty || rollbackSidecars.isNotEmpty)) {
      layout = RestoreDatabaseArtifactLayout.sidecarsOnly;
    } else if (target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndStageAndRollback;
    } else if (!target && stage && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStageAndRollback;
    } else if (target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetAndStage;
    } else if (target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetAndRollback;
    } else if (!target && stage) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithStage;
    } else if (!target && rollback) {
      layout = RestoreDatabaseArtifactLayout.targetMissingWithRollback;
    } else {
      // Any remaining known-artifact combination is represented by one of
      // the explicit target-present or target-missing states above.
      layout = RestoreDatabaseArtifactLayout.ambiguous;
    }

    return RestoreDatabaseArtifactLayoutSnapshot(
      profileId: profileId,
      layout: layout,
      targetPresent: target,
      stagePresent: stage,
      rollbackPresent: rollback,
      stageSidecars: List.unmodifiable(stageSidecars),
      rollbackSidecars: List.unmodifiable(rollbackSidecars),
      unrecognizedNames: List.unmodifiable(unrecognized..sort()),
      nonRegularNames: List.unmodifiable(nonRegular),
    );
  }

  Future<List<RestoreDatabaseFileArtifact>> inspectRestoreArtifacts() async {
    final rootPath = await cipher.getDatabasesPath();
    return SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
      Directory(rootPath),
    );
  }

  Future<List<String>> _restoreArtifactNamesForProfile(
    ProfileId profileId,
  ) async {
    final targetPath = await _databasePath(profileId);
    final root = Directory(p.dirname(targetPath));
    final rootType = await FileSystemEntity.type(
      root.path,
      followLinks: false,
    );
    if (rootType == FileSystemEntityType.notFound) return const [];
    if (rootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Database directory is not a real directory.',
        root.path,
      );
    }
    final prefix = '${p.basename(targetPath)}.restore-';
    final names = <String>[];
    await for (final entity in root.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name.startsWith(prefix)) names.add(name);
    }
    names.sort();
    return names;
  }

  Future<void> _ensureNoInterruptedRestoreArtifacts(
    ProfileId profileId,
  ) async {
    final artifacts = await _restoreArtifactNamesForProfile(profileId);
    if (artifacts.isNotEmpty) {
      throw StateError(
        'Profile database has interrupted restore artifacts and is blocked '
        'until manual recovery review: ${artifacts.join(', ')}',
      );
    }
  }

  String _password(List<int> key) {
    if (key.length != 32) {
      throw ArgumentError.value(key.length, 'databaseKey.length',
          'A 256-bit profile key is required.');
    }
    // SQLCipher accepts a passphrase string. Base64 encodes all 256 random bits
    // without lossy conversion; it is not a human-selected password.
    return base64UrlEncode(key);
  }

  @override
  Future<ProfileDatabaseHandle> open(
    ProfileId profileId,
    List<int> databaseKey,
  ) {
    if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
      return Future.error(
          StateError('Profile database is undergoing a lifecycle operation.'));
    }
    final existing = _openHandles[profileId.value];
    if (existing != null) {
      assertProfileOwnership(requested: profileId, handle: existing);
      return Future.value(existing);
    }

    // sqflite calls are asynchronous. Without an in-flight guard, two callers
    // can both observe an empty handle map and open two connections for the
    // same profile. Share one opening future per profile instead.
    final pending = _openingHandles[profileId.value];
    if (pending != null) return pending;

    final opening = _openAndRegister(profileId, List<int>.from(databaseKey));
    _openingHandles[profileId.value] = opening;
    return opening.whenComplete(() {
      if (identical(_openingHandles[profileId.value], opening)) {
        _openingHandles.remove(profileId.value);
      }
    });
  }

  Future<ProfileDatabaseHandle> _openAndRegister(
    ProfileId profileId,
    List<int> databaseKey,
  ) async {
    try {
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (!await File(path).exists()) {
        throw StateError('No database file exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      late final SqlCipherProfileDatabaseHandle handle;
      handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {
        if (identical(_openHandles[profileId.value], handle)) {
          _openHandles.remove(profileId.value);
        }
      });
      try {
        await handle.verifyIntegrity();
        if (_closingAll || _mutatingProfiles.contains(profileId.value)) {
          throw StateError(
              'Database opening was cancelled by a lifecycle operation.');
        }
        _openHandles[profileId.value] = handle;
        return handle;
      } catch (_) {
        await db.close();
        rethrow;
      }
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  @override
  Future<void> createEmpty(ProfileId profileId, List<int> databaseKey) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* A failed open leaves no live handle. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      final path = await _databasePath(profileId);
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await File(path).exists()) {
        throw StateError('A database file already exists for this profile.');
      }
      final db = await cipher.openDatabase(
        path,
        password: _password(databaseKey),
        version: schemaVersion,
        onCreate: (database, version) async {
          await FinanceSchema.create(database, profileId.value);
        },
        onUpgrade: (database, oldVersion, newVersion) =>
            FinanceSchema.migrate(database, oldVersion, newVersion),
      );
      final handle = SqlCipherProfileDatabaseHandle._(profileId, db, () {});
      try {
        await handle.verifyIntegrity();
      } finally {
        await handle.close();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  @override
  Future<void> delete(ProfileId profileId) async {
    final id = profileId.value;
    if (_closingAll || !_mutatingProfiles.add(id)) {
      throw StateError(
          'Profile database is already undergoing a lifecycle operation.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final pending = _openingHandles[id];
      if (pending != null) {
        try {
          await pending;
        } catch (_) {/* Continue deleting after failed open. */}
      }
      final existing = _openHandles[id];
      if (existing != null) {
        await existing.close();
        if (identical(_openHandles[id], existing)) {
          _openHandles.remove(id);
        }
      }
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      await cipher.deleteDatabase(await _databasePath(profileId));
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exports a profile database file only when its SQLCipher connection is
  /// closed. The caller must first close the profile session and stop all
  /// writers. This copies the already-encrypted SQLCipher file byte-for-byte.
  ///
  /// This is a database-file primitive, not a complete application backup.
  Future<void> exportClosedEncryptedDatabase({
    required ProfileId profileId,
    required String destinationPath,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile database session before export.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    try {
      final sourcePath = await _databasePath(profileId);
      final source = File(sourcePath);
      if (!await source.exists()) {
        throw StateError('No database file exists for this profile.');
      }
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final sidecar = File('$sourcePath$suffix');
        if (await sidecar.exists() && await sidecar.length() > 0) {
          throw StateError(
              'Database sidecar is not empty. Reopen and close the database cleanly before export.');
        }
      }
      final destination = File(destinationPath);
      if (await destination.exists()) {
        throw StateError('Export destination already exists.');
      }
      await destination.parent.create(recursive: true);
      final temporary = File('$destinationPath.tmp');
      try {
        await source.copy(temporary.path);
        if (await temporary.length() != await source.length()) {
          throw StateError(
              'Encrypted database export size verification failed.');
        }
        await temporary.rename(destination.path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Restores a byte-for-byte SQLCipher database file after validating it with
  /// the supplied profile key and embedded profile metadata. Existing target
  /// databases are preserved as a rollback file until the staged DB verifies.
  Future<void> restoreEncryptedDatabase({
    required ProfileId profileId,
    required String sourcePath,
    required List<int> databaseKey,
  }) async {
    final id = profileId.value;
    if (_closingAll ||
        _openHandles.containsKey(id) ||
        _openingHandles.containsKey(id) ||
        !_mutatingProfiles.add(id)) {
      throw StateError('Close the profile session before restore.');
    }
    final mutationDone = Completer<void>();
    _profileMutations[id] = mutationDone.future;
    // A failed native close leaves ownership of the staged/replacement file
    // uncertain. Preserve recovery artifacts rather than unlinking or renaming
    // a database that may still be held by an open SQLCipher connection.
    var preserveStageForRecovery = false;
    var preserveReplacementAndRollback = false;
    try {
      if (databaseKey.length != 32) {
        throw ArgumentError('A 256-bit profile database key is required.');
      }
      final source = File(sourcePath);
      if (!await source.exists() || await source.length() == 0) {
        throw StateError('Encrypted database source is missing or empty.');
      }
      final targetPath = await _databasePath(profileId);
      final target = File(targetPath);
      final stage = File('$targetPath.restore-stage');
      final rollback = File('$targetPath.restore-rollback');
      await _ensureNoInterruptedRestoreArtifacts(profileId);
      if (await stage.exists() || await rollback.exists()) {
        throw StateError(
            'A previous interrupted restore needs manual recovery.');
      }
      await target.parent.create(recursive: true);
      try {
        await source.copy(stage.path);
        // Verify key, SQLCipher integrity, and the embedded profile ID before
        // touching the current database.
        final probe = await cipher.openDatabase(
          stage.path,
          password: _password(databaseKey),
          version: schemaVersion,
        );
        try {
          final integrity = await probe.rawQuery('PRAGMA integrity_check');
          final foreignKeys = await probe.rawQuery('PRAGMA foreign_key_check');
          validateSqlCipherIntegrityResults(
            integrityCheckRows: integrity,
            foreignKeyCheckRows: foreignKeys,
          );
          final metadata = await probe.query(
            _metadataTable,
            columns: ['profile_id'],
            limit: 1,
          );
          if (metadata.length != 1 ||
              metadata.first['profile_id'] != profileId.value) {
            throw StateError(
                'Restored database belongs to a different profile.');
          }
        } finally {
          try {
            await probe.close();
          } catch (_) {
            preserveStageForRecovery = true;
            rethrow;
          }
        }
        if (await target.exists()) await target.rename(rollback.path);
        try {
          await stage.rename(target.path);
          // Verify the replacement directly while the profile lifecycle guard
          // is held. Calling open() here would correctly reject the operation.
          final verified = await cipher.openDatabase(
            target.path,
            password: _password(databaseKey),
            version: schemaVersion,
          );
          try {
            final integrity = await verified.rawQuery('PRAGMA integrity_check');
            final foreignKeys =
                await verified.rawQuery('PRAGMA foreign_key_check');
            validateSqlCipherIntegrityResults(
              integrityCheckRows: integrity,
              foreignKeyCheckRows: foreignKeys,
            );
            final metadata = await verified.query(
              _metadataTable,
              columns: ['profile_id'],
              limit: 1,
            );
            if (metadata.length != 1 ||
                metadata.first['profile_id'] != profileId.value) {
              throw StateError('Restored database failed final verification.');
            }
          } finally {
            try {
              await verified.close();
            } catch (_) {
              preserveReplacementAndRollback = true;
              rethrow;
            }
          }
          if (await rollback.exists()) await rollback.delete();
        } catch (_) {
          if (preserveReplacementAndRollback) {
            // Do not unlink/rename a replacement while its native connection
            // may still be open. Keep both target and rollback for recovery.
            throw StateError(
              'Restored database verification connection could not be closed. '
              'The replacement and rollback files were preserved for manual recovery.',
            );
          }
          final failed = File(target.path);
          if (await failed.exists()) await failed.delete();
          if (await rollback.exists()) await rollback.rename(target.path);
          rethrow;
        }
      } finally {
        if (!preserveStageForRecovery && await stage.exists()) {
          await stage.delete();
        }
      }
    } finally {
      _mutatingProfiles.remove(id);
      _profileMutations.remove(id);
      mutationDone.complete();
    }
  }

  /// Exposes the opaque profile database path to the recovery verifier only.
  /// Callers must not persist or display this path.
  Future<String> databaseFilePathForRecovery(ProfileId profileId) async {
    return _databasePath(profileId);
  }

  /// Returns whether this profile currently has a database file.
  Future<bool> databaseFileExists(ProfileId profileId) async {
    return File(await _databasePath(profileId)).exists();
  }

  Future<void> closeAll() {
    final active = _closeAllOperation;
    if (active != null) return active;
    final operation = _closeAllAndWaitForOpening();
    _closeAllOperation = operation;
    return operation.whenComplete(() {
      if (identical(_closeAllOperation, operation)) _closeAllOperation = null;
    });
  }

  Future<void> _closeAllAndWaitForOpening() async {
    _closingAll = true;
    try {
      // Prevent a pending native open from registering a new live handle after
      // the lock operation has already taken its snapshot of open handles.
      final opening = _openingHandles.values.toList(growable: false);
      for (final future in opening) {
        try {
          await future;
        } catch (_) {/* Failed/cancelled opens own no handle. */}
      }
      final mutations = _profileMutations.values.toList(growable: false);
      for (final future in mutations) {
        try {
          await future;
        } catch (_) {/* Mutation cleanup runs in finally. */}
      }
      // Keep handles registered until their native close succeeds. Each
      // handle's onClose callback removes only that exact registered instance;
      // failed closes therefore remain discoverable for a later closeAll retry.
      final handles = _openHandles.entries.toList(growable: false);
      Object? firstError;
      for (final entry in handles) {
        final handle = entry.value;
        try {
          await handle.close();
          if (identical(_openHandles[entry.key], handle)) {
            _openHandles.remove(entry.key);
          }
        } catch (error) {
          firstError ??= error;
        }
      }
      if (firstError != null) {
        throw StateError(
            'One or more profile databases could not be closed: $firstError');
      }
    } finally {
      _closingAll = false;
    }
  }
}

class SqlCipherProfileDatabaseHandle implements ProfileDatabaseHandle {
  SqlCipherProfileDatabaseHandle._(
      this.ownerProfileId, this._database, this._onClose);

  final void Function() _onClose;

  @override
  final ProfileId ownerProfileId;
  final cipher.Database _database;
  final ProfileDatabaseOperationGate _operationGate =
      ProfileDatabaseOperationGate();

  @override
  Future<void> verifyIntegrity() => _operationGate.run(() async {
        final integrityRows =
            await _database.rawQuery('PRAGMA integrity_check');
        final foreignKeyRows =
            await _database.rawQuery('PRAGMA foreign_key_check');
        validateSqlCipherIntegrityResults(
          integrityCheckRows: integrityRows,
          foreignKeyCheckRows: foreignKeyRows,
        );
        final metadata = await _database.query(
          'mmm_profile_metadata',
          columns: ['profile_id'],
          limit: 1,
        );
        if (metadata.length != 1 ||
            metadata.first['profile_id'] != ownerProfileId.value) {
          throw StateError('Database belongs to a different profile.');
        }
      });

  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _operationGate.run(() => _database.insert(table, values));

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _operationGate.run(() => _database.query(
            table,
            columns: columns,
            where: where,
            whereArgs: whereArgs,
            orderBy: orderBy,
            limit: limit,
          ));

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () =>
            _database.update(table, values, where: where, whereArgs: whereArgs),
      );

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _operationGate.run(
        () => _database.delete(table, where: where, whereArgs: whereArgs),
      );

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.execute(sql, arguments));

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _operationGate.run(() => _database.rawQuery(sql, arguments));

  @override
  Future<T> transaction<T>(
    Future<T> Function(ProfileDatabaseHandle txn) action,
  ) =>
      _operationGate.run(() => _database.transaction((txn) async {
            final adapter = _TransactionHandle(ownerProfileId, txn);
            return action(adapter);
          }));

  @override
  Future<void> close() => _operationGate.close(() async {
        await _database.close();
        _onClose();
      });
}

class _TransactionHandle implements ProfileDatabaseHandle {
  _TransactionHandle(this.ownerProfileId, this._txn);

  @override
  final ProfileId ownerProfileId;
  final cipher.Transaction _txn;

  @override
  Future<void> close() async {}
  @override
  Future<void> verifyIntegrity() async {}
  @override
  Future<int> insert(String table, Map<String, Object?> values) =>
      _txn.insert(table, values);
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) =>
      _txn.query(table,
          columns: columns,
          where: where,
          whereArgs: whereArgs,
          orderBy: orderBy,
          limit: limit);
  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.update(table, values, where: where, whereArgs: whereArgs);
  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) =>
      _txn.delete(table, where: where, whereArgs: whereArgs);
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _txn.execute(sql, arguments);
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      _txn.rawQuery(sql, arguments);
  @override
  Future<T> transaction<T>(
          Future<T> Function(ProfileDatabaseHandle txn) action) =>
      throw UnsupportedError('Nested transactions are not supported.');
}
