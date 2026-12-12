import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_database_session_controller.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';

void main() {
  test('clears envelope and native-open key buffers after profile open', () async {
    final keyBuffer = List<int>.filled(32, 0x5a);
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => keyBuffer);
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    await controller.openProfile(
      profileId: ProfileId('profile-key-clear'),
      masterPassword: 'test-password',
    );

    expect(keyBuffer, everyElement(0));
    await controller.closeAll();
  });

  test(
      'coalesces same-profile opens and rejects a concurrent different profile',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 5));
    final factory = _BlockingDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final openingA = controller.openProfile(
      profileId: ProfileId('profile-a'),
      masterPassword: 'test-password',
    );
    await factory.openStarted.future;

    final duplicateA = controller.openProfile(
      profileId: ProfileId('profile-a'),
      masterPassword: 'test-password',
    );
    expect(identical(openingA, duplicateA), isTrue);

    await expectLater(
      controller.openProfile(
        profileId: ProfileId('profile-b'),
        masterPassword: 'test-password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(factory.openCalls, 1);

    final handle = _FakeHandle(ProfileId('profile-a'));
    factory.openResult.complete(handle);
    expect(await openingA, same(handle));
    expect(await duplicateA, same(handle));
    expect(controller.activeProfileId, ProfileId('profile-a'));
    expect(controller.openProfileIds, [ProfileId('profile-a')]);
  });

  test(
      'adopting a new profile handle is rejected while another profile is active',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 2));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );
    await controller.openProfile(
      profileId: ProfileId('profile-current'),
      masterPassword: 'test-password',
    );

    expect(
      () => controller
          .adoptCreatedHandle(_FakeHandle(ProfileId('profile-created'))),
      throwsA(isA<StateError>()),
    );
    expect(controller.activeProfileId, ProfileId('profile-current'));
    expect(controller.openProfileIds, [ProfileId('profile-current')]);
  });

  test(
      'switchProfile closes the previous handle before opening the next profile',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 2));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final first = await controller.openProfile(
      profileId: ProfileId('profile-one'),
      masterPassword: 'test-password',
    ) as _FakeHandle;
    final second = await controller.switchProfile(
      profileId: ProfileId('profile-two'),
      masterPassword: 'test-password',
    );

    expect(first.closed, isTrue);
    expect(second.ownerProfileId, ProfileId('profile-two'));
    expect(controller.activeProfileId, ProfileId('profile-two'));
    expect(controller.openProfileIds, [ProfileId('profile-two')]);
  });

  test(
      'wrong password cannot close the currently active profile during switch',
      () async {
    var allowCredential = true;
    final credentials = _FakeCredentials(() async => allowCredential);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 4));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final first = await controller.openProfile(
      profileId: ProfileId('profile-kept-open'),
      masterPassword: 'correct-password',
    ) as _FakeHandle;
    allowCredential = false;

    await expectLater(
      controller.switchProfile(
        profileId: ProfileId('profile-target'),
        masterPassword: 'wrong-password',
      ),
      throwsA(isA<StateError>()),
    );

    expect(first.closed, isFalse);
    expect(controller.activeProfileId, ProfileId('profile-kept-open'));
    expect(controller.openProfileIds, [ProfileId('profile-kept-open')]);
    expect(factory.openCalls, 1);
  });

  test(
      'switch waits for credential verification before closing active profile',
      () async {
    final verification = Completer<bool>();
    final verificationStarted = Completer<void>();
    var verifyCalls = 0;
    final credentials = _FakeCredentials(() {
      verifyCalls++;
      if (verifyCalls == 1) return Future.value(true);
      verificationStarted.complete();
      return verification.future;
    });
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 5));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final first = await controller.openProfile(
      profileId: ProfileId('profile-current'),
      masterPassword: 'password',
    ) as _FakeHandle;
    final switching = controller.switchProfile(
      profileId: ProfileId('profile-next'),
      masterPassword: 'password',
    );
    await verificationStarted.future;

    expect(first.closed, isFalse);
    expect(controller.activeProfileId, ProfileId('profile-current'));

    verification.complete(true);
    final second = await switching;

    expect(first.closed, isTrue);
    expect(second.ownerProfileId, ProfileId('profile-next'));
    expect(controller.activeProfileId, ProfileId('profile-next'));
    expect(factory.openCalls, 2);
  });

  test(
      'two profiles keep accounts categories and transactions isolated across switches',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 11));
    final factory = _IsolatedDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final personal = await controller.openProfile(
      profileId: ProfileId('profile-personal'),
      masterPassword: 'test-password',
    );
    await personal.insert('accounts', {'name': 'Personal Bank'});
    await personal.insert('categories', {'name': 'Groceries'});
    await personal.insert('transactions', {'description': 'Personal expense'});

    final shop = await controller.switchProfile(
      profileId: ProfileId('profile-shop'),
      masterPassword: 'test-password',
    );
    await shop.insert('accounts', {'name': 'Shop Current Account'});
    await shop.insert('categories', {'name': 'Inventory'});
    await shop.insert('transactions', {'description': 'Stock purchase'});

    final reopenedPersonal = await controller.switchProfile(
      profileId: ProfileId('profile-personal'),
      masterPassword: 'test-password',
    );
    expect(
      await reopenedPersonal.query('accounts'),
      [{'name': 'Personal Bank'}],
    );
    expect(
      await reopenedPersonal.query('categories'),
      [{'name': 'Groceries'}],
    );
    expect(
      await reopenedPersonal.query('transactions'),
      [{'description': 'Personal expense'}],
    );

    final reopenedShop = await controller.switchProfile(
      profileId: ProfileId('profile-shop'),
      masterPassword: 'test-password',
    );
    expect(
      await reopenedShop.query('accounts'),
      [{'name': 'Shop Current Account'}],
    );
    expect(
      await reopenedShop.query('categories'),
      [{'name': 'Inventory'}],
    );
    expect(
      await reopenedShop.query('transactions'),
      [{'description': 'Stock purchase'}],
    );
    expect(controller.activeProfileId, ProfileId('profile-shop'));
    expect(controller.openProfileIds, [ProfileId('profile-shop')]);
  });

  test('direct open cannot leave two different profiles active', () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 4));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final first = await controller.openProfile(
      profileId: ProfileId('profile-first'),
      masterPassword: 'test-password',
    );
    expect(first.ownerProfileId, ProfileId('profile-first'));

    await expectLater(
      controller.openProfile(
        profileId: ProfileId('profile-second'),
        masterPassword: 'test-password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(controller.activeProfileId, ProfileId('profile-first'));
    expect(controller.openProfileIds, [ProfileId('profile-first')]);
  });

  test('closeProfile cancels an in-flight open for that profile', () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 6));
    final factory = _DelayedDatabaseFactory(Completer<ProfileDatabaseHandle>());
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final opening = controller.openProfile(
      profileId: ProfileId('profile-close'),
      masterPassword: 'test-password',
    );
    await factory.openStarted.future;
    final closing = controller.closeProfile(ProfileId('profile-close'));
    final handle = _FakeHandle(ProfileId('profile-close'));
    factory.openResult.complete(handle);

    await closing;
    await expectLater(opening, throwsA(isA<StateError>()));
    expect(handle.closed, isTrue);
    expect(controller.activeProfileId, isNull);
  });

  test('failed profile close retains handle and active profile for retry',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 6));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );
    final handle = await controller.openProfile(
      profileId: ProfileId('profile-close-retry'),
      masterPassword: 'test-password',
    ) as _FakeHandle;
    handle.failCloseCount = 1;

    await expectLater(
      controller.closeProfile(ProfileId('profile-close-retry')),
      throwsA(isA<StateError>()),
    );

    expect(handle.closed, isFalse);
    expect(controller.activeProfileId, ProfileId('profile-close-retry'));
    expect(controller.activeDatabaseHandle, same(handle));
    expect(controller.openProfileIds, [ProfileId('profile-close-retry')]);

    await controller.closeProfile(ProfileId('profile-close-retry'));

    expect(handle.closed, isTrue);
    expect(controller.activeProfileId, isNull);
    expect(controller.activeDatabaseHandle, isNull);
    expect(controller.openProfileIds, isEmpty);
  });

  test('session lock during replacement never reactivates a closed handle',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 6));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );
    final previous = _BlockingCloseHandle(
      ProfileId('profile-replacement-lock-old'),
    );
    controller.adoptCreatedHandle(previous);
    final created = _FakeHandle(
      ProfileId('profile-replacement-lock-new'),
    );

    final replacing = controller.replaceActiveWithCreatedHandle(created);
    final replacementExpectation = expectLater(
      replacing,
      throwsA(isA<StateError>()),
    );
    await previous.closeStarted.future;

    final locking = controller.closeAll();
    previous.allowClose.complete();

    await locking;
    await replacementExpectation;

    expect(previous.closed, isTrue);
    expect(created.closed, isTrue);
    expect(controller.activeProfileId, isNull);
    expect(controller.activeDatabaseHandle, isNull);
    expect(controller.openProfileIds, isEmpty);
  });

  test('replacement closes old profile and activates the created handle',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 6));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );
    final previous = await controller.openProfile(
      profileId: ProfileId('profile-replacement-success-old'),
      masterPassword: 'test-password',
    ) as _FakeHandle;
    final created = _FakeHandle(ProfileId('profile-replacement-success-new'));

    await controller.replaceActiveWithCreatedHandle(created);

    expect(previous.closed, isTrue);
    expect(created.closed, isFalse);
    expect(controller.activeProfileId, created.ownerProfileId);
    expect(controller.activeDatabaseHandle, same(created));
    expect(controller.openProfileIds, [created.ownerProfileId]);
    await controller.closeAll();
  });

  test(
      'replacement retains both handles when previous profile close fails',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 6));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );
    final previous = await controller.openProfile(
      profileId: ProfileId('profile-replacement-old'),
      masterPassword: 'test-password',
    ) as _FakeHandle;
    previous.failCloseCount = 1;
    final created = _FakeHandle(ProfileId('profile-replacement-new'));

    await expectLater(
      controller.replaceActiveWithCreatedHandle(created),
      throwsA(isA<StateError>()),
    );

    expect(previous.closed, isFalse);
    expect(created.closed, isFalse);
    expect(controller.activeProfileId, ProfileId('profile-replacement-old'));
    expect(
      controller.openProfileIds,
      [
        ProfileId('profile-replacement-old'),
        ProfileId('profile-replacement-new'),
      ],
    );

    await controller.closeAll();

    expect(previous.closed, isTrue);
    expect(created.closed, isTrue);
    expect(controller.activeProfileId, isNull);
    expect(controller.openProfileIds, isEmpty);
  });

  test('failed closeAll retains active handle so lock can be retried',
      () async {
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 6));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );
    final handle = await controller.openProfile(
      profileId: ProfileId('profile-lock-retry'),
      masterPassword: 'test-password',
    ) as _FakeHandle;
    handle.failCloseCount = 1;

    await expectLater(controller.closeAll(), throwsA(isA<StateError>()));

    expect(handle.closed, isFalse);
    expect(controller.activeProfileId, ProfileId('profile-lock-retry'));
    expect(controller.activeDatabaseHandle, same(handle));
    expect(controller.openProfileIds, [ProfileId('profile-lock-retry')]);

    await controller.closeAll();

    expect(handle.closed, isTrue);
    expect(controller.activeProfileId, isNull);
    expect(controller.activeDatabaseHandle, isNull);
    expect(controller.openProfileIds, isEmpty);
  });

  test('a lock invalidates an open waiting for credential verification',
      () async {
    final verify = Completer<bool>();
    final credentials = _FakeCredentials(() => verify.future);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 7));
    final factory = _FakeDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final opening = controller.openProfile(
      profileId: ProfileId('profile-a'),
      masterPassword: 'test-password',
    );
    final closing = controller.closeAll();
    verify.complete(true);

    await closing;
    await expectLater(opening, throwsA(isA<StateError>()));
    expect(factory.openCalls, 0);
    expect(controller.activeProfileId, isNull);
  });

  test('a stale verification does not block a new open after close completes',
      () async {
    final firstVerify = Completer<bool>();
    final firstVerifyStarted = Completer<void>();
    var verifyCalls = 0;
    final credentials = _FakeCredentials(() {
      verifyCalls++;
      if (verifyCalls == 1) {
        firstVerifyStarted.complete();
        return firstVerify.future;
      }
      return Future.value(true);
    });
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 8));
    final factory = _SequentialDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final staleOpen = controller.openProfile(
      profileId: ProfileId('profile-a'),
      masterPassword: 'old-attempt',
    );
    await firstVerifyStarted.future;
    await controller.closeAll();

    final freshHandle = await controller.openProfile(
      profileId: ProfileId('profile-b'),
      masterPassword: 'fresh-attempt',
    );
    expect(freshHandle.ownerProfileId, ProfileId('profile-b'));

    firstVerify.complete(true);
    await expectLater(staleOpen, throwsA(isA<StateError>()));
    expect(controller.activeProfileId, ProfileId('profile-b'));
    expect(factory.openCalls, 1);
  });

  test('closes a native handle returned after the session has locked',
      () async {
    final nativeOpen = Completer<ProfileDatabaseHandle>();
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() async => List<int>.filled(32, 3));
    final factory = _DelayedDatabaseFactory(nativeOpen);
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final opening = controller.openProfile(
      profileId: ProfileId('profile-c'),
      masterPassword: 'test-password',
    );
    await factory.openStarted.future;
    await controller.closeAll();

    final handle = _FakeHandle(ProfileId('profile-c'));
    nativeOpen.complete(handle);
    await expectLater(opening, throwsA(isA<StateError>()));
    expect(handle.closed, isTrue);
    expect(controller.activeProfileId, isNull);
  });

  test('a lock invalidates an open waiting for key-envelope unwrapping',
      () async {
    final unwrap = Completer<List<int>>();
    final unwrapStarted = Completer<void>();
    final credentials = _FakeCredentials(() async => true);
    final envelopes = _FakeEnvelopes(() {
      if (!unwrapStarted.isCompleted) unwrapStarted.complete();
      return unwrap.future;
    });
    final factory = _FakeDatabaseFactory();
    final controller = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final opening = controller.openProfile(
      profileId: ProfileId('profile-b'),
      masterPassword: 'test-password',
    );
    // Wait until credential verification has completed and envelope unwrap began.
    await unwrapStarted.future;
    final closing = controller.closeAll();
    unwrap.complete(List<int>.filled(32, 9));

    await closing;
    await expectLater(opening, throwsA(isA<StateError>()));
    expect(factory.openCalls, 0);
  });
}

