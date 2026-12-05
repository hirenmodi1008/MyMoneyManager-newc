import 'package:flutter/services.dart';

/// Android-only profile-scoped lock handle for the future receipts directory
/// transaction. iOS currently has no matching method-channel implementation.
///
/// This lock alone does not authorize directory mutation or installation.
class RestoreCompensationAndroidProfileTransactionLock {
  RestoreCompensationAndroidProfileTransactionLock({
    MethodChannel? channel,
  }) : _channel = channel ??
            const MethodChannel('com.hirenmodi1008/money_manager/restore_fs');

  final MethodChannel _channel;

  static final RegExp _profileIdPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
  static final RegExp _transactionIdPattern =
      RegExp(r'^[A-Za-z0-9_-]{1,120}$');

  static bool hasValidIdentifiers({
    required String profileId,
    required String transactionId,
  }) =>
      _profileIdPattern.hasMatch(profileId) &&
      _transactionIdPattern.hasMatch(transactionId);

  /// Acquires and retains the native OS file lock until [release] is called
  /// or the Android process exits. Returns false when the Android API is not
  /// available or another process already holds the profile lock.
  Future<bool> acquire({
    required String profileId,
    required String transactionId,
  }) async {
    if (!hasValidIdentifiers(
      profileId: profileId,
      transactionId: transactionId,
    )) {
      throw ArgumentError('Invalid profile or transaction identifier.');
    }
    try {
      return await _channel.invokeMethod<bool>(
            'acquireProfileReceiptsTransactionLock',
            {
              'profileId': profileId,
              'transactionId': transactionId,
            },
          ) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Releases only the lock owned by this profile/transaction pair.
  Future<bool> release({
    required String profileId,
    required String transactionId,
  }) async {
    if (!hasValidIdentifiers(
      profileId: profileId,
      transactionId: transactionId,
    )) {
      throw ArgumentError('Invalid profile or transaction identifier.');
    }
    try {
      return await _channel.invokeMethod<bool>(
            'releaseProfileReceiptsTransactionLock',
            {
              'profileId': profileId,
              'transactionId': transactionId,
            },
          ) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
