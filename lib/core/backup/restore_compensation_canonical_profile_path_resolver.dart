import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../database/sqlcipher_profile_database_factory.dart';
import '../profiles/profile_id.dart';

/// Canonical, profile-scoped storage locations resolved from the same
/// application APIs used by the live database and encrypted receipt service.
class CanonicalProfileRecoveryPaths {
  const CanonicalProfileRecoveryPaths({
    required this.profileId,
    required this.databasePath,
    required this.databaseDirectoryPath,
    required this.receiptDirectoryPath,
    required this.documentsDirectoryPath,
  });

  final ProfileId profileId;
  final String databasePath;
  final String databaseDirectoryPath;
  final String receiptDirectoryPath;
  final String documentsDirectoryPath;
}

/// Read-only resolver. It never creates directories or changes canonical data.
/// Missing, linked, special, or path-escaped entries fail closed.
class RestoreCompensationCanonicalProfilePathResolver {
  RestoreCompensationCanonicalProfilePathResolver({
    required SqlCipherProfileDatabaseFactory databaseFactory,
    Future<Directory> Function()? documentsDirectoryProvider,
    Future<String> Function()? databasesPathProvider,
  })  : _databaseFactory = databaseFactory,
        _documentsDirectoryProvider =
            documentsDirectoryProvider ?? getApplicationDocumentsDirectory,
        _databasesPathProvider =
            databasesPathProvider ?? cipher.getDatabasesPath;

  final SqlCipherProfileDatabaseFactory _databaseFactory;
  final Future<Directory> Function() _documentsDirectoryProvider;
  final Future<String> Function() _databasesPathProvider;

  Future<CanonicalProfileRecoveryPaths> resolve(ProfileId profileId) async {
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    ).hasMatch(profileId.value)) {
      throw ArgumentError('Profile ID is not a canonical UUIDv4.');
    }

    final databaseRootPath = p.normalize(p.absolute(
      await _databasesPathProvider(),
    ));
    final databasePath = p.normalize(p.absolute(
      await _databaseFactory.databaseFilePathForRecovery(profileId),
    ));
    final expectedDatabasePath =
        p.join(databaseRootPath, 'p_${profileId.value}.db');
    if (databasePath != expectedDatabasePath ||
        p.dirname(databasePath) != databaseRootPath) {
      throw StateError(
          'Database path does not match the canonical profile layout.');
    }
    await _requireRealDirectory(databaseRootPath, 'Database directory');
    await _requireRegularFile(databasePath, 'Profile database');

    final documents = await _documentsDirectoryProvider();
    final documentsPath = p.normalize(p.absolute(documents.path));
    await _requireRealDirectory(documentsPath, 'Documents directory');

    final privateReceipts = p.join(documentsPath, 'private_receipts');
    final receiptDirectory = p.join(privateReceipts, profileId.value);
    await _requireRealDirectory(privateReceipts, 'Private receipt root');
    await _requireRealDirectory(receiptDirectory, 'Profile receipt directory');

    if (p.dirname(receiptDirectory) != privateReceipts ||
        p.dirname(privateReceipts) != documentsPath) {
      throw StateError(
          'Receipt path does not match the canonical profile layout.');
    }

    return CanonicalProfileRecoveryPaths(
      profileId: profileId,
      databasePath: databasePath,
      databaseDirectoryPath: databaseRootPath,
      receiptDirectoryPath: receiptDirectory,
      documentsDirectoryPath: documentsPath,
    );
  }

  Future<void> _requireRealDirectory(String path, String label) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
          '$label is missing or is not a real directory.', path);
    }
  }

  Future<void> _requireRegularFile(String path, String label) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
          '$label is missing or is not a regular file.', path);
    }
  }
}
