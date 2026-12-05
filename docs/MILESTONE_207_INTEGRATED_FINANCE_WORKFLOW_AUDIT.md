# Milestone 207: Integrated Finance Workflow Audit

## Scope and baseline

- Baseline: `MyMoneyManager_M206_TrackWallet_Import_Release.zip`.
- Read the complete permanent project plan before implementation and used the latest M206 archive as the source baseline.
- Audited transaction balance queries, transfer movement, currency-scoped cash-flow and expense reports, budget actuals, ledger settlement/reversal links, profile ownership guards, financial integrity audit behavior and restore/profile lifecycle boundaries.

## Defect found and fixed

**Account balance aggregation did not constrain joined transaction currency to the account currency.** The `balance(accountId)` and `allBalances()` SQL queries joined transactions by account reference and deletion status, but did not also require `t.currency_code = a.currency_code`. Normal repository writes reject this mismatch and the read-only integrity audit reports it, but a legacy/corrupt row could still contaminate an account balance until manually reviewed.

Both queries now require matching transaction/account currency in the JOIN. This is a defensive read-side boundary: it prevents unlike minor units from entering an account's balance even when inconsistent historical data exists. It does not repair or delete the invalid transaction. The existing `transaction_reference_mismatch` integrity finding remains responsible for surfacing the inconsistent record for manual review.

## Integrated regression coverage

- Added an intentionally inconsistent USD transaction linked to an INR account and verified both single-account and batched balance queries exclude its amount.
- Retained cross-checks that single and batched balance results agree for valid records.
- Verified transfer edits move value between accounts without changing combined same-currency balance; soft-deleted transfers affect neither account.
- Verified monthly cash-flow reports exclude transfers and deleted records while keeping currency groups separate.
- Added budget-versus-expense-report reconciliation for INR and USD, including category-scoped and all-category budgets.
- Added source-contract coverage that critical finance repositories use the profile ownership guard.
- Retained ledger settlement/reversal checks for opposite transaction kind, reversal markers, outstanding restoration and linked-transaction safety.
- The audit remains read-only. No auto-repair, data deletion, or production financial mutation was introduced.

## Tests and validation

- Focused workflow regression: **11 passed**.
- Financial summary consistency: **6 passed**.
- Financial integrity audit: **33 passed**.
- Budget currency tests: **6 passed**.
- Ledger customer/supplier/account reports: **3 passed**.
- Profile database lifecycle regressions: **4 passed**.
- Full Python tooling suite with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,049 passed, 0 failed**; no `ResourceWarning` was reported.
- The Python process emitted an unrelated spreadsheet-runtime warmup `RemoteError` before unittest output; the suite still completed successfully. Device/build scripts also printed simulated fixture output and expected negative-case diagnostics. These are not evidence of a real device or platform build.
- Flutter/Dart SDK is unavailable. Dart formatting, analyzer, Dart tests, Android/iOS builds, native Kotlin/Swift compilation and real-device testing were not run.

## Remaining boundaries

- Existing corrupt currency-mismatched transactions are reported by the integrity audit and excluded from account balances, but are not auto-corrected. User review and an explicit safe correction workflow remain necessary.
- This is source/SQLite regression validation, not proof of runtime correctness on Android/iOS.
- Restore compensation still has the M205 safety boundary: selected-generation installation, rollback execution, profile unlock and cleanup remain disabled pending the full platform/device durability gate.

## Result

Milestone 207 is complete at the available source/SQLite test level. Milestone 208 is next: execute the platform validation and release gate where the required Flutter and native toolchains are available, and record exact results without assuming CI or device success.
