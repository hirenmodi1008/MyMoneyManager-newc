import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/finance/presentation/transaction_entry_screen.dart';
import '../../features/finance/presentation/transaction_history_screen.dart';
import '../../features/finance/presentation/transaction_bin_screen.dart';
import '../../features/finance/presentation/accounts_screen.dart';
import '../../features/finance/presentation/categories_screen.dart';
import '../../features/finance/presentation/budgets_screen.dart';
import '../../features/finance/presentation/ledger_screen.dart';
import '../../features/finance/presentation/recurring_screen.dart';
import '../../features/finance/presentation/notification_diagnostics_screen.dart';
import '../../features/finance/presentation/notification_settings_screen.dart';
import '../../features/finance/presentation/bank_sms_import_screen.dart';
import '../../features/finance/presentation/trackwallet_import_screen.dart';
import '../../features/finance/presentation/trackwallet_pdf_preview_screen.dart';
import '../../features/finance/presentation/reports_screen.dart';
import '../../features/finance/presentation/financial_integrity_screen.dart';
import '../../features/profiles/presentation/profiles_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/profiles/presentation/profile_backup_export_screen.dart';
import '../../features/profiles/presentation/profile_backup_restore_screen.dart';
import '../../features/profiles/presentation/profile_restore_recovery_screen.dart';
import '../../features/security/presentation/recovery_key_screen.dart';
import '../../features/security/presentation/master_credential_screen.dart';
import '../../features/security/presentation/profile_migration_dashboard_screen.dart';
import '../../shared/widgets/app_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/dashboard',
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) =>
                _page(state, const DashboardScreen())),
        GoRoute(
            path: '/settings',
            pageBuilder: (context, state) =>
                _page(state, const SettingsScreen())),
        GoRoute(
            path: '/budgets',
            pageBuilder: (context, state) =>
                _page(state, const BudgetsScreen())),
        GoRoute(
            path: '/reports',
            pageBuilder: (context, state) =>
                _page(state, const ReportsScreen())),
        GoRoute(
            path: '/integrity',
            pageBuilder: (context, state) =>
                _page(state, const FinancialIntegrityScreen())),
        GoRoute(
            path: '/ledger',
            pageBuilder: (context, state) =>
                _page(state, const LedgerScreen())),
        GoRoute(
            path: '/recurring',
            pageBuilder: (context, state) =>
                _page(state, const RecurringScreen())),
        GoRoute(
            path: '/notifications/settings',
            pageBuilder: (context, state) =>
                _page(state, const NotificationSettingsScreen())),
        GoRoute(
            path: '/notifications/diagnostics',
            pageBuilder: (context, state) =>
                _page(state, const NotificationDiagnosticsScreen())),
        GoRoute(
            path: '/categories',
            pageBuilder: (context, state) =>
                _page(state, const CategoriesScreen())),
        GoRoute(
            path: '/accounts',
            pageBuilder: (context, state) =>
                _page(state, const AccountsScreen())),
        GoRoute(
            path: '/transactions/bin',
            pageBuilder: (context, state) =>
                _page(state, const TransactionBinScreen())),
        GoRoute(
            path: '/transactions',
            pageBuilder: (context, state) =>
                _page(state, const TransactionHistoryScreen())),
        GoRoute(
            path: '/transactions/import-sms',
            pageBuilder: (context, state) =>
                _page(state, const BankSmsImportScreen())),
        GoRoute(
            path: '/transactions/import-trackwallet',
            pageBuilder: (context, state) =>
                _page(state, const TrackWalletImportScreen())),
        GoRoute(
            path: '/transactions/import-trackwallet-pdf',
            pageBuilder: (context, state) =>
                _page(state, const TrackWalletPdfPreviewScreen())),
        GoRoute(
            path: '/transaction/new/:kind',
            pageBuilder: (context, state) => _page(
                state,
                TransactionEntryScreen(
                  initialKind: state.pathParameters['kind'] ?? 'expense',
                  initialAmount: state.uri.queryParameters['amount'],
                  initialNote: state.uri.queryParameters['note'],
                  initialReference: state.uri.queryParameters['reference'],
                  initialAccountId: state.uri.queryParameters['accountId'],
                  initialLocalDateTime:
                      state.uri.queryParameters['localDateTime'],
                ))),
        GoRoute(
            path: '/profiles',
            pageBuilder: (context, state) =>
                _page(state, const ProfilesScreen())),
        GoRoute(
            path: '/profiles/backup/export',
            pageBuilder: (context, state) =>
                _page(state, const ProfileBackupExportScreen())),
        GoRoute(
            path: '/profiles/backup/restore',
            pageBuilder: (context, state) =>
                _page(state, const ProfileBackupRestoreScreen())),
        GoRoute(
            path: '/profiles/backup/recovery',
            pageBuilder: (context, state) =>
                _page(state, const ProfileRestoreRecoveryScreen())),
        GoRoute(
            path: '/security/recovery',
            pageBuilder: (context, state) =>
                _page(state, const RecoveryKeyScreen())),
        GoRoute(
            path: '/security/master',
            pageBuilder: (context, state) =>
                _page(state, const MasterCredentialScreen())),
        GoRoute(
            path: '/security/migration',
            pageBuilder: (context, state) =>
                _page(state, const ProfileMigrationDashboardScreen())),
      ],
    ),
  ],
);

CustomTransitionPage<void> _page(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0.025, 0.015), end: Offset.zero)
                  .animate(curved),
          child: child,
        ),
      );
    },
  );
}
