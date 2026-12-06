# Milestone 192: Recurring reminder calendar and UTC preservation

## User-visible issue addressed

Recurring rules store `next_due_at` as a UTC ISO-8601 timestamp. The previous
`nextOccurrence` implementation constructed a local `DateTime` unconditionally.
When a UTC due date was advanced, this silently changed its DateTime mode and
could change the represented instant when the value was subsequently serialized
back to UTC. The old implementation also discarded seconds and subsecond
precision.

## Changes

- Added `RecurringCalendar`, a pure calendar calculation helper.
- Daily, weekly, monthly and yearly advances preserve whether the supplied
  `DateTime` is UTC or local.
- All clock fields are preserved, including seconds, milliseconds and
  microseconds.
- Month-end and year-end dates clamp to the final valid day of the target month.
- Invalid frequency values are rejected.
- `RecurringRepository.nextOccurrence` delegates to the shared helper, keeping
  the existing repository API and reminder UI call sites intact.
- Added Dart unit tests for UTC daily and weekly rollover, month-end clamping,
  leap-day clamping, local DateTime preservation, precision, and invalid input.
- Added Python source-contract regression coverage.

## Verification

- Python source-contract suite: 927 tests passed.
- Dart/Flutter tests were added but could not be executed in this workspace:
  Flutter/Dart SDK is not installed and SDK download is blocked by DNS/network.
- No Android/iOS build or device test is claimed for this milestone.

## Safety and behavior

This changes only how the next reminder date is calculated. Recurring reminders
remain reminders only. Advancing a reminder does not create or post a financial
transaction. Existing UTC database storage is retained; no schema migration or
financial record mutation is introduced.
