import '../database/profile_database.dart';
import '../database/sqlcipher_profile_database_factory.dart';
import '../profiles/profile_id.dart';
import 'master_credential_service.dart';
import 'profile_key_envelope_service.dart';

/// Owns database handles for the current authenticated app session.
///
/// A profile database is opened only after the master password is verified and
/// its profile-bound AES-GCM key envelope is successfully unwrapped.
class ProfileDatabaseSessionController {
  ProfileDatabaseSessionController({
    required MasterCredentialService credentials,
    required ProfileKeyEnvelopeService envelopes,
    required SqlCipherProfileDatabaseFactory databaseFactory,
  })  : _credentials = credentials,
        _envelopes = envelopes,
        _databaseFactory = databaseFactory;

  final MasterCredentialService _credentials;
  final ProfileKeyEnvelopeService _envelopes;
  final SqlCipherProfileDatabaseFactory _databaseFactory;
  final Map<String, ProfileDatabaseHandle> _handles = {};
  final Map<String, Future<void>> _profileCloseOperations = {};

  bool _closing = false;
  int _lifecycleGeneration = 0;
  Future<void>? _closeAllOperation;
  ProfileId? _activeProfileId;
  ProfileId? _openingProfileId;
  Future<ProfileDatabaseHandle>? _openingOperation;

  ProfileId? get activeProfileId => _activeProfileId;

  /// The currently selected profile's live database handle, if unlocked.
  ProfileDatabaseHandle? get activeDatabaseHandle {
    final id = _activeProfileId;
    if (id == null) return null;
    final handle = _handles[id.value];
    if (handle != null) assertProfileOwnership(requested: id, handle: handle);
    return handle;
  }

  List<ProfileId> get openProfileIds => _handles.values
      .map((handle) => handle.ownerProfileId)
      .toList(growable: false);

  Future<ProfileDatabaseHandle> openProfile({
    required ProfileId profileId,
    required String masterPassword,
  }) =>
      _openProfileRequest(
        profileId: profileId,
        masterPassword: masterPassword,
        credentialAlreadyVerified: false,
      );

  Future<ProfileDatabaseHandle> _openProfileRequest({
    required ProfileId profileId,
    required String masterPassword,
    required bool credentialAlreadyVerified,
  }) {
    if (_closing) {
      return Future.error(StateError('Database session is closing.'));
    }

    // Coalesce duplicate requests for the same profile. Reject a concurrent
    // request for a different profile rather than allowing two databases to
    // race for the single active-profile slot.
    final pending = _openingOperation;
    if (pending != null) {
      if (_openingProfileId == profileId) return pending;
      return Future.error(StateError(
        'Another profile is currently opening. Wait for it to finish before switching.',
      ));
    }

    _openingProfileId = profileId;
    late final Future<ProfileDatabaseHandle> tracked;
    tracked = _openProfileInternal(
      profileId: profileId,
      masterPassword: masterPassword,
      credentialAlreadyVerified: credentialAlreadyVerified,
    ).whenComplete(() {
      if (identical(_openingOperation, tracked)) {
        _openingOperation = null;
        _openingProfileId = null;
      }
    });
    _openingOperation = tracked;
    return tracked;
  }

  Future<ProfileDatabaseHandle> _openProfileInternal({
    required ProfileId profileId,
    required String masterPassword,
    required bool credentialAlreadyVerified,
  }) async {
    if (_activeProfileId != null && _activeProfileId != profileId) {
      throw StateError(
        'A different profile is already active. Use switchProfile to change profiles.',
      );
    }
    if (_closing) {
      throw StateError('Database session is closing.');
    }
    // Any lock/close operation invalidates work that has not yet reached the
    // native database factory. This prevents a delayed credential or envelope
    // operation from reopening a database after the app has locked.
    final generation = _lifecycleGeneration;
    void ensureCurrentSession() {
      if (_closing || generation != _lifecycleGeneration) {
        throw StateError(
            'Database opening was cancelled by a session lifecycle change.');
      }
    }

    if (!credentialAlreadyVerified) {
      final valid = await _credentials.verify(masterPassword);
      ensureCurrentSession();
      if (!valid) {
        throw StateError('Master password verification failed.');
      }
    }

    final existing = _handles[profileId.value];
    if (existing != null) {
      assertProfileOwnership(requested: profileId, handle: existing);
      return existing;
    }

    final unwrapped = await _envelopes.unwrapDatabaseKey(
      profileId: profileId,
      verifiedMasterPassword: masterPassword,
    );
    try {
      ensureCurrentSession();
      // Make a mutable transient copy so both Dart-side buffers can be cleared
      // immediately after the native SQLCipher open call returns.
      final transientKey = List<int>.from(unwrapped);
      try {
        final handle = await _databaseFactory.open(profileId, transientKey);
        assertProfileOwnership(requested: profileId, handle: handle);
        if (_closing || generation != _lifecycleGeneration) {
          await handle.close();
          throw StateError(
              'Database session was locked while opening a profile.');
        }
        _handles[profileId.value] = handle;
        _activeProfileId = profileId;
        return handle;
      } finally {
        transientKey.fillRange(0, transientKey.length, 0);
      }
    } finally {
      unwrapped.fillRange(0, unwrapped.length, 0);
    }
  }