class _MemoryCredentialStore implements MasterCredentialStore {
  @override
  Future<String?> readRecord() async => null;
  @override
  Future<void> writeRecord(String record) async {}
  @override
  Future<void> deleteRecord() async {}
}

class _FakeCredentials extends MasterCredentialService {
  _FakeCredentials(this.verifyCallback)
      : super(store: _MemoryCredentialStore());
  final Future<bool> Function() verifyCallback;
  @override
  Future<bool> verify(String password) => verifyCallback();
}

class _FakeEnvelopes extends ProfileKeyEnvelopeService {
  _FakeEnvelopes(this.unwrapCallback)
      : super(
          credentialStore: _MemoryCredentialStore(),
          envelopeStore: _MemoryEnvelopeStore(),
        );
  final Future<List<int>> Function() unwrapCallback;
  @override
  Future<List<int>> unwrapDatabaseKey({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  }) =>
      unwrapCallback();
}

class _MemoryEnvelopeStore implements ProfileKeyEnvelopeStore {
  @override
  Future<bool> contains(ProfileId profileId) async => false;
  @override
  Future<void> delete(ProfileId profileId) async {}
  @override
  Future<String?> read(ProfileId profileId) async => null;
  @override
  Future<void> write(ProfileId profileId, String envelope) async {}
}

