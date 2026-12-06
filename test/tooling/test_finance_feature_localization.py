from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[2]
class FinanceFeatureLocalizationTests(unittest.TestCase):
 def test_all_target_screens_use_app_translation_extension(self):
  for name in ["reports_screen.dart", "budgets_screen.dart", "recurring_screen.dart", "notification_settings_screen.dart", "trackwallet_import_screen.dart"]:
   source=(ROOT/"lib/features/finance/presentation"/name).read_text()
   with self.subTest(screen=name):
    self.assertIn("core/localization/app_strings.dart",source)
    self.assertIn("context.tr(",source)
 def test_feature_catalogue_entries_exist_in_gujarati_and_hindi(self):
  source=(ROOT/"lib/core/localization/app_strings.dart").read_text()
  for key in ["Income & expense trends","Create budget","Recurring & Reminders","Notification settings","Import TrackWallet data"]:
   with self.subTest(key=key): self.assertGreaterEqual(source.count(repr(key)+":"),2)
 def test_trackwallet_csv_only_warning_is_localized(self):
  source=(ROOT/"lib/core/localization/app_strings.dart").read_text()
  key="Important: the public TrackWallet store listing currently describes PDF export. This importer accepts CSV files with recognizable transaction columns. If your TrackWallet version exports only PDF, this CSV importer cannot read that PDF file."
  self.assertGreaterEqual(source.count(repr(key)+":"),2)
if __name__=="__main__": unittest.main()
