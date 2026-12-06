# Transaction Local-Time and UTC Conversion Tests Milestone

## Code changes
- Added `TransactionTimestamp` as a single boundary for device-local clock capture, date/time composition, UTC ISO-8601 storage, and local display parsing.
- Transaction entry now uses this helper when initialized, when the user selects the current time, when date/time components are edited, and when the transaction is saved.
- Added four unit tests covering date/time composition, UTC serialization and local round-trip, local display parsing, and malformed/missing timestamp handling.

## Timezone behavior
- `DateTime.now()` follows the device's current local timezone.
- Stored transaction instants are normalized to UTC with a trailing `Z`.
- Display parsing converts the stored instant to the device's current local timezone.
- Dart `DateTime` does not retain an IANA timezone identifier; this milestone does not claim historical timezone-name retention.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
