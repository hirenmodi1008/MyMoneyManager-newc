import 'notification_diagnostics.dart';
import 'notification_operation_journal.dart';
import 'notification_reconciliation_coordinator.dart';
import 'notification_schedule_planner.dart';

/// Privacy-safe OS pending-list result. This is not evidence of delivery.
class NotificationPendingStatus {
  const NotificationPendingStatus({
    required this.kind,
    required this.isPending,
    this.scheduledAt,
  });

  final String kind;
  final bool isPending;
  final DateTime? scheduledAt;
}

/// A profile's notification inputs loaded from that profile's encrypted DB.
class NotificationProfileSnapshot {
  const NotificationProfileSnapshot({
    required this.rules,
    required this.preferences,
    this.acknowledgeBudgetAlerts,
  });

  final List<Map<String, Object?>> rules;
  final Map<String, Object?> preferences;

  /// Persist only alerts that the OS confirms are still pending after reconcile.
  final Future<void> Function(List<Map<String, String>> alerts)?
      acknowledgeBudgetAlerts;
}

typedef NotificationSnapshotLoader = Future<NotificationProfileSnapshot>
    Function(String profileId);

/// Serializes notification work across profile changes and app lifecycle events.
///
/// The host app must call [activateProfile] only after the profile database is
/// unlocked, [suspendProfile] when locking it (to preserve scheduled generic
/// reminders), and [onAppResumed] when the app returns to the foreground.
/// Permission prompts remain user initiated via [requestPermission].
class NotificationRuntime {
  NotificationRuntime({
    required NotificationPlatformGateway gateway,
    required NotificationSnapshotLoader loadSnapshot,
    NotificationDiagnostics? diagnostics,
    NotificationOperationJournal? operationJournal,
  })  : _gateway = gateway,
        _loadSnapshot = loadSnapshot,
        diagnostics = diagnostics ?? NotificationDiagnostics() {
    _reconciler = NotificationReconciliationCoordinator(
      gateway,
      diagnostics: this.diagnostics,
      operationJournal: operationJournal,
    );
  }

  final NotificationPlatformGateway _gateway;
  final NotificationSnapshotLoader _loadSnapshot;
  final NotificationDiagnostics diagnostics;
  late final NotificationReconciliationCoordinator _reconciler;

  Future<void>? _initialization;
  Future<void> _operationTail = Future<void>.value();
  String? _activeProfileId;
  String? _suspendedProfileId;

  String? get activeProfileId => _activeProfileId;

  /// Reads the operating-system notification permission without prompting.
  Future<bool> hasNotificationPermission() async {
    await initialize();
    return _gateway.hasPermission();
  }

  Future<void> initialize() async {
    // Share one in-flight initialization across concurrent callers. If the
    // native plugin fails transiently, clear the cached future so a later
    // resume/settings action can retry instead of reusing a permanently
    // failed Future for the rest of this app process.
    final existing = _initialization;
    if (existing != null) {
      return existing;
    }

    final attempt = _gateway.initialize();
    _initialization = attempt;
    try {
      await attempt;
    } catch (_) {
      if (identical(_initialization, attempt)) {
        _initialization = null;
      }
      rethrow;
    }
  }

  /// Call only from a user action in notification settings.
  Future<bool> requestPermission() async {
    await initialize();
    final granted = await _gateway.requestPermission();
    // Reconcile after either outcome. A denied/revoked permission must remove
    // stale OS requests, while a grant must rebuild the active profile's
    // desired schedule. The coordinator re-checks permission before changing
    // the platform schedule.
    if (_activeProfileId != null) {
      await refreshActiveProfile();
    }
    return granted;
  }

  Future<void> activateProfile(String profileId) {
    if (profileId.trim().isEmpty) {
      return Future<void>.error(
        ArgumentError.value(profileId, 'profileId', 'Must not be empty.'),
      );
    }
    return _enqueue(() async {
      await initialize();
      final previous = _activeProfileId ?? _suspendedProfileId;
      if (previous != null && previous != profileId) {
        await _cancelProfileNotifications(previous);
      }
      _activeProfileId = profileId;
      _suspendedProfileId = null;
      await _reconcile(profileId);
    });
  }

  /// Suspend database access when the app locks, but keep already scheduled
  /// generic reminders so they can still be delivered while the app is closed.
  /// A later activation of a different profile cancels this suspended profile's
  /// pending notifications before scheduling the newly selected profile.
  Future<void> suspendProfile(String profileId) {
    return _enqueue(() async {
      if (_activeProfileId != profileId) return;
      _activeProfileId = null;
      _suspendedProfileId = profileId;
    });
  }