class _IsolatedDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  final Map<String, Map<String, List<Map<String, Object?>>>> data = {};

  @override
  Future<ProfileDatabaseHandle> open(
      ProfileId profileId, List<int> databaseKey) async {
    final profileData = data.putIfAbsent(profileId.value, () => {});
    return _IsolatedDatabaseHandle(profileId, profileData);
  }

  @override
  Future<void> closeAll() async {}
}

class _IsolatedDatabaseHandle implements ProfileDatabaseHandle {
  _IsolatedDatabaseHandle(this.ownerProfileId, this._data);
  @override
  final ProfileId ownerProfileId;
  final Map<String, List<Map<String, Object?>>> _data;
  bool _closed = false;

  void _ensureOpen() {
    if (_closed) throw StateError('Database handle is closed.');
  }

  @override
  Future<void> close() async {
    _closed = true;
  }

  @override
  Future<void> verifyIntegrity() async {}

  @override
  Future<int> insert(String table, Map<String, Object?> values) async {
    _ensureOpen();
    final rows = _data.putIfAbsent(table, () => []);
    rows.add(Map<String, Object?>.of(values));
    return rows.length;
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) async {
    _ensureOpen();
    final rows = _data[table] ?? const <Map<String, Object?>>[];
    final selected = rows.map((row) {
      if (columns == null) return Map<String, Object?>.of(row);
      return <String, Object?>{
        for (final column in columns)
          if (row.containsKey(column)) column: row[column],
      };
    }).toList(growable: false);
    return limit == null ? selected : selected.take(limit).toList();
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) async {
    _ensureOpen();
    return 0;
  }

  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) async {
    _ensureOpen();
    return 0;
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    _ensureOpen();
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    _ensureOpen();
    return [];
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(ProfileDatabaseHandle txn) action,
  ) =>
      action(this);
}

