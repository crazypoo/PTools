import importlib.util
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[2] / "Scripts/CI/validate_pt604_v1_release_gate.py"
SPEC = importlib.util.spec_from_file_location("pt604_gate", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


class PT604V1ReleaseGateTests(unittest.TestCase):
    def test_scope_and_ledger_contract(self):
        scope = MODULE.load_json(MODULE.SCOPE_PATH)
        ledger = MODULE.load_json(MODULE.LEDGER_PATH)
        self.assertEqual(scope["version"], "6.0.4")
        self.assertEqual(
            [task["id"] for task in ledger["tasks"]],
            [f"PT604-V1-{index:03d}" for index in range(1, 81)],
        )
        self.assertEqual(ledger["tasks"][0]["status"], "DONE")
        self.assertEqual(ledger["tasks"][-1]["status"], "PLANNED")

    def test_out_of_scope_path_is_rejected_by_pattern(self):
        scope = MODULE.load_json(MODULE.SCOPE_PATH)
        patterns = scope["scope"]["allowedSourcePatterns"] + scope["scope"]["allowedSupportPatterns"]
        self.assertFalse(MODULE.matches("PooToolsSource/Unrelated/PT604Leak.swift", patterns))
        self.assertTrue(MODULE.matches("PooToolsSource/Base/PTCollectionView.swift", patterns))

    def test_historical_debug_paths_are_protected(self):
        scope = MODULE.load_json(MODULE.SCOPE_PATH)
        protected = tuple(scope["scope"]["protectedHistoricalPaths"])
        self.assertTrue("PooToolsSource/Debug/PTDebugViewController.swift".startswith(protected))


if __name__ == "__main__":
    unittest.main()
