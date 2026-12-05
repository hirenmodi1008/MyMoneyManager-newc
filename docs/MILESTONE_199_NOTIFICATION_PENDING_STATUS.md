# Milestone 199: Notification pending status visibility

## User-visible changes

The Notification diagnostics screen now includes a read-only **Current OS
pending status** section. It compares the active profile's intended future
notification schedule with the IDs currently returned by the native
notification plugin.

Each row shows a generic notification type, whether the OS currently lists it
as pending, and its planned local time when known. Already-queued budget alerts
are included without scheduling them again.

Saved operation history now uses more precise descriptions:
- Schedule success: plugin accepted the schedule request.
- Cancel success: plugin accepted the cancellation request.
- Verify success: the OS pending list matched the requested schedule.

## Status semantics and limitations

- **Pending with operating system** means the native plugin currently reports
  the request in its pending list.
- **Not in operating-system pending list** means only that the request is not
  currently listed.
- Absence cannot distinguish delivered, dismissed, expired, cancelled, or
  otherwise removed notifications.
- The app does not claim that a notification was displayed or read.
- The view is read-only and does not repair, reschedule, or cancel anything.
- The inspection does not store notification IDs or payloads in the history.

## Privacy

The view exposes generic notification types and planned times only. It does not
show account names, party names, transaction details, budget names, amounts,
notification titles, or bodies.

## Verification

- Added runtime tests for pending, absent, and retained queued-budget states.
- Added source-level checks for status semantics and privacy boundaries.
- Dart/Flutter SDK is not installed in this environment, so Dart tests,
  formatting, analyzer, Android/iOS builds, and device notification tests have
  not been executed.
