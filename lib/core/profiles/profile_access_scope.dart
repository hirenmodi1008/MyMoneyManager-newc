import 'package:flutter/widgets.dart';

import '../../core/database/master_password_profile_database_provisioner.dart';
import '../../core/database/sqlcipher_profile_database_factory.dart';
import '../../core/security/master_credential_service.dart';
import '../../core/security/profile_key_envelope_service.dart';
import '../../core/security/registry_recovery_manager.dart';
import '../../core/security/profile_database_session_controller.dart';
import '../../features/finance/notifications/notification_runtime.dart';
import '../../core/security/master_password_rotation_coordinator.dart';
import 'profile_registry.dart';

class ProfileAccessScope extends InheritedWidget {
  const ProfileAccessScope({
    required this.registry,
    required this.databaseSession,
    required this.provisioner,
    required this.passwordRotation,
    required this.credentials,
    required this.databaseFactory,
    required this.databaseKeyEnvelopeStore,
    required this.databaseKeyEnvelopes,
    required this.registryRecoveryManager,
    required this.notificationRuntime,
    required super.child,
    super.key,
  });

  final ProfileRegistry registry;
  final ProfileDatabaseSessionController databaseSession;
  final MasterPasswordProfileDatabaseProvisioner provisioner;
  final MasterPasswordRotationCoordinator passwordRotation;
  final MasterCredentialService credentials;
  final SqlCipherProfileDatabaseFactory databaseFactory;
  final ProfileKeyEnvelopeStore databaseKeyEnvelopeStore;
  final ProfileKeyEnvelopeService databaseKeyEnvelopes;
  final RegistryRecoveryManager registryRecoveryManager;
  final NotificationRuntime notificationRuntime;

  static ProfileAccessScope of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<ProfileAccessScope>();
    assert(scope != null, 'ProfileAccessScope is missing above this context.');
    return scope!;
  }

  @override
  bool updateShouldNotify(ProfileAccessScope oldWidget) =>
      registry != oldWidget.registry ||
      databaseSession != oldWidget.databaseSession ||
      provisioner != oldWidget.provisioner ||
      passwordRotation != oldWidget.passwordRotation ||
      credentials != oldWidget.credentials ||
      databaseFactory != oldWidget.databaseFactory ||
      databaseKeyEnvelopeStore != oldWidget.databaseKeyEnvelopeStore ||
      databaseKeyEnvelopes != oldWidget.databaseKeyEnvelopes ||
      registryRecoveryManager != oldWidget.registryRecoveryManager ||
      notificationRuntime != oldWidget.notificationRuntime;
}
