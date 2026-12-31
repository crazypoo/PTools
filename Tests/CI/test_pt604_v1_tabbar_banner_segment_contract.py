import json
import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(relative):
    return (ROOT / relative).read_text(encoding="utf-8")


class PT604V1TabBarBannerSegmentContractTests(unittest.TestCase):
    def test_fixture_is_complete(self):
        fixture = json.loads(read("Data/pt604-v1-tabbar-banner-segment-fixtures.json"))
        self.assertEqual(fixture["phase"], "G")
        self.assertEqual(fixture["tasks"], "PT604-V1-063..072")
        self.assertEqual(len(fixture["scenarios"]), 6)
        self.assertTrue(all(item["fixture"] == "synthetic" for item in fixture["scenarios"]))

    def test_tabbar_uses_one_presentation_input_owner(self):
        view = read("PooToolsSource/Base/PTTabBarView.swift")
        item = read("PooToolsSource/Base/PTTabBarItemView.swift")
        self.assertIn("PTTabBarPresentationInputSignature", view)
        self.assertIn("guard signature != lastPresentationInputSignature else { return }", view)
        self.assertIn("selectionPreview != preview", item)
        self.assertIn("guard currentAdaptiveAxis != axis else { return }", item)

    def test_banner_restores_logical_identifier(self):
        banner = read("PooToolsSource/ScrollBanner/PTBannerView.swift")
        self.assertIn("preservingLogicalIdentifier", banner)
        self.assertIn("currentLogicalIdentifier", banner)
        self.assertIn("restoredIndex", banner)
        self.assertIn("reloadGeneration == generation", banner)

    def test_segment_and_page_container_bound_high_frequency_updates(self):
        segmented = read("PooToolsSource/SegmentControl/PTSegmentedView.swift")
        page_container = read("PooToolsSource/SegmentControl/PTPageContainer.swift")
        paging = read("PooToolsSource/SegmentControl/PTPaging.swift")
        nested = read("PooToolsSource/SegmentControl/PTNestedScrollCoordinator.swift")
        self.assertIn("IndicatorLayoutSignature", segmented)
        self.assertIn("currentSnapshot.sectionIdentifiers == [.main]", segmented)
        self.assertIn("lastLayoutBounds", page_container)
        self.assertIn("cachedHeaderMeasurement", paging)
        self.assertIn("lastReportedCollapseProgress", nested)

    def test_page_controls_keep_bounded_and_local_updates(self):
        base = read("PooToolsSource/PageControl/PTPageControllable.swift")
        image = read("PooToolsSource/PageControl/PTImagePageControl.swift")
        self.assertIn("maximumRenderablePageCount", base)
        self.assertIn("guard oldValue != pageCount else { return }", base)
        self.assertIn("guard oldValue != progress", base)
        self.assertIn("guard count != dots.count else", image)


if __name__ == "__main__":
    unittest.main()
