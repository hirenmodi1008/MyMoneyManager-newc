# Milestone 193: Ledger repository duplicate declaration fix

## Project goal retained

My Money Manager remains a complete Flutter Android/iOS personal and business
finance manager. This milestone is a correctness and integration repair within
the existing Ledger module, not a change in product scope.

## Defect found

A source audit found two byte-for-byte identical declarations of
`LedgerRepository.overdueEntryAging({required DateTime asOf})` in the same
class. Dart does not permit two concrete instance methods with the same name
and signature in one class. This is a compile-time source defect that a
Python-only test suite cannot prove away.

## Changes

- Removed the second duplicate method body.
- Kept the original overdue aging implementation unchanged.
- Preserved its existing behavior:
  - only active-party entries are considered;
  - due date must exist;
  - outstanding amount must be positive;
  - due today and future entries are excluded;
  - entries without due dates are excluded;
  - aging buckets remain 1–30, 31–60, 61–90 and 90+ days.
- Added a Dart source-integrity test that asserts exactly one declaration and
  checks the important aging filters.
- Added Python regression tests so the duplicate declaration is caught even
  before the Dart SDK is available.

## Verification

- Python source-contract suite: 930 tests passed.
- The exact duplicate declaration count is now one.
- Flutter/Dart SDK remains unavailable in this workspace. Therefore the Dart
  test, formatter, analyzer, Flutter test suite, Android build and iOS build
  have not been executed. No compile success is claimed.

## Scope and safety

No database schema, ledger rows, settlements, linked finance transactions,
balances, notifications or backup data are modified by this fix. The existing
read/query behavior is retained.
