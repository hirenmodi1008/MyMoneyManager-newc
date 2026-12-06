import '../../../core/database/profile_database.dart';
import '../../../core/profiles/profile_id.dart';

/// Stores operational outcomes only, never financial or notification payload data.
abstract interface class NotificationOperationJournal {
  Future<void> record({
    required String profileId,
    required String operation,
    required String outcome,
    required DateTime occurredAt,
    int itemCount = 0,
  });
}

/// Persists a bounded history in the already-open encrypted profile database.
/// The resolver must not unlock profiles or retain database handles.
class SqlCipherNotificationOperationJournal
    implements NotificationOperationJournal {
  SqlCipherNotificationOperationJournal(this._databaseForProfile);

  final ProfileDatabaseHandle Function(String profileId) _databaseForProfile;
  static const _retainedRows = 200;

  @override
  Future<void> record({
    required String profileId,
    required String operation,
    required String outcome,
    required DateTime occurredAt,
    int itemCount = 0,
  }) async {
    final database = _databaseForProfile(profileId);
    assertProfileOwnership(requested: ProfileId(profileId), handle: database);
    if (!const {'reconcile', 'schedule', 'cancel', 'verify'}
            .contains(operation) ||
        !const {'started', 'success', 'failed', 'denied'}.contains(outcome) ||
        itemCount < 0) {
      throw ArgumentError('Invalid notification journal event.');
    }
    await database.insert('notification_operation_log', {
      'operation': operation,
      'outcome': outcome,
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'item_count': itemCount,
    });
    await database.execute(
      'DELETE FROM notification_operation_log '
      'WHERE id NOT IN (SELECT id FROM notification_operation_log '
      'ORDER BY id DESC LIMIT ?)',
      [_retainedRows],
    );
  }
}
