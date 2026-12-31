import importlib.util
import json
import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "Scripts/CI/pt603_v4_ab_harness.py"
SPEC = importlib.util.spec_from_file_location("pt603_v4_ab_harness", SCRIPT)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


MANIFEST = json.loads((ROOT / "Data/pt603-v4-ab-manifest.json").read_text())


def sample(**overrides):
    value = {
        "sampleID": "sample-0",
        "baselineCommit": MODULE.BASELINE["commit"],
        "baselineTree": MODULE.BASELINE["tree"],
        "candidateCommit": "candidate",
        "candidateTree": "candidate-tree",
        "fixtureHash": MANIFEST["fixture"]["hash"],
        "sourceHash": MANIFEST["fixture"]["sourceHash"],
        "hostID": "PT603CollectionABHost",
        "deviceModel": "iPhone15,3",
        "osBuild": "22A",
        "xcodeVersion": "Xcode 26",
        "sdk": "iPhoneOS",
        "configuration": "Release",
        "seed": MODULE.HOST_SEED,
        "workloadVersion": MODULE.WORKLOAD_VERSION,
        "workload": "fixed-normal-10k-first-screen",
        "mode": "baseline",
        "sampleKind": "cold",
        "elapsedNanoseconds": 1,
        "hitchTimeRatio": 0.0,
        "cpuPercent": 0.0,
        "memoryPeakBytes": 1,
        "status": "PASS",
    }
    value.update(overrides)
    return value


class PT603V4ABHarnessTests(unittest.TestCase):
    def test_empty_samples_are_pending(self):
        status, _ = MODULE.validate_samples({"samples": []}, MANIFEST)
        self.assertEqual(status, "PENDING_JAX")

    def test_partial_pair_is_pending_not_pass(self):
        status, _ = MODULE.validate_samples({"samples": [sample()]}, MANIFEST)
        self.assertEqual(status, "PENDING_JAX")

    def test_duplicate_sample_id_is_fail(self):
        first = sample()
        second = sample(workload="public-single-row-update", sampleKind="warm")
        status, messages = MODULE.validate_samples({"samples": [first, second]}, MANIFEST)
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("duplicate sampleID" in message for message in messages))

    def test_zero_elapsed_is_not_missing_evidence(self):
        status, messages = MODULE.validate_samples({"samples": [sample(elapsedNanoseconds=0)]}, MANIFEST)
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("positive elapsedNanoseconds" in message for message in messages))

    def test_wrong_fixture_hash_is_fail(self):
        status, messages = MODULE.validate_samples({"samples": [sample(fixtureHash="wrong")]}, MANIFEST)
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("fixture hash" in message for message in messages))

    def test_working_tree_is_not_complete_release_evidence(self):
        status, messages = MODULE.validate_samples(
            {"samples": [sample(candidateCommit="WORKING_TREE", candidateTree="WORKING_TREE")]},
            MANIFEST,
            require_complete=True,
        )
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("WORKING_TREE" in message for message in messages))

    def test_exact_sample_plan_passes(self):
        samples = []
        index = 0
        for (workload, mode, sample_kind), count in MODULE._expected_groups().items():
            for _ in range(count):
                samples.append(sample(sampleID=f"sample-{index}",
                                      workload=workload,
                                      mode=mode,
                                      sampleKind=sample_kind))
                index += 1
        status, messages = MODULE.validate_samples({"samples": samples}, MANIFEST, require_complete=True)
        self.assertEqual(status, "PASS", messages)


if __name__ == "__main__":
    unittest.main()
