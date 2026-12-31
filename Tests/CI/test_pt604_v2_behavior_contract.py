import json
import pathlib
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(relative):
    return (ROOT / relative).read_text(encoding="utf-8")


class PT604V2BehaviorContractTests(unittest.TestCase):
    def test_ledger_and_consumer_matrix_are_complete(self):
        ledger = json.loads(read("Data/pt604-v2-task-ledger.json"))
        self.assertEqual(ledger["version"], "6.0.4")
        self.assertEqual([item["id"] for item in ledger["tasks"]],
                         [f"PT604-V2-{index:03d}" for index in range(1, 31)])
        self.assertEqual(ledger["phases"][-1]["status"], "DONE")

        matrix = json.loads(read("Data/pt604-v2-consumer-matrix.json"))
        self.assertEqual(matrix["schema"], "PT604-V2-High-Frequency-Consumer-Matrix/1")
        self.assertGreaterEqual(len(matrix["directConsumers"]), 10)
        self.assertGreaterEqual(len(matrix["demoConsumers"]), 5)
        for item in matrix["directConsumers"] + matrix["demoConsumers"]:
            self.assertTrue((ROOT / item["path"]).is_file(), item["path"])

    def test_generation_and_scene_boundaries_are_executable_contracts(self):
        prefetch = read("PooToolsSource/Base/PTCollectionPrefetchCoordinator.swift")
        form = read("PooToolsSource/PToolsForm/PTForm.swift")
        overlay = read("PooToolsSource/Overlay/PTOverlayPresentation.swift")
        self.assertIn("QuarantinedEntry", prefetch)
        self.assertIn("maximumQuarantinedEntries", prefetch)
        self.assertIn("cancellationQuarantineActive", prefetch)
        self.assertIn("PTFormMutationLease", form)
        self.assertIn("mutationInvalidated", form)
        self.assertIn("fieldMutationLeases", form)
        self.assertIn("private let owningScene: UIWindowScene", overlay)
        self.assertIn("window.windowScene === owningScene", overlay)
        self.assertIn("newWindow.windowScene === owningScene", overlay)

    def test_render_and_animation_paths_fence_stale_work(self):
        action = read("PooToolsSource/Button/PTActionLayoutButton.swift")
        tabbar = read("PooToolsSource/Base/PTTabBarView.swift")
        banner = read("PooToolsSource/ScrollBanner/PTBannerView.swift")
        self.assertRegex(action, r"private let renderOwnerID = UUID\(\)\.uuidString")
        self.assertNotIn('ownerID: "PTActionLayoutButton"', action)
        for marker in ("safeAreaInsets", "layoutDirection", "contentSizeCategory", "displayScale"):
            self.assertIn(marker, tabbar)
        self.assertIn("reloadGeneration == generation", banner)
        self.assertIn("guard collectionViewHost.scrollToPage(index: index, animated: animated) else { return }", banner)
        self.assertNotIn("self.setDescView(index: index)\n        self.setDescViewHeight(index: index)", banner)

    def test_collection_and_form_commit_contracts_stay_stable(self):
        collection = read("PooToolsSource/Base/PTCollectionView.swift")
        form = read("PooToolsSource/PToolsForm/PTForm.swift")
        form_view = read("PooToolsSource/PToolsForm/PTFormView.swift")
        image = read("PooToolsSource/Core/PTLoadImageFunction.swift")
        self.assertIn("refreshCommittedPhysicalBindings()", collection)
        self.assertIn("legacyAdmissionSectionID", collection)
        self.assertIn("beginFieldMutation", form_view)
        self.assertIn("validateFieldMutation", form)
        self.assertIn("PTImageRequestKey", image)
        self.assertIn("PTImageInFlightLease", image)
        self.assertIn("imageInFlightLeases", image)

    def test_ptweb_declares_every_direct_import_dependency(self):
        package = read("Package.swift")
        web = read("PooToolsSource/PToolsWeb/PTWeb.swift")
        target = re.search(r'\.target\(\s*\n\s*name: "PToolsWeb".*?dependencies: \[(.*?)\]', package, re.DOTALL)
        self.assertIsNotNone(target)
        dependencies = target.group(1)
        for dependency in ("PToolsWebBridge", "PToolsWebCore", "ptools", "SnapKit"):
            self.assertIn(f'"{dependency}"', dependencies)
        for imported in ("PToolsWebBridge", "PToolsWebCore", "ptools"):
            self.assertIn(f"import {imported}", web)


if __name__ == "__main__":
    unittest.main()
