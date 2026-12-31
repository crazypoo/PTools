import json
import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(relative):
    return (ROOT / relative).read_text(encoding="utf-8")


class PT604V1NavigationOverlayContractTests(unittest.TestCase):
    def test_scope_and_fixture_are_phase_e_aware(self):
        scope = json.loads(read("Data/pt604-v1-scope.json"))
        patterns = scope["scope"]["allowedSourcePatterns"]
        for pattern in (
            "PooToolsSource/Overlay/**",
            "PooToolsSource/Popover/**",
            "PooToolsSource/Banner/**",
            "PooToolsSource/Hud/**",
            "PooToolsSource/Loading/**",
            "PooToolsSource/PToolsConstraintLayout/**",
        ):
            self.assertIn(pattern, patterns)

        fixture = json.loads(read("Data/pt604-v1-navigation-overlay-fixtures.json"))
        self.assertEqual(fixture["phase"], "E")
        self.assertGreaterEqual(len(fixture["fixtures"]), 6)

    def test_navigation_reconcile_and_transition_ownership(self):
        container = read("PooToolsSource/Base/PTBaseViewController+Navigation.swift")
        manager = read("PooToolsSource/Base/PTNavigationBarManager.swift")
        support = read("PooToolsSource/Base/PTNavigationBarManager+Components.swift")
        self.assertIn("PTContentEdgeLayoutSignature", container)
        self.assertIn("contentEdgeLayoutSignature != nextSignature", container)
        self.assertIn("if edgeChanged", manager)
        self.assertIn("ownsTransition(coordinator, for: navigationController)", manager)
        self.assertIn("func ownsTransition", support)

    def test_overlay_admission_window_migration_and_geometry_cache(self):
        presentation = read("PooToolsSource/Overlay/PTOverlayPresentation.swift")
        modal = read("PooToolsSource/Overlay/PTOverlayModalRoute.swift")
        popover = read("PooToolsSource/Popover/PTPopover.swift")
        self.assertIn("rebindAttachedWindow", presentation)
        self.assertIn("lifecycleGeneration", modal)
        self.assertIn("records[popover.id] != nil", popover)
        self.assertIn("self.records[id] === record", popover)
        self.assertIn("geometrySignature", popover)
        self.assertIn("pauseTracking", popover)
        self.assertIn("resumeTracking", popover)

    def test_banner_and_hud_completion_ownership(self):
        banner = read("PooToolsSource/Banner/PTBannerPresenter.swift")
        hud = read("PooToolsSource/Hud/PTProgressHUD.swift")
        loading = read("PooToolsSource/Loading/PTHudView.swift")
        self.assertIn("currentRecord === record", banner)
        self.assertIn("expected: record", banner)
        self.assertIn("presentationGeneration", hud)
        self.assertIn("presentationSceneID", hud)
        self.assertIn("sessionGeneration", loading)
        self.assertIn("stopAnimating()", loading)

    def test_action_sheet_feedback_and_constraint_guards(self):
        sheet = read("PooToolsSource/ActionsheetAndAlert/PTActionSheetController.swift")
        alerts = read("PooToolsSource/ActionsheetAndAlert/PTAlertManager.swift")
        feedback = read("PooToolsSource/PToolsCore/PTFeedbackCenter.swift")
        nav = read("PooToolsSource/Base/PTBaseNavControl.swift")
        constraints = read("PooToolsSource/Category/UIView+PTEX+Constraints.swift")
        self.assertIn("claimAction()", sheet)
        self.assertIn("showingWindows.values.forEach", alerts)
        self.assertIn("emitThrottled", feedback)
        self.assertIn("emitThrottled(.navigation)", nav)
        self.assertIn("safeMultiplier", constraints)


if __name__ == "__main__":
    unittest.main()
