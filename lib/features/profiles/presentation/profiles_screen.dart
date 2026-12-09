import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/profiles/profile_id.dart';
import '../domain/profile.dart';

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key});

  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  List<FinanceProfile> _profiles = const [];
  bool _loading = true;
  bool _working = false;
  String? _error;
  String? _activeProfileId;
  FinanceProfile? _retryProfile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  Future<void> _load() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final profiles = await scope.registry.listProfiles();
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
        _activeProfileId = scope.databaseSession.activeProfileId?.value;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load encrypted profiles: $error';
      });
    }
  }

  Future<String?> _askForPassword({required String title}) async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Master password',
              suffixIcon: IconButton(
                onPressed: () => setDialogState(() => obscure = !obscure),
                icon: Icon(obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
              ),
            ),
            onSubmitted: (_) =>
                Navigator.of(dialogContext).pop(controller.text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result == null || result.isEmpty ? null : result;
  }

  Future<void> _select(FinanceProfile profile) async {
    final password = await _askForPassword(title: 'Open ${profile.name}');
    if (password == null || !mounted) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final scope = ProfileAccessScope.of(context);
      await scope.passwordRotation.recoverBeforeProfileUnlock();
      // switchProfile verifies the master password before closing the
      // currently active database. Commit registry selection only after the
      // target database has opened successfully.
      await scope.databaseSession.switchProfile(
        profileId: ProfileId(profile.id),
        masterPassword: password,
      );
      await scope.registry.select(profile.id);
      try {
        await scope.notificationRuntime.activateProfile(profile.id);
      } catch (_) {
        // Profile unlock must remain usable if the native notification runtime
        // is unavailable (for example, before platform runners are generated).
      }
      if (!mounted) return;
      setState(() {
        _activeProfileId = profile.id;
        _retryProfile = null;
        _working = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${profile.name} profile opened securely.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Could not open ${profile.name}: $error';
      });
    }
  }

  Future<void> _create() async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create profile'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Profile name'),
          onSubmitted: (_) =>
              Navigator.of(dialogContext).pop(nameController.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(nameController.text),
            child: const Text('Next'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    final password = await _askForPassword(title: 'Confirm master password');
    if (password == null || !mounted) return;

    setState(() {
      _working = true;
      _error = null;
    });
    ProfileAccessScope? creationScope;
    FinanceProfile? registeredProfile;
    try {
      final scope = ProfileAccessScope.of(context);
      creationScope = scope;
      // Reject an incorrect password before recovery work, closing the active
      // database, or writing a new profile registry entry. The provisioner
      // verifies again immediately before key creation.
      if (!await scope.credentials.verify(password)) {
        throw StateError('Master password is incorrect.');
      }
      await scope.passwordRotation.recoverBeforeProfileUnlock();
      // Provision the new profile while the current profile remains usable.
      // If creation fails, the user's active database is still open.
      final profile = await scope.registry.create(name: name);
      registeredProfile = profile;
      final handle = await scope.provisioner.create(
        profileId: ProfileId(profile.id),
        verifiedMasterPassword: password,
      );
      // Switch only after the new encrypted database has been created and
      // opened successfully. Close just the previous profile: factory-wide
      // closeAll would also close the newly provisioned handle before adoption.
      final previousProfileId = scope.databaseSession.activeProfileId;
      if (previousProfileId != null &&
          previousProfileId != handle.ownerProfileId) {
        await scope.databaseSession.closeProfile(previousProfileId);
      }
      scope.databaseSession.adoptCreatedHandle(handle);
      try {
        await scope.notificationRuntime.activateProfile(profile.id);
      } catch (_) {
        // Notification setup must not roll back a successfully created profile.
      }
      if (!mounted) return;
      setState(() {
        _profiles = [..._profiles, profile];
        _activeProfileId = profile.id;
        _working = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${profile.name} profile created and opened.')),
      );
      if (GoRouterState.of(context).uri.queryParameters['firstRun'] == '1') {
        // The first-run recovery step is deliberately explicit. It restores
        // only the registry key today; the screen must not imply profile DB
        // keys are covered by this recovery mechanism.
        context.go('/security/recovery?firstRun=1');
      }
    } catch (error) {
      var recoveryNote = '';
      FinanceProfile? retryProfile;
      final profile = registeredProfile;
      final scope = creationScope;
      if (profile != null && scope != null) {
        try {
          final hasRecoverableKey = await scope.provisioner
              .hasRecoverableDatabaseKey(ProfileId(profile.id));
          if (!hasRecoverableKey) {
            // Provisioner cleanup completed without leaving a wrapped key.
            // Only now is it safe to remove the just-created registry entry.
            await scope.registry.removeAfterFailedProvisioning(profile.id);
            recoveryNote = ' The incomplete profile registration was cleaned up.';
          } else {
            retryProfile = profile;
            recoveryNote =
                ' Recoverable encrypted profile material was preserved. You can retry opening this profile; do not delete it.';
          }
        } catch (cleanupError) {
          retryProfile = profile;
          recoveryNote =
              ' Automatic cleanup could not be confirmed: $cleanupError. The profile entry was preserved for a safe retry.';
        }
      }
      // Reload first. _load clears its previous error on success, so assigning
      // the creation failure before it would hide the recovery instructions.
      await _load();
      if (!mounted) return;
      setState(() {
        _working = false;
        _retryProfile = retryProfile;
        _error = 'Profile creation failed: $error.$recoveryNote';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Profiles',
                style: theme.textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
                'Each profile has its own encrypted database and isolated financial data.'),
            const SizedBox(height: 18),
            if (_loading) const Center(child: CircularProgressIndicator()),
            if (_error != null) ...[
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_error!),
                      if (_retryProfile != null) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _working
                              ? null
                              : () => _select(_retryProfile!),
                          icon: const Icon(Icons.refresh),
                          label: Text('Retry opening ${_retryProfile!.name}'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!_loading && _profiles.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                      'No profiles yet. Create your first profile after setting up a master password.'),
                ),
              ),
            for (final profile in _profiles)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Color(profile.colorValue).withValues(alpha: 0.14),
                    child: Icon(IconData(profile.iconCodePoint,
                        fontFamily: 'MaterialIcons')),
                  ),
                  title: Text(profile.name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(_activeProfileId == profile.id
                      ? 'Currently open'
                      : 'Encrypted profile'),
                  trailing: _activeProfileId == profile.id
                      ? Icon(Icons.verified, color: theme.colorScheme.primary)
                      : const Icon(Icons.lock_open_outlined),
                  onTap: _working ? null : () => _select(profile),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _working || _activeProfileId == null
                  ? null
                  : () => context.push('/profiles/backup/export'),
              icon: const Icon(Icons.backup_outlined),
              label: const Text('Export active profile backup'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working || _activeProfileId == null
                  ? null
                  : () => context.push('/profiles/backup/restore'),
              icon: const Icon(Icons.restore_outlined),
              label: const Text('Verify profile backup'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working
                  ? null
                  : () => context.push('/profiles/backup/recovery'),
              icon: const Icon(Icons.health_and_safety_outlined),
              label: const Text('Review interrupted restore'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _working ? null : _create,
              icon: const Icon(Icons.add),
              label: const Text('Create profile'),
            ),
            if (_working) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Text('Working securely…', textAlign: TextAlign.center),
            ],
            const SizedBox(height: 20),
            const Divider(),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.shield_outlined)),
              title: const Text('Master Password & Unlock'),
              subtitle: const Text('Create or verify your master password'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).pushNamed('/security/master'),
            ),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.key_outlined)),
              title: const Text('Offline Recovery Key'),
              subtitle: const Text('Set up or restore registry recovery'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context).pushNamed('/security/recovery'),
            ),
            ListTile(
              leading:
                  const CircleAvatar(child: Icon(Icons.sync_lock_outlined)),
              title: const Text('Profile Key Migration'),
              subtitle:
                  const Text('Inspect migration status and retry failures'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context).pushNamed('/security/migration'),
            ),
          ],
        ),
      ),
    );
  }
}
