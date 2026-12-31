#!/usr/bin/env python3
"""Negative tests for the PT603 V2 source gate and A/B harness."""

from __future__ import annotations

import importlib.util
import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


def load(name: str, relative: str):
    path = ROOT / relative
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


GATE = load("pt603_v2_release_gate", "Scripts/CI/validate_pt603_v2_release_gate.py")
HARNESS = load("pt603_v2_ab_harness", "Scripts/CI/pt603_v2_ab_harness.py")


class PT603V2ReleaseGateTests(unittest.TestCase):
    def test_rename_status_contains_both_paths(self) -> None:
        payload = b"R100\0old/PTCollection.swift\0new/PTCollection.swift\0"
        self.assertEqual(
            GATE.paths_from_name_status(payload),
            {"old/PTCollection.swift", "new/PTCollection.swift"},
        )

    def test_scope_rejects_unrelated_module(self) -> None:
        with self.assertRaises(GATE.GateError):
            GATE.validate_scope({"PooToolsSource/Debug/PTDebugFunction.swift"})

    def test_scope_accepts_collection_and_gate_artifacts(self) -> None:
        GATE.validate_scope({
            "PooToolsSource/Base/PTCollectionView.swift",
            "Data/pt603-v2-task-ledger.json",
            "Scripts/CI/validate_pt603_v2_release_gate.py",
            "README.md",
        })

    def test_sample_validation_rejects_placeholder_fixture(self) -> None:
        sample = {
            "baselineCommit": "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6",
            "candidateCommit": "candidate",
            "fixtureHash": "SUPPLIED_BY_HARNESS",
            "deviceModel": "iPhone",
            "osBuild": "iOS",
            "xcodeVersion": "Xcode",
            "sdk": "iPhoneOS",
            "configuration": "Release",
            "workload": "fixed-normal-10k-first-screen",
            "mode": "warm",
            "elapsedNanoseconds": 1,
            "hitchTimeRatio": 0,
            "cpuPercent": 0,
            "memoryPeakBytes": 1,
            "status": "PASS",
        }
        status, messages = HARNESS.validate_samples({"samples": [sample]})
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("placeholder" in message for message in messages))

    def test_mixed_candidate_samples_are_rejected(self) -> None:
        base = {
            "baselineCommit": "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6",
            "candidateCommit": "candidate-a",
            "fixtureHash": "hash",
            "deviceModel": "iPhone",
            "osBuild": "iOS",
            "xcodeVersion": "Xcode",
            "sdk": "iPhoneOS",
            "configuration": "Release",
            "workload": "fixed-normal-10k-first-screen",
            "mode": "warm",
            "elapsedNanoseconds": 1,
            "hitchTimeRatio": 0,
            "cpuPercent": 0,
            "memoryPeakBytes": 1,
            "status": "PASS",
        }
        other = dict(base, candidateCommit="candidate-b")
        status, messages = HARNESS.validate_samples({"samples": [base, other]})
        self.assertEqual(status, "FAIL")
        self.assertTrue(any("candidateCommit" in message for message in messages))

    def test_empty_samples_remain_pending_not_pass(self) -> None:
        status, messages = HARNESS.validate_samples({"samples": []})
        self.assertEqual(status, "PENDING_JAX")
        self.assertTrue(messages)


if __name__ == "__main__":
    unittest.main()
