# Milestone 175: Bulk Bank SMS Review Queue and Atomic Import History

## What changed

- Replaced the single-message SMS paste flow with a bounded multi-message review queue.
- Users paste multiple completed transaction SMS messages, separated by a blank line. The batch limit is 50 messages and each message remains subject to the parser's 5,000-character limit.
- Every recognized message becomes a separate review card showing amount, kind, merchant, reference, account suffix, suggested timestamp, and the original SMS.
- Each row has its own active-account mapping. A unique account-suffix match is a suggestion only; rows without a unique match require the user to select an account.
- Each row has an optional category selector filtered to the detected income/expense kind.
- Each row has editable date and time controls. If the parser did not find a supported timestamp, the current local time is only a starting value and can be changed before saving.
- Duplicate detection checks normalized bank references against active transaction history, repeated references within the pasted batch, and repeated identical SMS text within the batch. Duplicate rows are excluded from the selected save set.
- Unrecognized or oversized SMS messages are listed in an in-session skipped-message report. The raw SMS content is not written to import history.
- The selected valid transactions are saved through the existing `TransactionRepository.createMany` operation. All selected transaction rows, their normal transaction audit events, and the import-batch summary audit event commit in one database transaction. A failure rolls the entire batch back.
- Successful batch summaries are recorded in the existing profile-scoped `audit_events` table. The new read-only `BankSmsImportHistoryRepository` displays recent successful batches with saved, duplicate, invalid, and manually unselected counts.
- Gujarati and Hindi labels were added for the main bulk import controls and review messages.

## Safety and correctness boundaries

- The app still does not read the SMS inbox, request SMS permissions, or import messages automatically. Users paste the text themselves.
- The parser continues to accept only messages that clearly indicate a completed debit or credit. Transfers are not inferred from these SMS messages.
- Account selection is required for every selected transaction. Category remains optional.
- Date and time remain editable before save. The app stores the chosen local time as a UTC ISO timestamp, consistent with the rest of the finance database.
- Duplicate matching without a bank reference is intentionally limited to repeated identical pasted SMS text. Similar-looking messages with no reference are not guaranteed to be detected.
- The in-session skipped-message report displays unrecognized text to the user but does not persist raw SMS text. Successful import history stores only summary counts and a batch identifier.
- A failed atomic save does not create a successful import-history row. Failed attempts are shown as an error in the current screen but are not persisted as failed history records.

## Verification

- Python tooling suite: 856 tests passed.
- Added source-contract checks for bounded batches, per-row account/category mapping, editable timestamps, duplicate checks, atomic summary history, and skipped-message reporting.
- SQLite fixture verifies that a failed transaction batch rolls back both transaction rows and the batch audit row.
- Flutter/Dart SDK is unavailable in this environment, so Dart analyzer, Flutter tests, Android/iOS builds, and real-device bulk-import testing remain pending.
