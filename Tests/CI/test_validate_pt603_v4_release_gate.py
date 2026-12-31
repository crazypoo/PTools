import importlib.util
import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "Scripts/CI/validate_pt603_v4_release_gate.py"
SPEC = importlib.util.spec_from_file_location("pt603_v4_gate", SCRIPT)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class PT603V4ReleaseGateTests(unittest.TestCase):
    def test_v3_anchor_is_required_for_current_scope(self):
        scope = json.loads((ROOT / "Data/pt603-v4-scope.json").read_text())
        MODULE.validate_scope({"PooToolsSource/Base/PTCollectionView.swift"}, scope, MODULE.history_paths())
        scope["v3Anchor"]["commit"] = "wrong"
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_scope({"Data/pt603-v4-scope.json"}, scope, MODULE.history_paths())

    def test_debug_path_is_always_rejected(self):
        scope = json.loads((ROOT / "Data/pt603-v4-scope.json").read_text())
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_scope({"PooToolsSource/Debug/PTDebugViewController.swift"}, scope, MODULE.history_paths())

    def test_v4_ledger_closes_exactly_nine_tasks(self):
        ledger = json.loads((ROOT / "Data/pt603-v4-task-ledger.json").read_text())
        MODULE.validate_ledger(ledger, None, True, "A", False)
        ledger["tasks"][8]["status"] = "PLANNED"
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_ledger(ledger, None, True, "E", False)

    def test_candidate_scope_rejects_unapproved_new_path(self):
        scope = json.loads((ROOT / "Data/pt603-v4-scope.json").read_text())
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_scope({"PooToolsSource/Business/Unexpected.swift"}, scope, MODULE.history_paths())

    def test_fixture_hash_is_bound_to_raw_source(self):
        scope = json.loads((ROOT / "Data/pt603-v4-scope.json").read_text())
        contract = json.loads((ROOT / "Data/pt603-v4-release-contract.json").read_text())
        acceptance = json.loads((ROOT / "Data/pt603-v4-acceptance-matrix.json").read_text())
        manifest = json.loads((ROOT / "Data/pt603-v4-ab-manifest.json").read_text())
        MODULE.validate_artifacts(scope, contract, acceptance, manifest, None, True)
        manifest["fixture"]["hash"] = "wrong"
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_artifacts(scope, contract, acceptance, manifest, None, True)

    def test_porcelain_parser_keeps_unicode_and_rename_paths(self):
        payload = (
            b" M file with space.swift\0R  old.swift\0new.swift\0?? "
            + "测试.swift".encode("utf-8")
            + b"\0"
        )
        paths = MODULE.paths_from_porcelain(payload)
        self.assertIn("file with space.swift", paths)
        self.assertIn("old.swift", paths)
        self.assertIn("new.swift", paths)
        self.assertIn("测试.swift", paths)


if __name__ == "__main__":
    unittest.main()
