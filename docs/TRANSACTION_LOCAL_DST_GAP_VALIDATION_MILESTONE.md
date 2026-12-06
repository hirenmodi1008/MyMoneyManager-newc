# Transaction Local DST Gap Validation Milestone

## Code changes
- Local date/time composition now verifies that Dart's local `DateTime` constructor preserved every requested component.
- If the device timezone skips a wall-clock time during a daylight-saving transition, composition throws an `ArgumentError` rather than silently normalizing to a different time.
- Ordinary date/time composition remains device-local.
- Added regression coverage confirming composed values remain local and retain their selected components.

## Important limitation
This detects nonexistent local times when the platform's timezone rules normalize them. It does not resolve ambiguous repeated times during a clock rollback, and it does not retain an IANA timezone identifier. Those cases need a timezone database and an explicit user choice if full disambiguation is required.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
