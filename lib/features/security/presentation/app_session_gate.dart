import 'package:flutter/material.dart';

import '../../../core/security/app_session_manager.dart';
import '../../../core/security/master_credential_service.dart';
import 'app_lock_screen.dart';
import 'first_launch_setup_screen.dart';

enum _StartupSecurityState {
  firstLaunch,
  existingCredential,
  recoveryRequired,
}

class AppSessionGate extends StatefulWidget {
  const AppSessionGate({
    required this.session,
    required this.credentials,
    required this.hasExistingProfileRegistry,
    required this.onUnlocked,
    required this.child,
    super.key,
  });

  final AppSessionManager session;
  final MasterCredentialService credentials;

  /// Read-only filesystem check. Must never create a registry key or file.
  final Future<bool> Function() hasExistingProfileRegistry;
  final VoidCallback onUnlocked;
  final Widget child;

  @override
  State<AppSessionGate> createState() => _AppSessionGateState();
}

class _AppSessionGateState extends State<AppSessionGate> {
  late Future<_StartupSecurityState> _startupState;

  @override
  void initState() {
    super.initState();
    _startupState = _readStartupState();
  }

  Future<_StartupSecurityState> _readStartupState() async {
    if (await widget.credentials.isConfigured) {
      return _StartupSecurityState.existingCredential;
    }
    // A missing password verifier does not prove this is a fresh install.
    // Never create a new credential over a device that still has profile data.
    if (await widget.hasExistingProfileRegistry()) {
      return _StartupSecurityState.recoveryRequired;
    }
    return _StartupSecurityState.firstLaunch;
  }

  void _markCredentialConfigured() {
    setState(() {
      _startupState = Future<_StartupSecurityState>.value(
        _StartupSecurityState.existingCredential,
      );
    });
  }

  void _retryStartupRead() {
    setState(() {
      _startupState = _readStartupState();
    });
  }

  Widget _recoveryRequiredScreen() {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_reset_outlined, size: 52),
                  const SizedBox(height: 20),
                  Text(
                    'Existing financial data needs recovery',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'This installation contains an encrypted profile registry, '
                    'but its master-password verifier is missing. Do not create '
                    'a new master password or profile. Your existing data has '
                    'not been changed. Restore the registry key and account '
                    'credentials using your recovery key or a verified backup.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _retryStartupRead,
                    child: const Text('Check again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SessionOverlayHost(
      child: AnimatedBuilder(
        animation: widget.session,
        builder: (context, _) {
          if (!widget.session.isLocked) {
            return Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => widget.session.recordUserActivity(),
              onPointerSignal: (_) => widget.session.recordUserActivity(),
              child: widget.child,
            );
          }

          return FutureBuilder<_StartupSecurityState>(
            future: _startupState,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Scaffold(
                  body: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Security settings could not be read. Your data has not been changed.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _retryStartupRead,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              switch (snapshot.data!) {
                case _StartupSecurityState.firstLaunch:
                  return FirstLaunchSetupScreen(
                    credentials: widget.credentials,
                    session: widget.session,
                    onCredentialConfigured: _markCredentialConfigured,
                  );
                case _StartupSecurityState.recoveryRequired:
                  return _recoveryRequiredScreen();
                case _StartupSecurityState.existingCredential:
                  return AppLockScreen(
                    session: widget.session,
                    onUnlocked: widget.onUnlocked,
                  );
              }
            },
          );
        },
      ),
    );
  }
}

/// MaterialApp.router's builder is above the router Navigator's Overlay.
/// The lock/setup gate is rendered at that level, so it needs its own stable
/// Overlay ancestor for EditableText IME and selection-toolbar teardown.
class _SessionOverlayHost extends StatefulWidget {
  const _SessionOverlayHost({required this.child});

  final Widget child;

  @override
  State<_SessionOverlayHost> createState() => _SessionOverlayHostState();
}

class _SessionOverlayHostState extends State<_SessionOverlayHost> {
  late final OverlayEntry _entry = OverlayEntry(
    builder: (_) => widget.child,
  );

  @override
  void didUpdateWidget(covariant _SessionOverlayHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) => Overlay(
        initialEntries: [_entry],
      );
}
