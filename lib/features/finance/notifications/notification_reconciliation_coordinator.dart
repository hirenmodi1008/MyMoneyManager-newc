import 'notification_diagnostics.dart';
import 'notification_operation_journal.dart';
import 'notification_schedule_planner.dart';

/// Applies the desired schedule for one profile without touching other profiles.
class NotificationReconciliationCoordinator {
  NotificationReconciliationCoordinator(
    this.gateway, {
    NotificationDiagnostics? diagnostics,
    this.operationJournal,
  }) : diagnostics = diagnostics ?? NotificationDiagnostics();

  final NotificationPlatformGateway gateway;
  final NotificationDiagnostics diagnostics;
  final NotificationOperationJournal? operationJournal;

  Future<void> _journal(String profileId, String operation, String outcome,
      {int itemCount = 0}) async {
    try {
      await operationJournal?.record(
        profileId: profileId,
        operation: operation,
        outcome: outcome,
        occurredAt: DateTime.now(),
        itemCount: itemCount,
      );
    } catch (_) {
      diagnostics.record(operation: 'journal', outcome: 'failed');
    }
  }

  Future<NotificationSchedulePlan> reconcile({
    required String profileId,
    required List<Map<String, Object?>> rules,
    required Map<String, Object?> preferences,
    required DateTime now,
  }) async {
    diagnostics.record(operation: 'reconcile', outcome: 'started');
    await _journal(profileId, 'reconcile', 'started');
    try {
      final previouslyScheduledIds =
          await gateway.pendingIdsForProfile(profileId);
      final plan = NotificationSchedulePlanner.build(
        profileId: profileId,
        rules: rules,
        preferences: preferences,
        now: now,
        previouslyScheduledIds: previouslyScheduledIds,
      );

      final permission = await gateway.hasPermission();
      diagnostics.record(
        operation: 'permission_check',
        outcome: permission ? 'success' : 'denied',
      );
      if (!permission) {
        final idsToCancel = plan.managedIds.union(previouslyScheduledIds);
        for (final id in idsToCancel) {
          try {
            await gateway.cancel(id);
            diagnostics.record(
                operation: 'cancel', outcome: 'success', itemCount: 1);
            await _journal(profileId, 'cancel', 'success', itemCount: 1);
          } catch (_) {
            diagnostics.record(
                operation: 'cancel', outcome: 'failed', itemCount: 1);
            await _journal(profileId, 'cancel', 'failed', itemCount: 1);
            rethrow;
          }
        }
        diagnostics.record(operation: 'reconcile', outcome: 'success');
        await _journal(profileId, 'reconcile', 'denied');
        return plan;
      }

      // Schedule desired IDs before removing stale IDs. If any schedule fails,
      // stale reminders remain available and the next reconciliation can retry.
      // Scheduling uses deterministic IDs, so repeating this operation is safe.
      for (final notification in plan.schedules) {
        try {
          await gateway.schedule(notification);
          diagnostics.record(
              operation: 'schedule', outcome: 'success', itemCount: 1);
          await _journal(profileId, 'schedule', 'success', itemCount: 1);
        } catch (_) {
          diagnostics.record(
              operation: 'schedule', outcome: 'failed', itemCount: 1);
          await _journal(profileId, 'schedule', 'failed', itemCount: 1);
          rethrow;
        }
      }
      // Only prune obsolete IDs after every desired schedule was accepted.
      for (final id in plan.cancellationIds) {
        try {
          await gateway.cancel(id);
          diagnostics.record(
              operation: 'cancel', outcome: 'success', itemCount: 1);
          await _journal(profileId, 'cancel', 'success', itemCount: 1);
        } catch (_) {
          diagnostics.record(
              operation: 'cancel', outcome: 'failed', itemCount: 1);
          await _journal(profileId, 'cancel', 'failed', itemCount: 1);
          rethrow;
        }
      }
      // A successful plugin call is not sufficient evidence that the OS
      // still has the desired set. Read the pending requests back after both
      // scheduling and pruning, then fail closed if the sets differ. In
      // particular, do not report success when a schedule silently vanished
      // or an obsolete notification could not actually be removed.
      final remainingIds = await gateway.pendingIdsForProfile(profileId);
      final missingIds = plan.desiredIds.difference(remainingIds);
      final unexpectedIds = remainingIds.difference(plan.desiredIds);
      final verificationPassed = missingIds.isEmpty && unexpectedIds.isEmpty;
      diagnostics.record(
        operation: 'verify',
        outcome: verificationPassed ? 'success' : 'failed',
        itemCount: plan.desiredIds.length,
      );
      await _journal(
        profileId,
        'verify',
        verificationPassed ? 'success' : 'failed',
        itemCount: plan.desiredIds.length,
      );
      if (!verificationPassed) {
        // The enclosing catch records one failed reconciliation event.
        throw StateError(
            'Notification schedule state did not match the requested plan.');
      }

      diagnostics.record(
          operation: 'reconcile',
          outcome: 'success',
          itemCount: plan.schedules.length);
      await _journal(profileId, 'reconcile', 'success',
          itemCount: plan.schedules.length);
      return plan;
    } catch (_) {
      diagnostics.record(operation: 'reconcile', outcome: 'failed');
      await _journal(profileId, 'reconcile', 'failed');
      rethrow;
    }
  }
}
