# Recovery Cleanup Timestamp Canonical Shape Milestone

## Changes
- Cleanup completion timestamps must use an explicit UTC date-time shape: `YYYY-MM-DDTHH:MM:SS[.fraction]Z`.
- Fractional seconds are optional and limited to 1–6 digits.
- The value must also parse as a valid UTC `DateTime`; a trailing `Z` alone is not sufficient.
- Added a regression test rejecting a timestamp that omits seconds.

## Safety boundary
This validates marker metadata syntax and UTC designation. It does not prove the timestamp is trustworthy or that cleanup actually occurred; the marker remains consistency metadata, not cryptographic evidence.

## Validation status
ZIP integrity is checked. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
