from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerStatementCsvExportTests(unittest.TestCase):
    def test_export_uses_existing_file_picker_save_workflow(self):
        source = SCREEN.read_text()
        self.assertIn("Future<void> _exportStatementCsv(", source)
        self.assertIn("FilePicker.platform.saveFile(", source)
        self.assertIn("allowedExtensions: const ['csv']", source)
        self.assertIn("bytes: bytes", source)

    def test_csv_contains_activity_fields_and_minor_units(self):
        source = SCREEN.read_text()
        start = source.index("String _statementCsv(")
        end = source.index("Future<void> _exportStatementCsv(", start)
        method = source[start:end]
        for field in ["party_name", "date", "activity_type", "direction", "currency_code",
                      "amount_minor", "amount", "account", "note"]:
            self.assertIn(field, method)
        self.assertIn("row['amount_minor']", method)
        self.assertIn("row['occurred_at']", method)

    def test_csv_protects_spreadsheet_formula_injection_and_quotes(self):
        source = SCREEN.read_text()
        start = source.index("String _csvCell(")
        end = source.index("String _statementCsv(", start)
        method = source[start:end]
        self.assertIn("RegExp(r'^[=+\\-@\\t\\r]')", method)
        self.assertIn('replaceAll(\'"\', \'""\')', method)

    def test_csv_is_utf8_with_bom_and_crlf_rows(self):
        source = SCREEN.read_text()
        self.assertIn("0xEF, 0xBB, 0xBF", source)
        self.assertIn(".join('\\r\\n') + '\\r\\n'", source)

    def test_statement_dialog_exports_the_current_filtered_rows(self):
        source = SCREEN.read_text()
        self.assertIn("rows: rows!", source)
        self.assertIn("fromDate: fromDate", source)
        self.assertIn("throughDate: throughDate", source)
        self.assertIn("label: Text(exporting ? 'Exporting' : 'Export CSV')", source)


if __name__ == "__main__":
    unittest.main()
