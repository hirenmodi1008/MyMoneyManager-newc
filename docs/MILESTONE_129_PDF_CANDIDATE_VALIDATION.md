\
# Milestone 129: stricter PDF candidate validation

## Included
- Calendar validation for supported numeric dates (day/month/year, slash or dash; ISO year-month-day).
- Two-digit years are interpreted in the 2000–2099 range.
- Impossible dates such as 31/02/2026 are rejected.
- Date characters are masked before amount detection, preventing date components from being treated as transaction amounts.
- Amount token parsing supports ungrouped numbers, comma-grouped thousands, optional ₹/INR/Rs prefixes, optional negative sign, and up to two decimal places.
- Zero, non-finite, malformed, or unparseable amounts are rejected.
- Candidate preview shows original amount token and normalized numeric value.

## Safety boundary
This remains a review-only helper. It does not decide income/expense, infer currency, account, category, or merchant, and it does not write transactions. Multiple amounts on one line remain ambiguous and require manual interpretation. Two-digit year interpretation is a heuristic, not verified TrackWallet behavior.

## Validation
Source-contract tests verify date validation, masking, numeric parsing, and preview-only behavior. Flutter/Dart SDK is unavailable, so Dart format/analyzer, Flutter tests, APK build, and device verification remain pending.
