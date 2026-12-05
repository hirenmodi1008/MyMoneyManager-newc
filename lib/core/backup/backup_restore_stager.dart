import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'backup_payload_archive.dart';

/// Writes an already authenticated and decoded backup payload into an isolated
/// staging directory. It never replaces the live profile database.
class BackupRestoreStager {
  BackupRestoreStager({
    BackupPayloadArchive? archive,
  }) : _archive = archive ?? BackupPayloadArchive();

  final BackupPayloadArchive _archive;

  static const String profileManifestName = 'profile_manifest.json';
  static const String databaseName = 'profile.db';

  /// Validates profile ownership and writes all entries to a new staging folder.
  ///
  /// Call only after the outer AES-GCM container has authenticated and
  /// decrypted successfully. [stagingRoot] must be an app-private directory.
  /// Returns the created staging directory. Caller performs database/key
  /// verification and a separate transactional commit.
  Future<Directory> stage({
    required List<int> authenticatedPayload,
    required ProfileId expectedProfileId,
    required Directory stagingRoot,
  }) async {
    final entries = _archive.decode(authenticatedPayload);
    final manifestBytes = entries[profileManifestName];
    if (manifestBytes == null || !entries.containsKey(databaseName)) {
      throw const FormatException(
          'Backup is missing its profile manifest or database.');
    }

    final dynamic manifest;
    try {
      manifest = jsonDecode(utf8.decode(manifestBytes));
    } on FormatException {
      throw const FormatException('Profile manifest is malformed.');
    }
    if (manifest is! Map<String, dynamic> ||
        manifest['v'] != 1 ||
        manifest['profile_id'] is! String ||
        manifest['profile_id'] != expectedProfileId.value) {
      throw StateError('Backup profile does not match the selected profile.');
    }
    if (manifest['database_entry'] != databaseName) {
      throw const FormatException(
          'Profile manifest database reference is invalid.');
    }

    await stagingRoot.create(recursive: true);
    final stagePath =
        p.join(stagingRoot.path, 'restore_${expectedProfileId.value}.stage');
    final stageDirectory = Directory(stagePath);
    if (await stageDirectory.exists()) {
      throw StateError(
          'A restore staging directory already exists. Resolve it before retrying.');
    }
    await stageDirectory.create();
    try {
      for (final entry in entries.entries) {
        final segments = entry.key.split('/');
        if (segments.any((segment) =>
            segment.isEmpty || segment == '.' || segment == '..')) {
          throw const FormatException(
              'Backup contains an unsafe relative path.');
        }
        final destinationPath =
            p.normalize(p.joinAll([stageDirectory.path, ...segments]));
        final relative = p.relative(destinationPath, from: stageDirectory.path);
        if (relative == '..' ||
            relative.startsWith('..${p.separator}') ||
            p.isAbsolute(relative)) {
          throw const FormatException(
              'Backup entry escapes the staging directory.');
        }
        final destination = File(destinationPath);
        await destination.parent.create(recursive: true);
        final temporary = File('${destination.path}.part');
        await temporary.writeAsBytes(entry.value, flush: true);
        if (await temporary.length() != entry.value.length) {
          throw StateError('Staged backup entry size verification failed.');
        }
        await temporary.rename(destination.path);
      }
      final dbFile = File(p.join(stageDirectory.path, databaseName));
      if (!await dbFile.exists() || await dbFile.length() == 0) {
        throw StateError('Staged database file is missing or empty.');
      }
      return stageDirectory;
    } catch (_) {
      if (await stageDirectory.exists()) {
        await stageDirectory.delete(recursive: true);
      }
      rethrow;
    }
  }
}
