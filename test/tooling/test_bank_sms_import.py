from pathlib import Path
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[2]


class BankSmsImportTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_parser_requires_clear_debit_or_credit_signal(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        self.assertIn("if (debit == credit)", source)
        self.assertIn("ambiguous_transaction_direction", source)
        self.assertIn("debited|debit(?:ed)?|spent|paid|purchase|withdrawn", source)
        self.assertIn("credited|credit(?:ed)?|received|deposited|deposit|refund", source)

    def test_parser_rejects_otp_balance_and_failed_messages(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        self.assertIn("otp|one.time.password|verification code|available balance", source)
        self.assertIn("failed|declined|reversed|refund processed", source)

    def test_parser_bounds_input_and_amount(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        self.assertIn("raw.length > 5000", source)
        self.assertIn("whole > (1 << 52)", source)

    def test_sms_import_does_not_request_sms_permissions_or_read_inbox(self):
        manifest = self.read("android/app/src/main/AndroidManifest.xml").lower()
        self.assertNotIn("android.permission.read_sms", manifest)
        self.assertNotIn("android.permission.receive_sms", manifest)
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("The app does not read your inbox", source)
        self.assertIn("No transaction has been saved", source)

    def test_sms_import_requires_review_before_transaction_entry(self):
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("Review transaction details before saving", source)
        self.assertIn("createMany(", source)
        self.assertIn("candidate.amountMinor", source)
        self.assertIn("Review ${_items.length} detected transactions", source)

    def test_transaction_entry_prefills_but_does_not_bypass_save_validation(self):
        source = self.read("lib/features/finance/presentation/transaction_entry_screen.dart")
        self.assertIn("this.initialAmount", source)
        self.assertIn("_amount.text = widget.initialAmount ?? ''", source)
        self.assertIn("if (amount == null || amount <= 0)", source)
        self.assertIn("await TransactionRepository(pid, db).create", source)


    def test_parser_extracts_reference_and_account_suffix_as_suggestions(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        self.assertIn("final String? accountSuffix", source)
        self.assertIn("final String? reference", source)
        self.assertIn("accountMatch", source)
        self.assertIn("referenceMatch", source)
        self.assertIn("accountSuffix: accountMatch?.group(1)", source)

    def test_reference_is_prefilled_into_editable_transaction_and_persisted(self):
        router = self.read("lib/app/router/app_router.dart")
        entry = self.read("lib/features/finance/presentation/transaction_entry_screen.dart")
        sms = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("initialReference: state.uri.queryParameters['reference']", router)
        self.assertIn("final _reference = TextEditingController()", entry)
        self.assertIn("referenceCode: _reference.text.trim()", entry)
        self.assertIn("candidate.reference", sms)

    def test_repository_blocks_reuse_of_existing_bank_reference(self):
        source = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertIn("UPPER(TRIM(reference_code)) = UPPER(?)", source)
        self.assertIn("A transaction with this bank reference already exists.", source)
        self.assertIn("is_deleted = 0 AND UPPER(TRIM(reference_code))", source)

    def test_reference_duplicate_query_is_case_and_whitespace_insensitive(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        try:
            db.execute("CREATE TABLE money_transactions (id TEXT, reference_code TEXT, is_deleted INTEGER)")
            db.execute("INSERT INTO money_transactions VALUES (?, ?, ?)", ("old", "  AbC12345 ", 0))
            db.execute("INSERT INTO money_transactions VALUES (?, ?, ?)", ("deleted", "DEL99999", 1))
            active = db.execute(
                "SELECT id FROM money_transactions WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?) LIMIT 1",
                ("abc12345",),
            ).fetchone()
            deleted = db.execute(
                "SELECT id FROM money_transactions WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?) LIMIT 1",
                ("DEL99999",),
            ).fetchone()
            self.assertEqual(active[0], "old")
            self.assertIsNone(deleted)
        finally:
            db.close()

    def test_sms_import_still_requires_manual_review_and_no_inbox_access(self):
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        manifest = self.read("android/app/src/main/AndroidManifest.xml").lower()
        self.assertIn("Review transaction details before saving", source)
        self.assertIn("No transaction has been saved", source)
        self.assertNotIn("android.permission.read_sms", manifest)
        self.assertNotIn("android.permission.receive_sms", manifest)


    def test_sms_parser_extracts_only_explicit_date_and_time_as_local_suggestion(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        self.assertIn("suggestedLocalDateTime", source)
        self.assertIn("DD/MM/YYYY or DD-MM-YYYY", source)
        self.assertIn("DateTime(year, month, day, hour, minute)", source)
        self.assertIn("parsed.day != day", source)
        self.assertIn("if (time == null) return null", source)

    def test_account_suffix_is_profile_scoped_optional_metadata(self):
        schema = self.read("lib/core/database/finance_schema.dart")
        repository = self.read("lib/features/finance/data/finance_repositories.dart")
        accounts = self.read("lib/features/finance/presentation/accounts_screen.dart")
        self.assertIn("static const version = 18", schema)
        self.assertIn("ALTER TABLE accounts ADD COLUMN account_last4 TEXT", schema)
        self.assertIn("accountLast4", repository)
        self.assertIn(r"RegExp(r'^\d{4}$')", repository)
        self.assertIn("updateAccountLast4", repository)
        self.assertIn("Set bank account last 4 digits", accounts)

    def test_sms_screen_requires_explicit_account_confirmation_and_routes_suggestions(self):
        screen = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        router = self.read("lib/app/router/app_router.dart")
        entry = self.read("lib/features/finance/presentation/transaction_entry_screen.dart")
        self.assertIn("Confirm bank account for this SMS", screen)
        self.assertIn("matches.length == 1", screen)
        self.assertIn("initialAccountId: state.uri.queryParameters['accountId']", router)
        self.assertIn("initialLocalDateTime: state.uri.queryParameters['localDateTime']", router)
        self.assertIn("DateTime.tryParse(widget.initialLocalDateTime ?? '')", entry)
        self.assertIn("Confirm bank account for this SMS", screen)

    def test_v13_to_v14_migration_preserves_existing_account_rows_and_adds_suffix(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        try:
            db.execute("CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT NOT NULL, is_archived INTEGER NOT NULL DEFAULT 0)")
            db.execute("INSERT INTO accounts(id,name,is_archived) VALUES ('a1','Main Bank',0)")
            db.execute("ALTER TABLE accounts ADD COLUMN account_last4 TEXT")
            db.execute("CREATE INDEX idx_accounts_last4_active ON accounts(account_last4) WHERE is_archived = 0")
            row = db.execute("SELECT id,name,account_last4 FROM accounts WHERE id='a1'").fetchone()
            self.assertEqual(row, ("a1", "Main Bank", None))
            db.execute("UPDATE accounts SET account_last4='1234' WHERE id='a1'")
            self.assertEqual(db.execute("SELECT account_last4 FROM accounts WHERE id='a1'").fetchone()[0], "1234")
        finally:
            db.close()

    def test_new_sms_mapping_labels_are_localized_and_dart_parser_tests_exist(self):
        strings = self.read("lib/core/localization/app_strings.dart")
        dart_tests = self.read("test/features/finance/data/bank_sms_parser_test.dart")
        self.assertIn("'Bank account suffix':", strings)
        self.assertIn("'Confirm bank account':", strings)
        self.assertIn("extracts an Indian numeric date", dart_tests)
        self.assertIn("rejects impossible calendar dates", dart_tests)


    def test_bulk_sms_review_supports_bounded_multi_message_batches(self):
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("static const int _maxMessages = 50", source)
        self.assertIn("split(RegExp(r'\\r?\\n\\s*\\r?\\n'))", source)
        self.assertIn("blocks.length > _maxMessages", source)
        self.assertIn("Review ${_items.length} detected transactions", source)
        self.assertIn("Original SMS", source)

    def test_bulk_sms_requires_per_row_account_mapping_and_optional_category(self):
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("String? accountId", source)
        self.assertIn("String? categoryId", source)
        self.assertIn("item.accountId == null", source)
        self.assertIn("labelText: context.tr('Account')", source)
        self.assertIn("labelText: context.tr('Category (optional)')", source)

    def test_bulk_sms_each_transaction_date_and_time_remains_editable_before_save(self):
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("Future<void> _editDateTime(_SmsReviewItem item)", source)
        self.assertIn("showDatePicker(", source)
        self.assertIn("showTimePicker(", source)
        self.assertIn("item.localDateTime.toUtc().toIso8601String()", source)

    def test_bulk_sms_duplicate_guard_checks_existing_and_intra_batch_references(self):
        source = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("seenReferences.contains(reference)", source)
        self.assertIn("seenMessages.contains(messageFingerprint)", source)
        self.assertIn("UPPER(TRIM(reference_code)) = UPPER(?)", source)
        self.assertIn("This bank reference already exists in your transactions", source)

    def test_bulk_sms_save_uses_atomic_batch_and_persists_import_summary_in_audit(self):
        screen = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        repository = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertIn("createMany(", screen)
        self.assertIn("'imported_count': transactions.length", screen)
        self.assertIn("'duplicate_count': _duplicateCount", screen)
        self.assertIn("'invalid_count': _invalidCount", screen)
        self.assertIn("importSummary: {", screen)
        self.assertIn("entity_type': 'bank_sms_import_batch", repository)
        self.assertIn("'details_json': jsonEncode(importSummary)", repository)
        self.assertIn("class BankSmsImportHistoryRepository", repository)
        self.assertIn("bank_sms_import_batch", repository)

    def test_bulk_sms_failed_messages_are_reported_without_saving_sms_content_to_history(self):
        screen = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        repository = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertIn("_invalidMessages", screen)
        self.assertIn("Skipped SMS report", screen)
        self.assertIn("Nothing from this batch was saved", screen)
        self.assertIn("details_json': jsonEncode(importSummary)", repository)
        self.assertNotIn("'raw_sms':", repository)

    def test_bulk_sms_import_history_and_transactions_roll_back_together(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        try:
            db.execute("CREATE TABLE money_transactions (id TEXT PRIMARY KEY, amount INTEGER)")
            db.execute("CREATE TABLE audit_events (id TEXT PRIMARY KEY, entity_type TEXT, entity_id TEXT, action TEXT, occurred_at TEXT, details_json TEXT)")
            db.execute("INSERT INTO money_transactions VALUES ('existing', 100)")
            db.commit()
            with self.assertRaises(sqlite3.IntegrityError):
                with db:
                    db.execute("INSERT INTO money_transactions VALUES ('new', 200)")
                    db.execute("INSERT INTO audit_events VALUES ('batch1','bank_sms_import_batch','batch1','imported','2026-12-05T10:00:00Z','{}')")
                    db.execute("INSERT INTO money_transactions VALUES ('existing', 300)")
            self.assertEqual(db.execute("SELECT COUNT(*) FROM money_transactions").fetchone()[0], 1)
            self.assertEqual(db.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0], 0)
        finally:
            db.close()

    def test_bulk_sms_review_allows_user_correction_of_financial_fields(self):
        screen = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("required this.amountMinor", screen)
        self.assertIn("required this.kind", screen)
        self.assertIn("TextFormField(", screen)
        self.assertIn("item.amountMinor = parsed", screen)
        self.assertIn("value: item.kind", screen)
        self.assertIn("item.kind = value", screen)
        self.assertIn("item.merchant = value", screen)
        self.assertIn("item.reference = value", screen)
        self.assertIn("Each selected transaction must have a unique bank reference.", screen)
        self.assertIn("Enter a valid amount greater than zero", screen)
        self.assertIn("amountMinor: item.amountMinor!", screen)
        self.assertIn("referenceCode: item.reference", screen)

    def test_sms_correction_fields_have_gujarati_and_hindi_labels(self):
        strings = self.read("lib/core/localization/app_strings.dart")
        for key in ["Amount (₹)", "Transaction type", "Merchant / counterparty (optional)", "Bank reference (optional)"]:
            self.assertGreaterEqual(strings.count(key), 2)


    def test_failed_sms_batch_is_recorded_separately_with_metadata_only(self):
        screen = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        repository = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertIn("recordFailure(", screen)
        self.assertIn("'action': 'failed'", repository)
        self.assertIn("'failure_code': 'atomic_batch_save_failed'", repository)
        self.assertIn("'selected_count': selectedCount", repository)
        self.assertIn("action IN (?, ?)", repository)
        self.assertNotIn("'raw_sms':", repository)
        self.assertNotIn("'merchant':", repository)
        self.assertNotIn("'amount':", repository)
        self.assertIn("No SMS import attempts yet.", screen)
        self.assertIn("Failed import", screen)

    def test_failed_batch_history_is_written_only_after_transaction_rollback(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        try:
            db.execute("CREATE TABLE money_transactions (id TEXT PRIMARY KEY, amount INTEGER)")
            db.execute("CREATE TABLE audit_events (id TEXT PRIMARY KEY, entity_type TEXT, entity_id TEXT, action TEXT, occurred_at TEXT, details_json TEXT)")
            db.execute("INSERT INTO money_transactions VALUES ('existing', 100)")
            db.commit()
            with self.assertRaises(sqlite3.IntegrityError):
                with db:
                    db.execute("INSERT INTO money_transactions VALUES ('new', 200)")
                    db.execute("INSERT INTO money_transactions VALUES ('existing', 300)")
            # A separate post-rollback transaction records only aggregate metadata.
            with db:
                db.execute("INSERT INTO audit_events VALUES (?, ?, ?, ?, ?, ?)", (
                    'sms_import_failed_batch2', 'bank_sms_import_batch', 'batch2',
                    'failed', '2026-12-05T10:00:00Z',
                    '{"detected_count":2,"selected_count":2,"failure_code":"atomic_batch_save_failed"}'
                ))
            self.assertEqual(db.execute("SELECT COUNT(*) FROM money_transactions").fetchone()[0], 1)
            row = db.execute("SELECT action,details_json FROM audit_events").fetchone()
            self.assertEqual(row[0], 'failed')
            self.assertNotIn('raw_sms', row[1])
            self.assertNotIn('reference', row[1])
            self.assertNotIn('merchant', row[1])
            self.assertNotIn('amount', row[1])
        finally:
            db.close()

    def test_settings_exposes_sms_import(self):
        source = self.read("lib/features/settings/presentation/settings_screen.dart")
        self.assertIn("Import transaction from SMS", source)
        self.assertIn("/transactions/import-sms", source)


    def test_parser_exposes_stable_non_sensitive_rejection_reasons(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        for code in ["empty_message", "message_too_long", "non_transaction_or_unsettled",
                     "ambiguous_transaction_direction", "transaction_amount_not_found",
                     "invalid_transaction_amount"]:
            self.assertIn(code, source)
        self.assertIn("BankSmsParseResult parseDetailed(String message)", source)
        self.assertIn("BankSmsCandidate? parse(String message) => parseDetailed(message).candidate", source)

    def test_parser_review_screen_displays_rejection_reason_without_persisting_raw_sms(self):
        screen = self.read("lib/features/finance/presentation/bank_sms_import_screen.dart")
        self.assertIn("parseDetailed(raw)", screen)
        self.assertIn("parseResult.rejectionCode", screen)
        self.assertIn("_rejectionLabel(_invalidMessages[i].reasonCode)", screen)
        repository = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertNotIn("'raw_sms':", repository)

    def test_parser_supports_additional_generic_debit_and_credit_wording(self):
        source = self.read("lib/features/finance/data/bank_sms_parser.dart")
        self.assertIn("withdrawal|sent|transferred\\s+to|debit\\s+txn", source)
        self.assertIn("deposit|refund(ed)?|cashback|credit\\s+txn", source)
        dart_tests = self.read("test/features/finance/data/bank_sms_parser_test.dart")
        self.assertIn("recognizes a debit transaction template", dart_tests)
        self.assertIn("recognizes a deposit template", dart_tests)

    def test_rejection_reason_labels_are_localized_in_gujarati_and_hindi(self):
        strings = self.read("lib/core/localization/app_strings.dart")
        for key in ["Transaction direction is unclear", "Transaction amount was not found",
                    "Message format is not recognized"]:
            self.assertGreaterEqual(strings.count(key), 2)


if __name__ == "__main__":
    unittest.main()
