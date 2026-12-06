# Notification Scheduling Architecture

## Added

- A platform-independent planner that turns profile-scoped recurring rules and saved notification preferences into a deterministic schedule plan.
- Stable 31-bit CRC-32 notification IDs, namespaced by profile and reminder ID. Daily summary uses a separate namespace.
- Reminder time is calculated from the stored due timestamp converted to local time, minus the configured lead time.
- Disabled notifications, inactive rules, and reminders whose planned time has passed are not scheduled.
- Daily summary is planned at the selected local HH:mm time. If today's time has passed, the next occurrence is tomorrow.
- A managed-ID and cancellation set, including IDs supplied from the adapter’s previous persisted schedule registry, so deleted rules can also be cancelled after app restarts.
- Notification payloads contain profile/rule identifiers only, not amount, currency, account, or note details.
- A platform gateway contract for permission checks, explicit permission requests, schedule, and cancel operations.

## Important limitation

This milestone does not display or schedule real OS notifications and does not request notification permission. The supplied project snapshot has no Android/iOS platform project configuration and no local-notification package. The gateway is an integration contract only. A native adapter, platform configuration, app lifecycle reconciliation, and device testing remain necessary.

## Validation

Source-level tests cover deterministic ID strategy, profile namespace, inactive/disabled/past reminder filtering, daily summary planning, and minimal payload fields. Flutter/Dart tests, analyzer, formatter, and platform builds remain unrun because the SDKs and complete platform project files are unavailable in this environment.
