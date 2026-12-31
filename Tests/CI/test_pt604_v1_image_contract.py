import json
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURES = ROOT / "Data/pt604-v1-image-regression-fixtures.json"
LOADER = ROOT / "PooToolsSource/Core/PTLoadImageFunction.swift"
GIF_MANAGER = ROOT / "PooToolsSource/Core/PTGifManager.swift"
VIEW = ROOT / "PooToolsSource/Category/UIView+PTEX.swift"
IMAGE_VIEW = ROOT / "PooToolsSource/Category/UIImageView+PTEX.swift"


class PT604V1ImageContractTests(unittest.TestCase):
    def test_fixture_contract_is_complete(self):
        data = json.loads(FIXTURES.read_text(encoding="utf-8"))
        self.assertEqual(data["phase"], "C")
        self.assertEqual(data["status"], "STATIC_PASS")
        self.assertGreaterEqual(len(data["cases"]), 8)
        self.assertEqual(data["limits"]["defaultMaximumPixelSize"], 4096)

    def test_request_key_and_decode_guards_are_present(self):
        source = LOADER.read_text(encoding="utf-8")
        self.assertIn("public struct PTImageRequestKey: Hashable, Sendable", source)
        self.assertIn("public nonisolated static let maximumImageDataBytes", source)
        self.assertIn("withTaskCancellationHandler", source)
        self.assertIn("PTImageDownsampler.defaultMaximumPixelSize", source)
        self.assertIn("ImageResource(downloadURL: url", source)

    def test_zero_size_and_owner_guards_are_present(self):
        source = VIEW.read_text(encoding="utf-8")
        self.assertIn("validRequestedTarget", source)
        self.assertIn("for _ in 0..<90", source)
        self.assertIn("ptLoadUUID == loadID", source)
        self.assertIn("setEmpty()", source)

    def test_gif_manager_is_weak_and_bounded(self):
        source = GIF_MANAGER.read_text(encoding="utf-8")
        self.assertIn("weak var value: PlatformImageView?", source)
        self.assertIn("PTGifRemoteDataCache", source)
        self.assertIn("maximumEntries", source)
        self.assertIn("compactDisplayViews", source)
        self.assertNotIn("DispatchQueue.global(qos: .userInteractive).sync", source)

    def test_gif_view_uses_manager_cache_api_and_owner_token(self):
        source = IMAGE_VIEW.read_text(encoding="utf-8")
        self.assertIn("cachedRemoteData(for: url)", source)
        self.assertIn("cacheRemoteData(data, for: url)", source)
        self.assertIn("gifDownloadToken == loadToken", source)
        self.assertIn("cancelGifDownload()", source)


if __name__ == "__main__":
    unittest.main()
