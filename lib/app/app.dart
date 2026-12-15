import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/security/app_session_manager.dart';
import '../core/preferences/app_language_preferences.dart';
import '../core/preferences/app_theme_preferences.dart';
import '../core/security/biometric_auth_service.dart';
import '../core/security/flutter_secure_master_credential_store.dart';
import '../core/security/master_credential_service.dart';
import '../core/security/profile_database_session_controller.dart';
import '../core/security/profile_key_envelope_service.dart';
import '../core/security/master_password_rotation_service.dart';
import '../core/security/master_password_rotation_coordinator.dart';
import '../core/security/flutter_secure_master_password_rotation_journal_store.dart';
import '../core/database/sqlcipher_profile_database_factory.dart';
import '../core/database/master_password_profile_database_provisioner.dart';
import '../core/security/flutter_secure_profile_key_envelope_store.dart';
import '../core/profiles/encrypted_file_profile_registry_store.dart';
import '../core/profiles/profile_registry.dart';
import '../core/security/flutter_secure_registry_key_provider.dart';
import '../core/security/registry_recovery_manager.dart';
import '../core/profiles/profile_access_scope.dart';
import '../features/finance/notifications/flutter_local_notifications_gateway.dart';
import '../features/finance/notifications/notification_runtime.dart';
import '../features/finance/notifications/notification_operation_journal.dart';
import '../features/security/presentation/app_session_gate.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class MyMoneyManagerApp extends StatefulWidget {
  const MyMoneyManagerApp({super.key});

  @override
  State<MyMoneyManagerApp> createState() => _MyMoneyManagerAppState();
}

