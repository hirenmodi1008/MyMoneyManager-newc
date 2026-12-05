from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ReportPdfXlsxExportTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text(encoding='utf-8')

    def test_pdf_export_uses_embedded_gujarati_and_devanagari_fonts(self):
        service = self.read('lib/features/finance/data/report_export_service.dart')
        pubspec = self.read('pubspec.yaml')
        for token in (
            'NotoSansGujarati-Regular.ttf',
            'NotoSansGujarati-Bold.ttf',
            'NotoSerifDevanagari-Regular.ttf',
            'NotoSerifDevanagari-Bold.ttf',
            'pw.MultiPage',
            'PdfPageFormat.a4.landscape',
        ):
            self.assertIn(token, service)
        self.assertIn('family: NotoSerifDevanagari', pubspec)

    def test_xlsx_writer_contains_required_openxml_parts(self):
        service = self.read('lib/features/finance/data/report_export_service.dart')
        for token in (
            '[Content_Types].xml',
            '_rels/.rels',
            'xl/workbook.xml',
            'xl/_rels/workbook.xml.rels',
            'xl/worksheets/sheet1.xml',
            'ZipEncoder().encode(archive)',
        ):
            self.assertIn(token, service)

    def test_xlsx_user_text_is_inline_string_and_xml_escaped(self):
        service = self.read('lib/features/finance/data/report_export_service.dart')
        self.assertIn('t="inlineStr"', service)
        self.assertIn('static String _xmlEscape', service)
        self.assertIn("replaceAll('&', '&amp;')", service)
        self.assertNotIn('<f>', service)

    def test_pdf_xlsx_and_csv_share_the_same_report_rows(self):
        screen = self.read('lib/features/finance/presentation/reports_screen.dart')
        self.assertIn('ReportExportService.buildPdf', screen)
        self.assertIn('ReportExportService.buildXlsx', screen)
        self.assertIn('_buildReportRows()', screen)
        self.assertIn('utf8.encode(_buildCsv())', screen)

    def test_report_period_supports_month_year_and_custom_range(self):
        screen = self.read('lib/features/finance/presentation/reports_screen.dart')
        self.assertIn('bool _yearlyMode = false;', screen)
        self.assertIn('showDateRangePicker(', screen)
        self.assertIn('DateTime(_month.year + 1, 1, 1)', screen)
        self.assertIn('_customRangeEnd!.day + 1', screen)
        self.assertIn('context.tr(\'Toggle yearly report\')', screen)

    def test_report_export_strings_are_localized(self):
        strings = self.read('lib/core/localization/app_strings.dart')
        for token in (
            "'gu':", "'hi':", "'Export report as PDF'", "'Export report as Excel'",
            "'Select report date range'", "'Year':",
        ):
            self.assertIn(token, strings)

    def test_bundled_devanagari_fonts_exist(self):
        for name in (
            'assets/fonts/NotoSerifDevanagari-Regular.ttf',
            'assets/fonts/NotoSerifDevanagari-Bold.ttf',
        ):
            self.assertTrue((ROOT / name).is_file())


if __name__ == '__main__':
    unittest.main()
