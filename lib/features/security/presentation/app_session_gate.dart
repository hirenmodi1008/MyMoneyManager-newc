import 'package:flutter/material.dart';

import '../../../core/security/app_session_manager.dart';
import '../../../core/security/master_credential_service.dart';
import 'app_lock_screen.dart';
import 'first_launch_setup_screen.dart';

class AppSessionGate extends StatefulWidget {
  const AppSessionGate({
    required this.session,
    required this.credentials,
    required this.child,
    super.key,
  });

  final AppSessionManager session;
  final MasterCredentialService credentials;
  final Widget child;

  @override
  State<AppSessionGate> createState() => _AppSessionGateState();
}

class _AppSessionGateState extends State<AppSessionGate> {
  late Future<bool> _credentialConfigured;

  @override
  void initState() {
    super.initState();
    _credentialConfigured = widget.credentials.isConfigured;
  }

  void _markCredentialConfigured() {
    setState(() {
      _credentialConfigured = Future<bool>.value(true);
    });
  }

  void _retryCredentialRead() {
    setState(() {
      _credentialConfigured = widget.credentials.isConfigured;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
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

        return FutureBuilder<bool>(
          future: _credentialConfigured,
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
                          onPressed: _retryCredentialRead,
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            if (snapshot.data == false) {
              return FirstLaunchSetupScreen(
                credentials: widget.credentials,
                session: widget.session,
                onCredentialConfigured: _markCredentialConfigured,
              );
            }
            return AppLockScreen(session: widget.session);
          },
        );
      },
    );
  }
}
