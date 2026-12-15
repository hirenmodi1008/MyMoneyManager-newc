/// Global fail-closed switch for destructive restore execution.
///
/// This remains disabled until the Android and iOS production C/O/S directory
/// transaction adapters, shared production coordinator, fault-injection suites,
/// platform builds and device verification have all passed. Do not add a
/// runtime or caller-controlled override.
abstract final class RestoreDestructiveExecutionGate {
  static const bool enabled = false;

  static void requireEnabled() {
    if (!enabled) {
      throw StateError(
        'Destructive restore is disabled until M210 Android and iOS durability gates pass.',
      );
    }
  }
}
