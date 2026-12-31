import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
ACTION = ROOT / "PooToolsSource/Button/PTActionLayoutButton.swift"
OLD_BUTTON = ROOT / "PooToolsSource/Button/PTLayoutButton.swift"
BASE_CELL = ROOT / "PooToolsSource/Base/PTBaseCellOption.swift"
FUSION = ROOT / "PooToolsSource/Base/PTFusionCell.swift"
RICH_CACHE = ROOT / "PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift"
RICH_LAYOUT = ROOT / "PooToolsSource/PToolsUIFoundation/PTRichTextLayout.swift"
RICH_MEDIA = ROOT / "PooToolsSource/PToolsUIFoundation/PTRichTextMediaController.swift"
PBX = ROOT / "PooTools.xcodeproj/project.pbxproj"


class PT604V1ButtonCellRichTextContractTests(unittest.TestCase):
    def test_old_button_is_removed_but_shared_style_is_canonical(self):
        self.assertFalse(OLD_BUTTON.exists())
        action = ACTION.read_text(encoding="utf-8")
        self.assertIn("@objc public enum PTLayoutButtonStyle: Int", action)
        self.assertIn("case image", action)
        self.assertIn("PTActionLayoutButtonRenderState", action)
        self.assertIn("public private(set) var renderReceipt", action)
        self.assertNotIn("class PTLayoutButton", action)
        self.assertNotIn("PBXFileReference.*PTLayoutButton.swift", PBX.read_text(encoding="utf-8"))

    def test_action_button_has_stateful_visual_and_image_ownership(self):
        source = ACTION.read_text(encoding="utf-8")
        for marker in (
            "public var borderWidth",
            "public var borderColor",
            "private lazy var glassBackgroundView",
            "compatibilityImageLoadID",
            "resolvedImageTargetSize()",
            "targetSize: resolvedImageTargetSize()",
            "guard isEnabled, !isLoading",
        ):
            self.assertIn(marker, source)

    def test_cell_reuse_and_fusion_dirty_domains_are_explicit(self):
        base = BASE_CELL.read_text(encoding="utf-8")
        fusion = FUSION.read_text(encoding="utf-8")
        for marker in (
            "private struct Entry",
            "let generation: UUID",
            "finish(identifier: identifier, generation: generation)",
            "open override func prepareForReuse()",
            "resetSwipeActions()",
        ):
            self.assertIn(marker, base)
        for marker in (
            "private struct PTFusionRenderSignature",
            "lastRenderSignature",
            "applyText(model)",
            "applyImages(model)",
        ):
            self.assertIn(marker, fusion)

    def test_rich_text_cache_is_dimension_and_trait_aware(self):
        source = RICH_CACHE.read_text(encoding="utf-8")
        for marker in (
            "public let constrainedHeight",
            "public let maximumNumberOfLines",
            "public let lineBreakMode",
            "public let semanticRevision",
            "if scaled >= Double(Int64.max)",
            "while values.count > policy.countLimit || totalCost > policy.costLimit",
        ):
            self.assertIn(marker, source)

    def test_rich_text_layout_and_attachment_ownership_are_bounded(self):
        layout = RICH_LAYOUT.read_text(encoding="utf-8")
        media = RICH_MEDIA.read_text(encoding="utf-8")
        for marker in (
            "private struct LabelTextKitCache",
            "labelTextKitCache",
            "ptRichTextContentHash(attributedText)",
            "private var pendingIdentifiers",
            "let requestID = \"\\(ownerID):\\(attachmentID)\"",
            "private func scheduleRender()",
        ):
            self.assertIn(marker, layout)
        self.assertIn("private var pendingMediaIDs", media)
        self.assertIn("private func scheduleRender()", media)
        self.assertNotIn("coordinator.cancelAll()", layout)

    def test_phase_contract_mentions_d(self):
        contract = json.loads((ROOT / "Data/pt604-v1-release-contract.json").read_text())
        self.assertEqual(contract["version"], "6.0.4")
        ledger = json.loads((ROOT / "Data/pt604-v1-task-ledger.json").read_text())
        phase = next(item for item in ledger["phases"] if item["id"] == "D")
        self.assertEqual(phase["tasks"], "PT604-V1-029..042")


if __name__ == "__main__":
    unittest.main()