  /// Explicitly remove this profile's notifications, for example when the
  /// user disables/removes its notification schedule.
  Future<void> deactivateProfile(String profileId) {
    return _enqueue(() async {
      await initialize();
      if (_activeProfileId == profileId) _activeProfileId = null;
      if (_suspendedProfileId == profileId) _suspendedProfileId = null;
      await _cancelProfileNotifications(profileId);
    });
  }

  /// Read-only inspection of the active profile's intended schedule against
  /// the OS pending list. Missing entries are deliberately reported only as
  /// not-pending: they may have fired, been dismissed, expired, or been removed.
  Future<List<NotificationPendingStatus>> inspectPendingSchedule() async {
    await initialize();
    final profileId = _activeProfileId;
    if (profileId == null) return const [];
    final snapshot = await _loadSnapshot(profileId);
    if (_activeProfileId != profileId) return const [];
    final now = DateTime.now();
    final pendingIds = await _gateway.pendingIdsForProfile(profileId);
    if (_activeProfileId != profileId) return const [];
    final plan = NotificationSchedulePlanner.build(
      profileId: profileId,
      rules: snapshot.rules,
      preferences: snapshot.preferences,
      now: now,
      previouslyScheduledIds: pendingIds,
    );
    final items = <int, NotificationPendingStatus>{};
    for (final item in plan.schedules) {
      items[item.id] = NotificationPendingStatus(
        kind: item.kind,
        scheduledAt: item.scheduledAt,
        isPending: pendingIds.contains(item.id),
      );
    }
    for (final rule in snapshot.rules) {
      if (rule['budget_alert_queued'] != true) continue;
      final ruleId = rule['id']?.toString();
      if (ruleId == null || ruleId.isEmpty) continue;
      final id = NotificationSchedulePlanner.stableNotificationId(
        'reminder:$profileId:$ruleId',
      );
      items[id] = NotificationPendingStatus(
        kind: 'budget_threshold',
        isPending: pendingIds.contains(id),
      );
    }
    final result = items.values.toList()
      ..sort((a, b) {
        if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
        return (a.scheduledAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(b.scheduledAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      });
    return List.unmodifiable(result);
  }

  /// Reconcile after app resume, including changes made while the app was away.
  Future<void> onAppResumed() => refreshActiveProfile();

  /// Call after recurring rules or notification preferences are changed.
  Future<void> refreshActiveProfile() {
    return _enqueue(() async {
      await initialize();
      final profileId = _activeProfileId;
      if (profileId == null) return;
      await _reconcile(profileId);
    });
  }

  Future<void> _reconcile(String profileId) async {
    final snapshot = await _loadSnapshot(profileId);
    // A queued profile switch cannot interleave while this operation is running.
    if (_activeProfileId != profileId) return;
    final plan = await _reconciler.reconcile(
      profileId: profileId,
      rules: snapshot.rules,
      preferences: snapshot.preferences,
      now: DateTime.now(),
    );
    final acknowledge = snapshot.acknowledgeBudgetAlerts;
    if (acknowledge != null) {
      final budgetNotifications = plan.schedules
          .where((item) => item.kind == 'budget_threshold')
          .toList();
      if (budgetNotifications.isNotEmpty) {
        final pending = await _gateway.pendingIdsForProfile(profileId);
        final accepted = budgetNotifications
            .where((item) => pending.contains(item.id))
            .map((item) => <String, String>{
                  'budget_id': item.payload['budget_id']!,
                  'period_start': item.payload['period_start']!,
                  'threshold_percent': item.payload['threshold_percent']!,
                })
            .toList();
        if (accepted.isNotEmpty) await acknowledge(accepted);
      }
    }
  }

  Future<void> _cancelProfileNotifications(String profileId) async {
    // Profile-switch and explicit-deactivation cleanup happens outside the
    // reconciliation coordinator. Record it here too, so a partial native
    // cancellation failure is visible in diagnostics and can be retried by a
    // later profile activation/deactivation.
    late final Set<int> ids;
    try {
      ids = await _gateway.pendingIdsForProfile(profileId);
    } catch (_) {
      diagnostics.record(operation: 'cancel', outcome: 'failed');
      rethrow;
    }

    for (final id in ids) {
      try {
        await _gateway.cancel(id);
        diagnostics.record(
          operation: 'cancel',
          outcome: 'success',
          itemCount: 1,
        );
      } catch (_) {
        diagnostics.record(
          operation: 'cancel',
          outcome: 'failed',
          itemCount: 1,
        );
        // Do not activate another profile while any old-profile cancellation
        // is unresolved. The caller can retry the operation later.
        rethrow;
      }
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _operationTail.then((_) => operation());
    // Keep the queue usable after an individual operation fails.
    _operationTail = next.catchError((Object _) {});
    return next;
  }
}
