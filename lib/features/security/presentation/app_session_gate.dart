import 'package:flutter/material.dart';

import '../../../core/security/app_session_manager.dart';
import 'app_lock_screen.dart';

class AppSessionGate extends StatelessWidget {
  const AppSessionGate({
    required this.session,
    required this.child,
    super.key,
  });

  final AppSessionManager session;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        if (session.isLocked) {
          return AppLockScreen(session: session);
        }
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => session.recordUserActivity(),
          onPointerSignal: (_) => session.recordUserActivity(),
          child: child,
        );
      },
    );
  }
}
