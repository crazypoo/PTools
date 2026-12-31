import json
import pathlib
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(relative):
    return (ROOT / relative).read_text(encoding="utf-8")


def load(relative):
    return json.loads(read(relative))


class PT604V1PhaseHContractTests(unittest.TestCase):
    def test_phase_h_ledger_is_closed_with_separate_external_validation(self):
        ledger = load("Data/pt604-v1-task-ledger.json")
        phase = next(item for item in ledger["phases"] if item["id"] == "H")
        self.assertEqual(phase["status"], "DONE")
        self.assertEqual(phase["static"], "PASS")
        self.assertEqual(phase["unit"], "PASS")
        self.assertEqual(phase["external"], "PENDING_JAX")
        tasks = [item for item in ledger["tasks"] if item["phase"] == "H"]
        self.assertEqual([item["id"] for item in tasks], [f"PT604-V1-{index:03d}" for index in range(73, 81)])
        self.assertTrue(all(item["status"] in {"DONE", "NO_CHANGE_VERIFIED"} for item in tasks))

    def test_source_ownership_audit_is_spm_only_for_ptools(self):
        audit = load("Data/pt604-v1-source-ownership-audit.json")
        self.assertTrue(audit["swiftPackage"]["publicProductNamesUnique"])
        self.assertEqual(audit["swiftPackage"]["ptoolsProductOccurrences"], 1)
        self.assertFalse(audit["cocoaPodsBoundary"]["activePToolsPodDeclaration"])
        self.assertFalse(audit["cocoaPodsBoundary"]["podLockPToolsEntry"])
        self.assertFalse(audit["buttonRetirement"]["retiredFileExists"])
        self.assertEqual(audit["buttonRetirement"]["activeXcodeFileReferences"], 0)
        self.assertFalse(audit["buttonRetirement"]["compatibilityAliasOrWrapper"])

    def test_old_button_has_no_active_class_or_construction(self):
        source_paths = list((ROOT / "PooToolsSource").glob("**/*.swift"))
        source = "\n".join(path.read_text(encoding="utf-8", errors="ignore") for path in source_paths)
        self.assertNotRegex(source, r"\bclass\s+PTLayoutButton\b")
        self.assertNotRegex(source, r"\bPTLayoutButton\s*\(")
        project = read("PooTools.xcodeproj/project.pbxproj")
        self.assertNotIn("PTLayoutButton.swift", project)
        action_button = read("PooToolsSource/Button/PTActionLayoutButton.swift")
        self.assertIn("public enum PTLayoutButtonStyle", action_button)

    def test_consumer_matrix_paths_are_real_and_external_hosts_are_pending(self):
        matrix = load("Data/pt604-v1-consumer-matrix.json")
        rows = matrix["productionConsumers"] + matrix["demoConsumers"] + matrix["fixturesAndTests"]
        self.assertGreaterEqual(len(rows), 29)
        for row in rows:
            self.assertTrue((ROOT / row["path"]).exists(), row["path"])
            self.assertEqual(row["static"], "STATIC_REVIEWED")
            self.assertEqual(row["host"], "PENDING_JAX")
        self.assertTrue(all(item["status"] == "PENDING_JAX" for item in matrix["externalHosts"]))

    def test_runbook_does_not_claim_performance_samples(self):
        runbook = read("Data/pt604-v1-ab-runbook.md")
        self.assertIn("6.0.3", runbook)
        self.assertIn("6.0.4", runbook)
        self.assertIn("5 次 cold + 10 次 warm", runbook)
        self.assertIn("不能把 `WORKING_TREE`", runbook)
        self.assertIn("PENDING_JAX", runbook)
        self.assertNotIn("p50=", runbook)
        self.assertNotIn("FPS=", runbook)

    def test_phase_h_evidence_separates_device_archive_and_performance(self):
        evidence = load("Data/pt604-v1-phase-h-evidence.json")
        self.assertEqual(evidence["status"], "DONE")
        self.assertEqual(evidence["static"], "PASS")
        self.assertEqual(evidence["unit"], "PASS")
        self.assertTrue(all(value == "PENDING_JAX" for value in evidence["externalChecks"].values()))

    def test_release_docs_describe_candidate_and_breaking_migration(self):
        self.assertIn("6.0.4", read("README.md"))
        self.assertIn("PTLayoutButton", read("README.md"))
        self.assertIn("PT604-V1-001～080", read("ROADMAP.md"))
        self.assertIn("PT604-V1-001～080", read("CHANGELOG.md"))
        self.assertIn("PT604-V1-073～080", read("RELEASE.md"))


if __name__ == "__main__":
    unittest.main()
