import importlib.util
import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "Scripts/CI/pt604_v1_ab_harness.py"
SPEC = importlib.util.spec_from_file_location("pt604_ab", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


class PT604V1ABHarnessTests(unittest.TestCase):
    def manifest(self):
        return json.loads((ROOT / "Data/pt604-v1-ab-manifest.json").read_text())

    def test_static_placeholder_is_not_complete_evidence(self):
        manifest = self.manifest()
        self.assertEqual(MODULE.validate_manifest(manifest, working_tree=True), [])
        errors = MODULE.validate_manifest(manifest, require_complete=True, working_tree=True)
        self.assertTrue(any("placeholders" in error for error in errors))

    def test_candidate_tree_must_be_bound_to_commit(self):
        manifest = self.manifest()
        manifest["status"] = "READY_COMPLETE"
        manifest["candidate"] = {
            "commit": MODULE.BASELINE["commit"],
            "tree": "wrong-tree",
        }
        errors = MODULE.validate_manifest(manifest,
                                          require_complete=True,
                                          candidate=MODULE.BASELINE["commit"],
                                          working_tree=False)
        self.assertTrue(any("tree" in error for error in errors))


if __name__ == "__main__":
    unittest.main()