class _FakeDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  int openCalls = 0;
  @override
  Future<ProfileDatabaseHandle> open(
      ProfileId profileId, List<int> databaseKey) async {
    openCalls++;
    throw StateError(
        'Unexpected database open in lifecycle cancellation test.');
  }

  @override
  Future<void> closeAll() async {}
}

class _SequentialDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  int openCalls = 0;

  @override
  Future<ProfileDatabaseHandle> open(
      ProfileId profileId, List<int> databaseKey) async {
    openCalls++;
    return _FakeHandle(profileId);
  }

  @override
  Future<void> closeAll() async {}
}

class _BlockingDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  final Completer<void> openStarted = Completer<void>();
  final Completer<ProfileDatabaseHandle> openResult =
      Completer<ProfileDatabaseHandle>();
  int openCalls = 0;

  @override
  Future<ProfileDatabaseHandle> open(
      ProfileId profileId, List<int> databaseKey) {
    openCalls++;
    if (!openStarted.isCompleted) openStarted.complete();
    return openResult.future;
  }

  @override
  Future<void> closeAll() async {}
}

class _DelayedDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  _DelayedDatabaseFactory(this.openResult);
  final Completer<ProfileDatabaseHandle> openResult;
  final Completer<void> openStarted = Completer<void>();
  @override
  Future<ProfileDatabaseHandle> open(
      ProfileId profileId, List<int> databaseKey) {
    if (!openStarted.isCompleted) openStarted.complete();
    return openResult.future;
  }

  @override
  Future<void> closeAll() async {}
}

class _BlockingCloseHandle implements ProfileDatabaseHandle {
  _BlockingCloseHandle(this.ownerProfileId);

  @override
  final ProfileId ownerProfileId;
  final Completer<void> closeStarted = Completer<void>();
  final Completer<void> allowClose = Completer<void>();
  bool closed = false;

  @override
  Future<void> close() async {
    if (!closeStarted.isCompleted) closeStarted.complete();
    await allowClose.future;
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHandle implements ProfileDatabaseHandle {
  _FakeHandle(this.ownerProfileId);
  @override
  final ProfileId ownerProfileId;
  bool closed = false;
  int failCloseCount = 0;
  @override
  Future<void> close() async {
    if (failCloseCount > 0) {
      failCloseCount--;
      throw StateError('Injected native close failure.');
    }
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