class _MyMoneyManagerAppState extends State<MyMoneyManagerApp>
    with WidgetsBindingObserver {
  static const MethodChannel _quickEntryChannel =
      MethodChannel('com.hirenmodi1008/money_manager/quick_entry');

  late final AppSessionManager _session;
  late final ProfileDatabaseSessionController _databaseSession;
  late final ProfileRegistry _profileRegistry;
  late final EncryptedFileProfileRegistryStore _profileRegistryStore;
  late final MasterPasswordProfileDatabaseProvisioner _provisioner;
  late final MasterPasswordRotationCoordinator _passwordRotation;
  late final MasterCredentialService _credentials;
  late final SqlCipherProfileDatabaseFactory _databaseFactory;
  late final FlutterSecureProfileKeyEnvelopeStore _databaseKeyEnvelopeStore;
  late final ProfileKeyEnvelopeService _databaseSessionEnvelopes;
  late final RegistryRecoveryManager _registryRecoveryManager;
  late final NotificationRuntime _notificationRuntime;

  @override
  void initState() {
    super.initState();
    unawaited(AppLanguagePreferences.load()
        .catchError((Object _) => const Locale('en')));
    unawaited(
        AppThemePreferences.load().catchError((Object _) => ThemeMode.system));
    final credentialStore = FlutterSecureMasterCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    _credentials = credentials;
    final databaseFactory = SqlCipherProfileDatabaseFactory();
    _databaseFactory = databaseFactory;
    final envelopeStore = FlutterSecureProfileKeyEnvelopeStore();
    _databaseKeyEnvelopeStore = envelopeStore;
    _registryRecoveryManager = RegistryRecoveryManager(
      keyStore: FlutterSecureRegistryKeyProvider(),
    );
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    _databaseSessionEnvelopes = envelopes;
    _databaseSession = ProfileDatabaseSessionController(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: databaseFactory,
    );
    _profileRegistryStore = EncryptedFileProfileRegistryStore(
      keyProvider: FlutterSecureRegistryKeyProvider(),
    );
    _profileRegistry = ProfileRegistry(_profileRegistryStore);
    _provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: databaseFactory,
    );
    final rotation = MasterPasswordRotationService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
      journalStore: FlutterSecureMasterPasswordRotationJournalStore(),
    );
    _passwordRotation = MasterPasswordRotationCoordinator(
      registry: _profileRegistry,
      envelopes: envelopes,
      rotation: rotation,
      inventory: envelopeStore,
    );
    _notificationRuntime = NotificationRuntime(
      gateway: FlutterLocalNotificationsGateway(),
      operationJournal: SqlCipherNotificationOperationJournal((profileId) {
        final activeId = _databaseSession.activeProfileId?.value;
        final database = _databaseSession.activeDatabaseHandle;
        if (activeId != profileId || database == null) {
          throw StateError('The requested profile database is not active.');
        }
        return database;
      }),
      loadSnapshot: (profileId) async {
        final activeId = _databaseSession.activeProfileId?.value;
        final database = _databaseSession.activeDatabaseHandle;
        if (activeId != profileId || database == null) {
          throw StateError('The requested profile database is not active.');
        }
        // A rule can outlive a later account/category archive or legacy
        // import. Only valid dependencies may reach the OS scheduler; omitted
        // rules are removed by reconciliation using the pending profile IDs.
        final recurringRules = await database.rawQuery('''
          SELECT r.*
          FROM recurring_rules r
          JOIN accounts source ON source.id = r.account_id
          LEFT JOIN accounts destination
            ON destination.id = r.destination_account_id
          LEFT JOIN categories c ON c.id = r.category_id
          WHERE source.is_archived = 0
            AND (r.destination_account_id IS NULL OR destination.is_archived = 0)
            AND (
              (r.kind = 'transfer' AND r.category_id IS NULL)
              OR
              (r.kind IN ('income','expense')
                AND c.id IS NOT NULL
                AND c.is_archived = 0
                AND c.kind = r.kind)
            )
        ''');
        final ledgerDueRows = await database.rawQuery('''
          SELECT e.id, e.due_date AS next_due_at
          FROM ledger_entries e
          JOIN ledger_parties p ON p.id = e.party_id
          WHERE p.is_archived = 0
            AND e.due_date IS NOT NULL
            AND e.amount_minor > e.settled_minor
        ''');
        final preferencesRows = await database.query(
          'notification_preferences',
          where: 'id = ?',
          whereArgs: [1],
          limit: 1,
        );
        if (preferencesRows.isEmpty) {
          throw StateError('Notification preferences are not initialized.');
        }
        final notificationPreferences = preferencesRows.first;
        final warningThreshold =
            (notificationPreferences['budget_warning_percent'] as num?)
                    ?.toInt() ??
                80;
        final limitThreshold =
            (notificationPreferences['budget_limit_percent'] as num?)
                    ?.toInt() ??
                100;
        final nowUtc = DateTime.now().toUtc();
        final nowIso = nowUtc.toIso8601String();
        final budgets = await database.query(
          'budgets',
          where: 'is_archived = 0 AND period_start <= ? AND period_end > ?',
          whereArgs: [nowIso, nowIso],
        );
        final existingBudgetAlerts = await database.rawQuery('''
          SELECT state.budget_id, state.period_start,
                 state.threshold_percent, budget.amount_minor,
                 budget.currency_code, budget.category_id,
                 budget.period_end
          FROM budget_notification_state state
          JOIN budgets budget ON budget.id = state.budget_id
          WHERE budget.is_archived = 0
            AND budget.period_start = state.period_start
            AND budget.period_start <= ?
            AND budget.period_end > ?
            AND state.threshold_percent IN (?, ?)
        ''', [nowIso, nowIso, warningThreshold, limitThreshold]);
        final alreadyQueued = existingBudgetAlerts
            .map((row) =>
                '${row['budget_id']}|${row['period_start']}|${row['threshold_percent']}')
            .toSet();
        final queuedBudgetAlertRules = <Map<String, Object?>>[];
        for (final row in existingBudgetAlerts) {
          final budgetId = row['budget_id'].toString();
          final periodStart = row['period_start'].toString();
          final threshold = (row['threshold_percent'] as num).toInt();
          final categoryId = row['category_id'] as String?;
          final currencyCode = row['currency_code'].toString();
          final spendRows = await database.rawQuery('''
            SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
            FROM money_transactions
            WHERE is_deleted = 0
              AND kind = 'expense'
              AND currency_code = ?
              AND occurred_at >= ?
              AND occurred_at < ?
              AND (? IS NULL OR category_id = ?)
          ''', [
            currencyCode,
            periodStart,
            row['period_end'],
            categoryId,
            categoryId,
          ]);
          final spent = (spendRows.first['spent_minor'] as num).toInt();
          final limit = (row['amount_minor'] as num).toInt();
          final stillReached = limit > 0 &&
              BigInt.from(spent) * BigInt.from(100) >=
                  BigInt.from(limit) * BigInt.from(threshold);
          if (!stillReached) continue;
          queuedBudgetAlertRules.add({
            'id': 'budget:$budgetId:$periodStart:$threshold',
            'is_active': 1,
            'reminder_kind': 'budget_threshold',
            'budget_alert_queued': true,
            'budget_id': budgetId,
            'period_start': periodStart,
            'threshold_percent': threshold,
          });
        }
        final budgetAlertRules = <Map<String, Object?>>[];
        for (final budget in budgets) {
          final categoryId = budget['category_id'] as String?;
          final currencyCode = (budget['currency_code'] as String?) ?? 'INR';
          final spendRows = await database.rawQuery('''
            SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
            FROM money_transactions
            WHERE is_deleted = 0
              AND kind = 'expense'
              AND currency_code = ?
              AND occurred_at >= ?
              AND occurred_at < ?
              AND (? IS NULL OR category_id = ?)
          ''', [
            currencyCode,
            budget['period_start'],
            budget['period_end'],
            categoryId,
            categoryId,
          ]);
          final spent = (spendRows.first['spent_minor'] as num).toInt();
          final limit = (budget['amount_minor'] as num).toInt();
          if (limit <= 0 || spent <= 0) continue;
          final reached = <int>[
            if (BigInt.from(spent) * BigInt.from(100) >=
                BigInt.from(limit) * BigInt.from(warningThreshold))
              warningThreshold,
            if (BigInt.from(spent) * BigInt.from(100) >=
                BigInt.from(limit) * BigInt.from(limitThreshold))
              limitThreshold,
          ];
          for (final threshold in reached) {
            final periodStart = budget['period_start'].toString();
            final stateKey = '${budget['id']}|$periodStart|$threshold';
            if (alreadyQueued.contains(stateKey)) continue;
            budgetAlertRules.add({
              'id': 'budget:${budget['id']}:$periodStart:$threshold',
              'is_active': 1,
              'next_due_at':
                  nowUtc.add(const Duration(minutes: 1)).toIso8601String(),
              'reminder_kind': 'budget_threshold',
              'budget_id': budget['id'].toString(),
              'period_start': periodStart,
              'threshold_percent': threshold,
            });
          }
        }
        final notificationRules = <Map<String, Object?>>[
          ...recurringRules,
          ...budgetAlertRules,
          ...queuedBudgetAlertRules,
          for (final row in ledgerDueRows)
            {
              'id': 'ledger:${row['id']}',
              'is_active': 1,
              'next_due_at': row['next_due_at'],
              'reminder_kind': 'ledger_due',
            },
        ];
        return NotificationProfileSnapshot(
          rules: notificationRules,
          preferences: notificationPreferences,
          acknowledgeBudgetAlerts: (alerts) async {
            final currentProfileId = _databaseSession.activeProfileId?.value;
            final currentDatabase = _databaseSession.activeDatabaseHandle;
            if (currentProfileId != profileId || currentDatabase == null) {
              throw StateError(
                'The requested profile database is no longer active.',
              );
            }
            await currentDatabase.transaction((txn) async {
              if (txn.ownerProfileId.value != profileId) {
                throw StateError('Database/profile mismatch.');
              }
              final scheduledAt = DateTime.now().toUtc().toIso8601String();
              for (final alert in alerts) {
                await txn.execute(
                  'INSERT OR IGNORE INTO budget_notification_state '
                  '(budget_id, period_start, threshold_percent, scheduled_at) '
                  'VALUES (?, ?, ?, ?)',
                  [
                    alert['budget_id'],
                    alert['period_start'],
                    int.parse(alert['threshold_percent']!),
                    scheduledAt,
                  ],
                );
              }
            });
          },
        );
      },
    );
    WidgetsBinding.instance.addObserver(this);
    _quickEntryChannel.setMethodCallHandler(_handleQuickEntryPlatformCall);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_consumeInitialQuickEntryRoute());
    });
    _session = AppSessionManager(
      credentials: credentials,
      biometrics: BiometricAuthService(),
      inactivityTimeout: const Duration(minutes: 2),
      lockOnBackground: true,
      onLock: () async {
        final activeProfileId = _databaseSession.activeProfileId?.value;
        try {
          if (activeProfileId != null) {
            await _notificationRuntime.suspendProfile(activeProfileId);
          }
        } finally {
          await _databaseSession.closeAll();
        }
      },
    );
  }

  Future<void> _consumeInitialQuickEntryRoute() async {
    try {
      final route = await _quickEntryChannel.invokeMethod<String>(
        'consumeQuickEntryRoute',
      );
      if (route != null && mounted && _isAllowedQuickEntryRoute(route)) {
        appRouter.go(route);
      }
    } on PlatformException {
      // A widget route is optional; normal app startup remains available.
    } on MissingPluginException {
      // iOS and test hosts do not register the Android launcher widget bridge.
    }
  }

  Future<void> _handleQuickEntryPlatformCall(MethodCall call) async {
    if (call.method != 'openQuickEntry' || call.arguments is! String) return;
    final route = call.arguments as String;
    if (mounted && _isAllowedQuickEntryRoute(route)) {
      appRouter.go(route);
    }
  }

  bool _isAllowedQuickEntryRoute(String route) =>
      route == '/transaction/new/income' ||
      route == '/transaction/new/expense' ||
      route == '/transaction/new/transfer';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_notificationRuntime.onAppResumed().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    // Keep already scheduled generic reminders alive when the process exits.
    final activeProfileId = _databaseSession.activeProfileId?.value;
    if (activeProfileId != null) {
      unawaited(_notificationRuntime
          .suspendProfile(activeProfileId)
          .catchError((Object _) {}));
    }
    // Widget disposal is another lifecycle boundary (for example, test host
    // teardown or app-root replacement). Do not rely only on background lock
    // notifications to close native SQLCipher handles.
    unawaited(_databaseSession.closeAll().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: AppLanguagePreferences.localeNotifier,
      builder: (context, locale, _) => ValueListenableBuilder<ThemeMode>(
        valueListenable: AppThemePreferences.themeModeNotifier,
        builder: (context, themeMode, _) => MaterialApp.router(
          title: 'My Money Manager',
          debugShowCheckedModeBanner: false,
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('gu'), Locale('hi')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeMode,
          routerConfig: appRouter,
          builder: (context, child) => ProfileAccessScope(
            registry: _profileRegistry,
            databaseSession: _databaseSession,
            provisioner: _provisioner,
            passwordRotation: _passwordRotation,
            credentials: _credentials,
            databaseFactory: _databaseFactory,
            databaseKeyEnvelopeStore: _databaseKeyEnvelopeStore,
            databaseKeyEnvelopes: _databaseSessionEnvelopes,
            registryRecoveryManager: _registryRecoveryManager,
            notificationRuntime: _notificationRuntime,
            child: AppSessionGate(
              session: _session,
              credentials: _credentials,
              hasExistingProfileRegistry:
                  _profileRegistryStore.hasEncryptedSnapshot,
              onUnlocked: () => appRouter.go('/profiles'),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