  Future<void> closeProfile(ProfileId profileId) {
    if (_closing) return closeAll();
    if (_openingProfileId == profileId && _openingOperation != null) {
      return closeAll();
    }
    final pending = _profileCloseOperations[profileId.value];
    if (pending != null) return pending;

    final handle = _handles[profileId.value];
    if (handle == null) {
      if (_activeProfileId == profileId) _activeProfileId = null;
      return Future<void>.value();
    }

    late final Future<void> tracked;
    tracked = () async {
      // Do not detach the handle or clear active-profile state until native
      // close succeeds. On failure, callers can retry without losing the
      // controller's only reference to the still-open database.
      await handle.close();
      if (identical(_handles[profileId.value], handle)) {
        _handles.remove(profileId.value);
      }
      if (_activeProfileId == profileId) _activeProfileId = null;
    }().whenComplete(() {
      if (identical(_profileCloseOperations[profileId.value], tracked)) {
        _profileCloseOperations.remove(profileId.value);
      }
    });
    _profileCloseOperations[profileId.value] = tracked;
    return tracked;
  }

  /// Ensures only one profile database is active at a time.
  Future<ProfileDatabaseHandle> switchProfile({
    required ProfileId profileId,
    required String masterPassword,
  }) async {
    // Verify the shared master credential before closing the currently active
    // database. A typo must never lock the user out of the profile they already
    // have open.
    final valid = await _credentials.verify(masterPassword);
    if (!valid) {
      throw StateError('Master password verification failed.');
    }

    final pending = _openingOperation;
    if (pending != null && _openingProfileId != profileId) {
      // Let the current open settle first. A failed/cancelled open leaves no
      // active handle, so switching may continue safely.
      try {
        await pending;
      } catch (_) {}
    }
    if (_activeProfileId != null && _activeProfileId != profileId) {
      await closeAll();
    }
    return _openProfileRequest(
      profileId: profileId,
      masterPassword: masterPassword,
      credentialAlreadyVerified: true,
    );
  }

  /// Registers a handle returned by the profile provisioner in this session.
  void adoptCreatedHandle(ProfileDatabaseHandle handle) {
    if (_closing) {
      throw StateError('Database session is closing.');
    }
    final id = handle.ownerProfileId;
    if (_activeProfileId != null && _activeProfileId != id) {
      throw StateError(
        'A different profile is already active. Close the current session before adopting a new profile.',
      );
    }
    final previous = _handles[id.value];
    if (previous != null && !identical(previous, handle)) {
      throw StateError('A different database handle is already registered.');
    }
    _handles[id.value] = handle;
    _activeProfileId = id;
  }

  /// Replaces the active profile with a newly provisioned handle.
  ///
  /// The new handle is registered before the previous profile is closed. If
  /// closing the previous handle fails, both handles remain owned by this
  /// controller so a later close/switch retry can safely drain them.
  Future<void> replaceActiveWithCreatedHandle(
      ProfileDatabaseHandle handle) async {
    if (_closing) {
      throw StateError('Database session is closing.');
    }
    final generation = _lifecycleGeneration;
    final id = handle.ownerProfileId;
    final existing = _handles[id.value];
    if (existing != null && !identical(existing, handle)) {
      throw StateError('A different database handle is already registered.');
    }
    if (identical(existing, handle)) {
      if (_activeProfileId != id) {
        throw StateError('Created database handle is not the active profile.');
      }
      return;
    }

    final previousId = _activeProfileId;
    _handles[id.value] = handle;
    if (previousId != null && previousId != id) {
      try {
        await closeProfile(previousId);
      } catch (_) {
        // Keep both handles registered. closeAll/switchProfile can retry
        // native close without losing ownership of the newly opened handle.
        rethrow;
      }
    }
    // A lock may begin while the previous native handle is closing. Never
    // reactivate the newly created handle after that lifecycle transition.
    if (_closing || generation != _lifecycleGeneration) {
      throw StateError(
          'Profile replacement was cancelled by a session lifecycle change.');
    }
    _activeProfileId = id;
  }

  /// Called whenever the app session locks. Closes all active handles.
  Future<void> closeAll() {
    final active = _closeAllOperation;
    if (active != null) return active;

    _closing = true;
    _lifecycleGeneration++;
    // Detach an invalidated credential/envelope operation immediately. Its
    // captured generation prevents it from adopting a late native handle, but
    // it must not block a fresh open after this close operation completes.
    _openingOperation = null;
    _openingProfileId = null;
    late final Future<void> tracked;
    tracked = _closeAllInternal().whenComplete(() {
      if (identical(_closeAllOperation, tracked)) {
        _closeAllOperation = null;
        _closing = false;
      }
    });
    _closeAllOperation = tracked;
    return tracked;
  }

  Future<void> _closeAllInternal() async {
    // Let any profile-specific close settle before taking the handle snapshot.
    // If one failed, its handle remains registered and this full close retries it.
    final profileCloses = _profileCloseOperations.values.toList(growable: false);
    for (final operation in profileCloses) {
      try {
        await operation;
      } catch (_) {
        // The still-registered handle is retried in the snapshot below.
      }
    }
    final handles = _handles.entries.toList(growable: false);
    Object? firstError;
    for (final entry in handles) {
      final handle = entry.value;
      try {
        await handle.close();
        if (identical(_handles[entry.key], handle)) {
          _handles.remove(entry.key);
        }
      } catch (error) {
        // Keep the handle registered so the caller can retry native close.
        firstError ??= error;
      }
    }
    final activeId = _activeProfileId;
    if (activeId == null || !_handles.containsKey(activeId.value)) {
      _activeProfileId = null;
    }
    if (firstError == null) {
      try {
        // Only ask the factory to drain its in-flight opens/mutations after
        // every session-owned handle has closed successfully. Otherwise its
        // closeAll retry could close a retained handle behind this controller.
        await _databaseFactory.closeAll();
      } catch (error) {
        firstError ??= error;
      }
    }
    if (firstError != null) {
      throw StateError(
          'One or more profile databases could not be closed: $firstError');
    }
  }
}
