import 'package:flutter/services.dart';

/// iOS profile-scoped native lock client.
///
/// The matching method-channel operations retain an open file descriptor and
/// flock lock in AppDelegate until release or process termination. This lock
/// does not authorize receipts directory mutation.
class RestoreCompensationIosProfileTransactionLock {
  RestoreCompensationIosProfileTransactionLock({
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
