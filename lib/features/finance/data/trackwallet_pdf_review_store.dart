import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists only review decisions, keyed by the SHA-256 fingerprint of the
/// selected PDF bytes. PDF content and extracted text are never stored here.
class TrackWalletPdfReviewStore {
  TrackWalletPdfReviewStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _prefix = 'mmm.trackwallet_pdf_review.v1.';
  static const _indexKey = 'mmm.trackwallet_pdf_review.index.v1';
  static const _maxStoredLines = 10000;

  Future<String> fingerprint(List<int> pdfBytes) async {
    if (pdfBytes.isEmpty) {
      throw ArgumentError.value(
          pdfBytes.length, 'pdfBytes', 'PDF must not be empty.');
    }
    final digest = await Sha256().hash(pdfBytes);
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  String _key(String fingerprint) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint)) {
      throw ArgumentError.value(
          fingerprint, 'fingerprint', 'Invalid SHA-256 fingerprint.');
    }
    return '$_prefix$fingerprint';
  }

  Future<TrackWalletPdfReviewState> load(String fingerprint) async {
    final raw = await _storage.read(key: _key(fingerprint));
    if (raw == null) return const TrackWalletPdfReviewState.empty();
    return _decodeState(raw);
  }

  /// Lists only this feature's records. A small fingerprint index avoids a
  /// full secure-storage readAll on subsequent opens. Older installations
  /// are migrated once by discovering the legacy per-PDF keys.
  Future<List<TrackWalletPdfReviewHistoryEntry>> listHistory() async {
    var fingerprints = await _readHistoryIndex();
    if (fingerprints == null) {
      final all = await _storage.readAll();
      fingerprints = <String>[];
      for (final key in all.keys) {
        if (!key.startsWith(_prefix)) continue;
        final fingerprint = key.substring(_prefix.length);
        _key(fingerprint);
        fingerprints.add(fingerprint);
      }
      fingerprints.sort();
      await _writeHistoryIndex(fingerprints);
    }

    final entries = <TrackWalletPdfReviewHistoryEntry>[];
    final validFingerprints = <String>[];
    for (final fingerprint in fingerprints) {
      final raw = await _storage.read(key: _key(fingerprint));
      if (raw == null) continue; // Remove stale index entries below.
      final state = _decodeState(raw);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final updatedAtMillis = decoded['updatedAtMillis'];
      if (updatedAtMillis != null && updatedAtMillis is! int) {
        throw const FormatException('Saved PDF review timestamp is invalid.');
      }
      validFingerprints.add(fingerprint);
      entries.add(TrackWalletPdfReviewHistoryEntry(
        fingerprint: fingerprint,
        reviewedCount: state.reviewed.length,
        excludedCount: state.excluded.length,
        updatedAt: updatedAtMillis is int && updatedAtMillis > 0
            ? DateTime.fromMillisecondsSinceEpoch(updatedAtMillis)
            : null,
      ));
    }
    if (validFingerprints.length != fingerprints.length) {
      await _writeHistoryIndex(validFingerprints);
    }
    entries.sort((a, b) {
      final aTime = a.updatedAt?.millisecondsSinceEpoch ?? 0;
      final bTime = b.updatedAt?.millisecondsSinceEpoch ?? 0;
      return bTime.compareTo(aTime);
    });
    return List<TrackWalletPdfReviewHistoryEntry>.unmodifiable(entries);
  }

  Future<List<String>?> _readHistoryIndex() async {
    final raw = await _storage.read(key: _indexKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != 1 ||
        decoded['fingerprints'] is! List) {
      throw const FormatException('Saved PDF review history index is invalid.');
    }
    final values = decoded['fingerprints'] as List;
    final fingerprints = <String>[];
    final seen = <String>{};
    for (final value in values) {
      if (value is! String) {
        throw const FormatException(
            'Saved PDF review history index is invalid.');
      }
      _key(value);
      if (!seen.add(value)) {
        throw const FormatException(
            'Saved PDF review history index has duplicates.');
      }
      fingerprints.add(value);
    }
    return fingerprints;
  }

  Future<void> _writeHistoryIndex(List<String> fingerprints) async {
    final unique = fingerprints.toSet().toList()..sort();
    final payload = jsonEncode(<String, Object>{
      'version': 1,
      'fingerprints': unique,
    });
    await _storage.write(key: _indexKey, value: payload);
    if (await _storage.read(key: _indexKey) != payload) {
      throw StateError('Could not verify PDF review history index.');
    }
  }

  Future<void> deleteHistoryEntry(String fingerprint) async {
    final key = _key(fingerprint);
    await _storage.delete(key: key);
    if (await _storage.read(key: key) != null) {
      throw StateError('Could not delete the selected PDF review record.');
    }
    final fingerprints = await _readHistoryIndex();
    if (fingerprints != null && fingerprints.contains(fingerprint)) {
      fingerprints.remove(fingerprint);
      await _writeHistoryIndex(fingerprints);
    }
  }

  TrackWalletPdfReviewState _decodeState(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != 1 ||
        decoded['reviewed'] is! List ||
        decoded['excluded'] is! List) {
      throw const FormatException('Saved PDF review state is invalid.');
    }
    final reviewed = _readLineNumbers(decoded['reviewed'] as List);
    final excluded = _readLineNumbers(decoded['excluded'] as List);
    if (reviewed.intersection(excluded).isNotEmpty) {
      throw const FormatException('Saved PDF review decisions conflict.');
    }
    final updatedAtMillis = decoded['updatedAtMillis'];
    if (updatedAtMillis != null && updatedAtMillis is! int) {
      throw const FormatException('Saved PDF review timestamp is invalid.');
    }
    return TrackWalletPdfReviewState(
      reviewed: reviewed,
      excluded: excluded,
      updatedAt: updatedAtMillis is int && updatedAtMillis > 0
          ? DateTime.fromMillisecondsSinceEpoch(updatedAtMillis)
          : null,
    );
  }

  Future<void> save(
    String fingerprint, {
    required Set<int> reviewed,
    required Set<int> excluded,
  }) async {
    if (reviewed.length + excluded.length > _maxStoredLines ||
        reviewed.any((line) => line < 1) ||
        excluded.any((line) => line < 1) ||
        reviewed.intersection(excluded).isNotEmpty) {
      throw ArgumentError(
          'Review decisions are invalid or exceed the storage limit.');
    }
    final payload = jsonEncode(<String, Object>{
      'version': 1,
      'updatedAtMillis': DateTime.now().millisecondsSinceEpoch,
      'reviewed': (reviewed.toList()..sort()),
      'excluded': (excluded.toList()..sort()),
    });
    var fingerprints = await _readHistoryIndex();
    if (fingerprints == null) {
      final all = await _storage.readAll();
      fingerprints = <String>[];
      for (final key in all.keys) {
        if (!key.startsWith(_prefix)) continue;
        final existingFingerprint = key.substring(_prefix.length);
        _key(existingFingerprint);
        fingerprints.add(existingFingerprint);
      }
    }
    if (!fingerprints.contains(fingerprint)) fingerprints.add(fingerprint);
    await _writeHistoryIndex(fingerprints);
    await _storage.write(key: _key(fingerprint), value: payload);
    final persisted = await _storage.read(key: _key(fingerprint));
    if (persisted != payload) {
      throw StateError('Could not verify saved PDF review decisions.');
    }
  }

  Set<int> _readLineNumbers(List values) {
    if (values.length > _maxStoredLines ||
        values.any((value) => value is! int || value < 1)) {
      throw const FormatException('Saved PDF review line numbers are invalid.');
    }
    return Set<int>.unmodifiable(values.cast<int>());
  }
}

class TrackWalletPdfReviewState {
  const TrackWalletPdfReviewState({
    required this.reviewed,
    required this.excluded,
    this.updatedAt,
  });

  const TrackWalletPdfReviewState.empty()
      : reviewed = const <int>{},
        excluded = const <int>{},
        updatedAt = null;

  final Set<int> reviewed;
  final Set<int> excluded;
  final DateTime? updatedAt;
}

class TrackWalletPdfReviewHistoryEntry {
  const TrackWalletPdfReviewHistoryEntry({
    required this.fingerprint,
    required this.reviewedCount,
    required this.excludedCount,
    required this.updatedAt,
  });

  final String fingerprint;
  final int reviewedCount;
  final int excludedCount;
  final DateTime? updatedAt;
}
