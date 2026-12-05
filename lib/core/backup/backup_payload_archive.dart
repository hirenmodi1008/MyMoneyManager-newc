import 'dart:convert';
import 'dart:typed_data';

/// A bounded, path-safe archive for assembling one profile's backup payload.
///
/// The archive stores named byte entries (for example `profile.db`,
/// `receipts/<id>.enc`, and key-envelope files). Encrypt the returned bytes
/// with [EncryptedBackupContainer] before writing them to external storage.
class BackupPayloadArchive {
  static const List<int> _magic = [0x4d, 0x4d, 0x50, 0x59]; // MMPY
  static const int _version = 1;
  static const int _maxManifestBytes = 1024 * 1024;
  static const int _maxEntries = 10000;
  static const int _maxNameBytes = 1024;

  /// Encodes named entries into a portable payload.
  ///
  /// Entry names must be relative, unique, and use forward slashes. No file
  /// paths are opened by this class. The caller supplies bytes after reading
  /// them from the app-private backup staging area.
  Uint8List encode(Map<String, List<int>> entries) {
    if (entries.isEmpty || entries.length > _maxEntries) {
      throw ArgumentError(
          'Backup must contain between 1 and $_maxEntries entries.');
    }
    final names = entries.keys.toList()..sort();
    final manifestEntries = <Map<String, Object>>[];
    var totalDataLength = 0;
    for (final name in names) {
      _validateName(name);
      final bytes = entries[name]!;
      if (bytes.isEmpty) {
        throw ArgumentError('Backup entry "$name" is empty.');
      }
      totalDataLength += bytes.length;
      manifestEntries.add({
        'name': name,
        'length': bytes.length,
      });
    }
    final manifest = utf8.encode(jsonEncode({
      'v': _version,
      'entries': manifestEntries,
    }));
    if (manifest.length > _maxManifestBytes) {
      throw ArgumentError('Backup manifest is too large.');
    }
    final header = <int>[
      ..._magic,
      _version,
      (manifest.length >> 24) & 0xff,
      (manifest.length >> 16) & 0xff,
      (manifest.length >> 8) & 0xff,
      manifest.length & 0xff,
      ...manifest,
    ];
    final output = BytesBuilder(copy: false)..add(header);
    for (final name in names) {
      output.add(entries[name]!);
    }
    return output.takeBytes();
  }

  /// Decodes and validates the archive without writing any files.
  ///
  /// The caller must write entries only beneath an app-private staging folder,
  /// and should reject an archive unless the enclosing encrypted container
  /// has already authenticated successfully.
  Map<String, Uint8List> decode(List<int> payload) {
    const headerLength = 9;
    if (payload.length < headerLength) {
      throw const FormatException('Backup payload is truncated.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (payload[i] != _magic[i]) {
        throw const FormatException('Backup payload header is invalid.');
      }
    }
    if (payload[4] != _version) {
      throw const FormatException('Backup payload version is unsupported.');
    }
    final manifestLength = (payload[5] << 24) |
        (payload[6] << 16) |
        (payload[7] << 8) |
        payload[8];
    if (manifestLength <= 0 ||
        manifestLength > _maxManifestBytes ||
        payload.length < headerLength + manifestLength) {
      throw const FormatException('Backup payload manifest length is invalid.');
    }
    final manifestBytes =
        payload.sublist(headerLength, headerLength + manifestLength);
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(manifestBytes));
    } on FormatException {
      throw const FormatException('Backup payload manifest is malformed.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['v'] != _version ||
        decoded['entries'] is! List) {
      throw const FormatException('Backup payload manifest schema is invalid.');
    }
    final rawEntries = decoded['entries'] as List;
    if (rawEntries.isEmpty || rawEntries.length > _maxEntries) {
      throw const FormatException('Backup payload entry count is invalid.');
    }

    var cursor = headerLength + manifestLength;
    final result = <String, Uint8List>{};
    for (final raw in rawEntries) {
      if (raw is! Map<String, dynamic> ||
          raw['name'] is! String ||
          raw['length'] is! int) {
        throw const FormatException(
            'Backup payload entry metadata is invalid.');
      }
      final name = raw['name'] as String;
      final length = raw['length'] as int;
      try {
        _validateName(name);
      } on ArgumentError {
        throw const FormatException(
            'Backup payload contains an unsafe entry name.');
      }
      if (result.containsKey(name) ||
          length <= 0 ||
          cursor + length > payload.length) {
        throw const FormatException(
            'Backup payload entry length or name is invalid.');
      }
      result[name] =
          Uint8List.fromList(payload.sublist(cursor, cursor + length));
      cursor += length;
    }
    if (cursor != payload.length) {
      throw const FormatException(
          'Backup payload has unexpected trailing bytes.');
    }
    return result;
  }

  void _validateName(String name) {
    final bytes = utf8.encode(name);
    if (name.isEmpty ||
        bytes.length > _maxNameBytes ||
        name.startsWith('/') ||
        name.startsWith(r'\') ||
        name.contains(r'\') ||
        name
            .split('/')
            .any((part) => part.isEmpty || part == '.' || part == '..') ||
        name.contains(':')) {
      throw ArgumentError.value(
          name, 'entryName', 'Backup entry name is unsafe.');
    }
  }
}
