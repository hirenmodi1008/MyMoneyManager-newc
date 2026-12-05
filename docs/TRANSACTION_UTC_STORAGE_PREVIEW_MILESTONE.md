# Transaction UTC Storage Preview Milestone

## Code changes
- The transaction entry form now displays the exact UTC ISO-8601 timestamp that will be persisted.
- The preview updates whenever the selected local date or time changes.
- The device UTC offset remains visible alongside the UTC storage preview.
- Added a regression test confirming that the displayed serialization format represents the same instant as the selected device-local time.

## User-facing behavior
- Date and time are selected in device-local time.
- The form shows the device offset and the corresponding UTC timestamp.
- Saving continues to use the same `TransactionTimestamp.toUtcIso8601` conversion, so the preview and persisted value share one conversion path.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
