import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

/// Uploads already-encrypted .mmbak archives to the signed-in user's Drive.
///
/// Uses the narrow `drive.file` scope. Files are created in the user's Drive
/// root and are private by default. No master password, backup password,
/// database key, or decrypted financial data is sent to Google.
class GoogleDriveBackupService {
  GoogleDriveBackupService({
    GoogleSignIn? googleSignIn,
    http.Client? client,
    String? serverClientId,
    String? clientId,
  })  : _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
        _client = client ?? http.Client(),
        _serverClientId = serverClientId ??
            const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
        _clientId =
            clientId ?? const String.fromEnvironment('GOOGLE_CLIENT_ID');

  static const driveFileScope = 'https://www.googleapis.com/auth/drive.file';
  static const _apiBase = 'https://www.googleapis.com/upload/drive/v3/files';

  final GoogleSignIn _googleSignIn;
  final http.Client _client;
  final String _serverClientId;
  final String _clientId;

  static Future<void>? _initializeFuture;

  Future<void> _initialize() {
    return _initializeFuture ??= _googleSignIn.initialize(
      clientId: _clientId.isEmpty ? null : _clientId,
      serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
    );
  }

  Future<String> _accessToken() async {
    await _initialize();
    final account = await _googleSignIn.authenticate(
      scopeHint: const [driveFileScope],
    );
    final authorization = await account.authorizationClient.authorizeScopes(
      const [driveFileScope],
    );
    final token = authorization.accessToken;
    if (token.isEmpty) {
      throw StateError(
          'Google Drive authorization did not return an access token.');
    }
    return token;
  }

  Future<GoogleDriveUploadReceipt> uploadEncryptedBackup({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (bytes.isEmpty) throw ArgumentError('Backup file is empty.');
    if (!fileName.endsWith('.mmbak') ||
        fileName.contains('/') ||
        fileName.contains(r'\')) {
      throw ArgumentError('Invalid encrypted backup filename.');
    }

    final token = await _accessToken();
    final boundary =
        'mmbak_${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    final metadata = utf8.encode(jsonEncode({
      'name': fileName,
      'mimeType': 'application/octet-stream',
      'parents': ['root'],
      'description': 'Encrypted My Money Manager profile backup',
    }));
    final prefix = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n',
    );
    final middle = utf8.encode(
      '\r\n--$boundary\r\n'
      'Content-Type: application/octet-stream\r\n'
      'Content-Transfer-Encoding: binary\r\n\r\n',
    );
    final suffix = utf8.encode('\r\n--$boundary--');

    final body = Uint8List(
      prefix.length +
          metadata.length +
          middle.length +
          bytes.length +
          suffix.length,
    );
    var offset = 0;
    for (final part in [prefix, metadata, middle, bytes, suffix]) {
      body.setRange(offset, offset + part.length, part);
      offset += part.length;
    }

    final request = http.Request(
      'POST',
      Uri.parse(
          '$_apiBase?uploadType=multipart&fields=id,name,size,createdTime'),
    )
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Content-Type': 'multipart/related; boundary=$boundary',
        'Content-Length': body.length.toString(),
      })
      ..bodyBytes = body;

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = _safeErrorMessage(response.body);
      throw StateError(
        'Google Drive upload failed (${response.statusCode}): $detail',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['id'] is! String ||
        (decoded['id'] as String).isEmpty) {
      throw const FormatException(
          'Google Drive returned an invalid upload receipt.');
    }
    return GoogleDriveUploadReceipt(
      fileId: decoded['id'] as String,
      fileName: decoded['name'] as String? ?? fileName,
      sizeBytes:
          int.tryParse(decoded['size']?.toString() ?? '') ?? bytes.length,
      createdTime: DateTime.tryParse(decoded['createdTime'] as String? ?? ''),
    );
  }

  Future<List<GoogleDriveBackupFile>> listEncryptedBackups({
    int pageSize = 50,
  }) async {
    if (pageSize < 1 || pageSize > 100) {
      throw ArgumentError.value(
          pageSize, 'pageSize', 'Must be between 1 and 100.');
    }
    final token = await _accessToken();
    final files = <GoogleDriveBackupFile>[];
    String? pageToken;
    do {
      final query = <String, String>{
        'q': "trashed = false and name contains 'my_money_manager_'",
        'pageSize': pageSize.toString(),
        'orderBy': 'createdTime desc',
        'fields': 'nextPageToken,files(id,name,size,createdTime,mimeType)',
        if (pageToken != null) 'pageToken': pageToken,
      };
      final uri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/files',
        query,
      );
      final response = await _client.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Google Drive backup list failed (${response.statusCode}): '
          '${_safeErrorMessage(response.body)}',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['files'] is! List) {
        throw const FormatException(
            'Google Drive returned an invalid file list.');
      }
      for (final item in decoded['files'] as List) {
        if (item is! Map<String, dynamic>) continue;
        final id = item['id'];
        final name = item['name'];
        if (id is! String ||
            id.isEmpty ||
            name is! String ||
            !name.startsWith('my_money_manager_') ||
            !name.endsWith('.mmbak')) {
          continue;
        }
        files.add(GoogleDriveBackupFile(
          fileId: id,
          fileName: name,
          sizeBytes: int.tryParse(item['size']?.toString() ?? '') ?? 0,
          createdTime: DateTime.tryParse(item['createdTime'] as String? ?? ''),
        ));
      }
      pageToken = decoded['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return files;
  }

  Future<Uint8List> downloadEncryptedBackup({
    required GoogleDriveBackupFile file,
  }) async {
    if (file.fileId.isEmpty ||
        !file.fileName.startsWith('my_money_manager_') ||
        !file.fileName.endsWith('.mmbak')) {
      throw ArgumentError('This is not a supported My Money Manager backup.');
    }
    final token = await _accessToken();
    final uri = Uri.https(
      'www.googleapis.com',
      '/drive/v3/files/${Uri.encodeComponent(file.fileId)}',
      const {'alt': 'media'},
    );
    final response = await _client.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Google Drive download failed (${response.statusCode}): '
        '${_safeErrorMessage(response.body)}',
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw const FormatException('The selected Google Drive backup is empty.');
    }
    return Uint8List.fromList(response.bodyBytes);
  }

  String _safeErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String && message.isNotEmpty) return message;
        }
      }
    } catch (_) {
      // Avoid exposing arbitrary HTML or response bodies in the UI.
    }
    return 'Check internet access, Google Drive API setup, and account permissions.';
  }

  @visibleForTesting
  void close() => _client.close();
}

class GoogleDriveUploadReceipt {
  const GoogleDriveUploadReceipt({
    required this.fileId,
    required this.fileName,
    required this.sizeBytes,
    required this.createdTime,
  });

  final String fileId;
  final String fileName;
  final int sizeBytes;
  final DateTime? createdTime;
}

class GoogleDriveBackupFile {
  const GoogleDriveBackupFile({
    required this.fileId,
    required this.fileName,
    required this.sizeBytes,
    required this.createdTime,
  });

  final String fileId;
  final String fileName;
  final int sizeBytes;
  final DateTime? createdTime;
}
