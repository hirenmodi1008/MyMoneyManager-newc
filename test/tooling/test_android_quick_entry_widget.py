from pathlib import Path
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
ANDROID = ROOT / "android/app/src/main"


class AndroidQuickEntryWidgetTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_manifest_registers_launcher_widget_provider(self):
        manifest = ET.parse(ANDROID / "AndroidManifest.xml").getroot()
        android = "{http://schemas.android.com/apk/res/android}"
        receivers = [
            node for node in manifest.find("application").findall("receiver")
            if node.get(android + "name") == ".QuickEntryAppWidgetProvider"
        ]
        self.assertEqual(len(receivers), 1)
        self.assertEqual(receivers[0].get(android + "exported"), "true")
        metadata = receivers[0].find("meta-data")
        self.assertEqual(metadata.get(android + "resource"), "@xml/quick_entry_widget_info")

    def test_widget_has_income_expense_and_transfer_actions(self):
        layout = ET.parse(ANDROID / "res/layout/quick_entry_widget.xml").getroot()
        ids = {
            node.get("{http://schemas.android.com/apk/res/android}id")
            for node in layout.iter()
        }
        ids = {value for value in ids if value is not None}
        self.assertTrue(any(value.endswith("/quick_entry_income") for value in ids))
        self.assertTrue(any(value.endswith("/quick_entry_expense") for value in ids))
        self.assertTrue(any(value.endswith("/quick_entry_transfer") for value in ids))

    def test_widget_provider_launches_only_allowlisted_transaction_types(self):
        source = self.read(
            "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/QuickEntryAppWidgetProvider.kt"
        )
        for kind in ("income", "expense", "transfer"):
            self.assertIn(f'"{kind}"', source)
        self.assertIn("FLAG_IMMUTABLE", source)
        self.assertIn("FLAG_UPDATE_CURRENT", source)
        self.assertIn("MainActivity::class.java", source)

    def test_native_activity_validates_widget_kind_and_forwards_route(self):
        source = self.read(
            "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt"
        )
        self.assertIn('if (kind !in setOf("income", "expense", "transfer")) return null', source)
        self.assertIn('quickEntryChannel?.invokeMethod("openQuickEntry", route)', source)
        self.assertIn('"consumeQuickEntryRoute" -> result.success(consumeQuickEntryRoute())', source)

    def test_flutter_app_routes_only_to_existing_transaction_entry_screens(self):
        source = self.read("lib/app/app.dart")
        self.assertIn("com.hirenmodi1008/money_manager/quick_entry", source)
        self.assertIn("appRouter.go(route)", source)
        for kind in ("income", "expense", "transfer"):
            self.assertIn(f"'/transaction/new/{kind}'", source)

    def test_widget_does_not_write_financial_data_itself(self):
        source = self.read(
            "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/QuickEntryAppWidgetProvider.kt"
        )
        self.assertNotIn("SQLite", source)
        self.assertNotIn("TransactionRepository", source)


if __name__ == "__main__":
    unittest.main()
