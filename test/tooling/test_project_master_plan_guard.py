import pathlib
import unittest
import re

ROOT = pathlib.Path(__file__).resolve().parents[2]
PLAN = ROOT / "PROJECT_MASTER_PLAN.md"
README = ROOT / "README.md"


class ProjectMasterPlanGuardTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.plan = PLAN.read_text(encoding="utf-8")
        cls.readme = README.read_text(encoding="utf-8")

    def test_permanent_product_goal_and_all_major_requirement_groups_are_present(self):
        for phrase in (
            "Permanent project goal",
            "Dashboard and financial overview",
            "Transactions",
            "Accounts and categories",
            "Personal and business ledger",
            "Budgets and alerts",
            "Recurring transactions and reminders",
            "Reports and exports",
            "Import and migration",
            "Quick entry and platform integration",
            "Security, privacy and profile isolation",
            "Backup, restore and recovery",
            "Localization, appearance and date/time",
        ):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, self.plan)

    def test_mandatory_read_work_test_fix_update_workflow_is_present(self):
        for phrase in (
            "Open and read this entire `PROJECT_MASTER_PLAN.md`",
            "Select the first incomplete item",
            "Run focused tests first",
            "Fix every in-scope issue found",
            "update this file",
            "After all five planned milestones are complete",
        ):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, self.plan)

    def test_active_plan_contains_exactly_five_consecutive_milestone_rows(self):
        current = re.search(r"\*\*Current milestone in progress:\*\* (\d+)", self.plan)
        self.assertIsNotNone(current)
        start = int(current.group(1))
        section = self.plan.split("## 6. Active rolling plan:", 1)[1].split("## 7.", 1)[0]
        milestones = [int(value) for value in re.findall(r"^\| (\d+) \|", section, re.MULTILINE)]
        self.assertEqual(len(milestones), 5)
        self.assertEqual(milestones, list(range(milestones[0], milestones[0] + 5)))
        self.assertIn(start, milestones)
        self.assertEqual(milestones[-1], start + 3)

    def test_readme_points_to_permanent_control_file_and_latest_milestone(self):
        self.assertIn("PROJECT_MASTER_PLAN.md", self.readme)
        current = re.search(r"\*\*Current milestone in progress:\*\* (\d+)", self.plan)
        self.assertIsNotNone(current)
        self.assertIn(f"Latest milestone: {int(current.group(1)) - 1}", self.readme)


if __name__ == "__main__":
    unittest.main()
