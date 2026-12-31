import importlib.util
import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "Scripts/CI/pt603_v3_ab_harness.py"
SPEC = importlib.util.spec_from_file_location("pt603_v3_ab_harness", SCRIPT)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def sample(**overrides):
    value = {
        "baselineCommit": "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6",
        "candidateCommit": "candidate",
        "fixtureHash": "fixture-hash-real",
        "deviceModel": "iPhone15,3",
        "osBuild": "22A",
        "xcodeVersion": "Xcode 26",
        "sdk": "iPhoneOS",
        "configuration": "Release",
        "workload": "fixed-normal-10k-first-screen",
        "mode": "baseline",
        "elapsedNanoseconds": 1,
        "hitchTimeRatio": 0.0,
        "cpuPercent": 1.0,
        "memoryPeakBytes": 1,
        "status": "PASS",
    }
    value.update(overrides)
    return value


class PT603V3ABHarnessTests(unittest.TestCase):
    def test_empty_samples_remain_pending(self):
        status, _ = MODULE.validate_samples({"samples": []})
        self.assertEqual(status, "PENDING_JAX")

    def test_placeholder_fixture_is_rejected(self):
        status, messages = MODULE.validate_samples({"samples": [sample(fixtureHash="SUPPLIED_BY_HARNESS")]})
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("placeholder" in message for message in messages))

    def test_synthetic_source_is_rejected(self):
        status, messages = MODULE.validate_samples({"samples": [sample(source="synthetic")]})
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("synthetic" in message for message in messages))

    def test_complete_run_requires_both_modes_and_workloads(self):
        status, messages = MODULE.validate_samples(
            {"samples": [sample()]},
            require_complete=True,
        )
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("both baseline and candidate" in message for message in messages))

    def test_manifest_candidate_and_fixture_are_bound(self):
        manifest = {
            "fixture": {"hash": "fixture-hash-real"},
            "candidate": {"commit": "candidate"},
        }
        status, _ = MODULE.validate_samples({"samples": [sample()]}, manifest)
        self.assertEqual(status, "PASS")


if __name__ == "__main__":
    unittest.main()
