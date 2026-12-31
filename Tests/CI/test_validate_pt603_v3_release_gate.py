import importlib.util
import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
MODULE_PATH = ROOT / "Scripts/CI/validate_pt603_v3_release_gate.py"
SPEC = importlib.util.spec_from_file_location("pt603_v3_gate", MODULE_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


class PT603V3ReleaseGateTests(unittest.TestCase):
    def test_exact_history_union_allows_v1_and_v2_paths(self):
        scope = json.loads((ROOT / "Data/pt603-v3-scope.json").read_text())
        history = MODULE.history_paths()
        self.assertIn("PooToolsSource/Base/PTCollectionView.swift", history)
        self.assertIn(".github/workflows/release-validation.yml", history)
        MODULE.validate_scope({"PooToolsSource/Base/PTCollectionView.swift", "Data/pt603-v3-task-ledger.json"}, scope, history)

    def test_new_unapproved_path_is_rejected(self):
        scope = json.loads((ROOT / "Data/pt603-v3-scope.json").read_text())
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_scope({"PooToolsSource/Other/Business.swift"}, scope, MODULE.history_paths())

    def test_debug_path_is_always_rejected(self):
        scope = json.loads((ROOT / "Data/pt603-v3-scope.json").read_text())
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_scope({"PooToolsSource/Debug/PTDebugViewController.swift"}, scope, MODULE.history_paths())

    def test_done_task_requires_non_empty_existing_source(self):
        ledger = {
            "schema": "PT603-V3-Collection-Task-Ledger/1",
            "version": "6.0.3",
            "baseline": MODULE.BASELINE,
            "statusPolicy": ["PLANNED", "DONE"],
            "tasks": [{"id": f"PT603-V3-{index:03d}", "phase": next(name for name, values in MODULE.PHASE_RANGES.items() if index in values), "priority": "P0", "status": "PLANNED", "sourceFiles": []} for index in range(1, 14)],
        }
        ledger["tasks"][0].update({"status": "DONE", "sourceFiles": []})
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_ledger(ledger, None, True, "A", False)

    def test_phase_requires_only_its_completed_tasks(self):
        data = json.loads((ROOT / "Data/pt603-v3-task-ledger.json").read_text())
        MODULE.validate_ledger(data, None, True, "A", False)
        data["tasks"][2]["status"] = "PLANNED"
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_ledger(data, None, True, "B", False)

    def test_wrong_anchor_is_rejected(self):
        scope = json.loads((ROOT / "Data/pt603-v3-scope.json").read_text())
        scope["approvedHistory"][0]["commit"] = "wrong"
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_scope({"Data/pt603-v3-scope.json"}, scope, MODULE.history_paths())

    def test_manifest_must_use_real_fixture_source(self):
        manifest = json.loads((ROOT / "Data/pt603-v3-ab-manifest.json").read_text())
        self.assertTrue(manifest["fixture"]["publicAPIOnly"])
        self.assertFalse(manifest["fixture"]["privateDependencies"])
        self.assertTrue((ROOT / manifest["fixture"]["source"]).is_file())


if __name__ == "__main__":
    unittest.main()
