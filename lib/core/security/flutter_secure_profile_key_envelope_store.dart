import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../profiles/profile_id.dart';
import 'profile_key_envelope_service.dart';

/// Stores only AES-GCM-wrapped profile keys in platform secure storage.
class FlutterSecureProfileKeyEnvelopeStore
    implements ProfileKeyEnvelopeStore, ProfileKeyEnvelopeInventory {
  FlutterSecureProfileKeyEnvelopeStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _prefix = 'mmm.profile.dbkey.envelope.v1.';
  String _key(ProfileId id) => '$_prefix${id.value}';

  @override
  Future<String?> read(ProfileId profileId) =>
      _storage.read(key: _key(profileId));
  @override
  Future<void> write(ProfileId profileId, String envelope) =>
      _storage.write(key: _key(profileId), value: envelope);
  @override
  Future<void> delete(ProfileId profileId) =>
      _storage.delete(key: _key(profileId));
  @override
  Future<bool> contains(ProfileId profileId) =>
      _storage.containsKey(key: _key(profileId));

  @override
  Future<Set<ProfileId>> listProfileIdsWithEnvelopes() async {
    final all = await _storage.readAll();
    final ids = <ProfileId>{};
    for (final entry in all.entries) {
      if (!entry.key.startsWith(_prefix)) continue;
      final suffix = entry.key.substring(_prefix.length);
      if (suffix.isEmpty) continue;
      // Presence itself is relevant to the audit, even when the stored value
      // is empty or corrupted. The verifier will report decryption failure.
      ids.add(ProfileId(suffix));
    }
    return Set<ProfileId>.unmodifiable(ids);
  }
}
