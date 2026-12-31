import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


class PT604V1InputSelectionContractTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_fixture_is_complete(self):
        fixture = json.loads(self.read("Data/pt604-v1-input-selection-fixtures.json"))
        self.assertEqual(fixture["phase"], "F")
        self.assertEqual(fixture["tasks"], "PT604-V1-053..062")
        self.assertEqual(len(fixture["scenarios"]), 6)
        self.assertTrue(all(item["fixture"] == "synthetic" for item in fixture["scenarios"]))

    def test_search_uses_generation_and_target_size_admission(self):
        bar = self.read("PooToolsSource/SearchBar/PTSearchBar.swift")
        controller = self.read("PooToolsSource/Search/PTSearchViewController.swift")
        self.assertIn("searchImageGeneration", bar)
        self.assertIn("requestedSearchImageSize", bar)
        self.assertIn("markedTextRange", bar)
        self.assertIn("searchGenerationToken", controller)
        self.assertIn("lastStartedSnapshotID", controller)
        self.assertIn("taskCoordinator.isCurrent(generationToken)", controller)

    def test_form_refresh_and_async_commit_are_receipt_guarded(self):
        view = self.read("PooToolsSource/PToolsForm/PTFormView.swift")
        engine = self.read("PooToolsSource/PToolsForm/PTForm.swift")
        self.assertIn("fieldMutationReceipts", view)
        self.assertIn("submitReceipt", view)
        self.assertIn("currentlyFocusedFieldID", view)
        self.assertIn("await self?.refresh()", view)
        self.assertIn("guard revision == snapshot.revision", engine)
        self.assertNotIn("self.listView.contentCollectionView.reloadData()", view)

    def test_input_and_picker_events_are_deduplicated(self):
        password = self.read("PooToolsSource/Input/PTPasswordInputCoordinator.swift")
        growing = self.read("PooToolsSource/Input/PTGrowingText.swift")
        picker = self.read("PooToolsSource/Picker/PTBasePickerView.swift")
        switch = self.read("PooToolsSource/Switch/PTSwitch.swift")
        stepper = self.read("PooToolsSource/Stepper/PTStepperView.swift")
        sort_button = self.read("PooToolsSource/Button/PTSortButton.swift")
        self.assertIn("lastPasswordText", password)
        self.assertIn("lastConfirmationText", password)
        self.assertIn('guard (text ?? "").isEmpty else { return }', growing)
        self.assertIn("let changed = selectedRows[component] != safeRow", picker)
        self.assertIn("guard oldValue != isOn else { return }", switch)
        self.assertIn("dataListGeneration", stepper)
        self.assertIn("needsConstraintUpdate = true", sort_button)


if __name__ == "__main__":
    unittest.main()
