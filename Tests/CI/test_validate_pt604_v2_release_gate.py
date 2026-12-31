import importlib.util
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "Scripts/CI/validate_pt604_v2_release_gate.py"
SPEC = importlib.util.spec_from_file_location("pt604_v2_gate", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


class PT604V2ReleaseGateTests(unittest.TestCase):
    def test_exact_directory_matching_does_not_accept_prefix_siblings(self):
        self.assertTrue(MODULE.pattern_matches("PooToolsSource/Core/PTLoadImageFunction.swift", "PooToolsSource/Core/**"))
        self.assertFalse(MODULE.pattern_matches("PooToolsSource/CoreExtra/PTLoadImageFunction.swift", "PooToolsSource/Core/**"))
        self.assertFalse(MODULE.pattern_matches("VERSION.tmp", "VERSION"))

    def test_protected_debug_prefix_is_rejected(self):
        scope = MODULE.load_json(ROOT / "Data/pt604-v2-scope.json")
        protected = tuple(scope["scope"]["protectedPrefixes"])
        self.assertTrue("PooToolsSource/Debug/PTDebugViewController.swift".startswith(protected))

    def test_v2_ledger_has_contiguous_ids(self):
        ledger = MODULE.load_json(ROOT / "Data/pt604-v2-task-ledger.json")
        self.assertEqual(
            [task["id"] for task in ledger["tasks"]],
            [f"PT604-V2-{index:03d}" for index in range(1, 31)],
        )

    def test_manifest_has_two_release_schemes_and_deterministic_host(self):
        manifest = MODULE.load_json(ROOT / "Data/pt604-v2-ab-manifest.json")
        self.assertEqual(manifest["host"]["id"], "PT604V2HighFrequencyHost")
        self.assertEqual(manifest["host"]["seed"], "0x604_0002")
        self.assertEqual(len(manifest["schemes"]), 2)
        self.assertEqual([scheme["configuration"] for scheme in manifest["schemes"]], ["Release", "Release"])

    def test_release_manifest_rejects_placeholder_candidate(self):
        scope = MODULE.load_json(ROOT / "Data/pt604-v2-scope.json")
        contract = MODULE.load_json(ROOT / "Data/pt604-v2-release-contract.json")
        acceptance = MODULE.load_json(ROOT / "Data/pt604-v2-acceptance-matrix.json")
        manifest = MODULE.load_json(ROOT / "Data/pt604-v2-ab-manifest.json")
        with self.assertRaises(MODULE.GateError):
            MODULE.validate_artifacts(scope, contract, acceptance, manifest, "HEAD", False)


if __name__ == "__main__":
    unittest.main()
