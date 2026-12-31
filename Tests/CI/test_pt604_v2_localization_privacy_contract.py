import json
import pathlib
import plistlib
import subprocess
import sys
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]


class PT604V2LocalizationPrivacyContractTests(unittest.TestCase):
    def test_string_catalog_has_complete_runtime_locales(self):
        catalog_path = ROOT / "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings"
        catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
        self.assertEqual(catalog["sourceLanguage"], "en")
        expected_locales = {"en", "es", "zh-Hans", "zh-Hant", "zh-HK"}
        self.assertGreater(len(catalog["strings"]), 0)

        def translated_units(value):
            if isinstance(value, dict):
                if "stringUnit" in value:
                    yield value["stringUnit"]
                for child in value.values():
                    yield from translated_units(child)
            elif isinstance(value, list):
                for child in value:
                    yield from translated_units(child)

        for key, entry in catalog["strings"].items():
            localizations = entry.get("localizations", {})
            self.assertTrue(expected_locales.issubset(localizations), key)
            for locale in expected_locales:
                units = list(translated_units(localizations[locale]))
                self.assertTrue(units, f"{key}:{locale}")
                for unit in units:
                    self.assertEqual(unit.get("state"), "translated", f"{key}:{locale}")
                    self.assertIsInstance(unit.get("value"), str, f"{key}:{locale}")

        for required_key in ("Loading", "PT TabBar action", "PT TabBar opens more tabs"):
            self.assertIn(required_key, catalog["strings"])

    def test_accessibility_semantics_do_not_enter_render_receipts(self):
        action = (ROOT / "PooToolsSource/Button/PTActionLayoutButton.swift").read_text(encoding="utf-8")
        receipt = (ROOT / "PooToolsSource/Core/PTUIRenderReceipt.swift").read_text(encoding="utf-8")
        self.assertIn("accessibilityLabel", action)
        self.assertIn("accessibilityValue", action)
        self.assertIn("payload-free", receipt)
        for forbidden in ("accessibilityLabel", "accessibilityValue", "UIImage", "UIView"):
            self.assertNotIn(forbidden, receipt)

    def test_privacy_contract_validator_passes(self):
        result = subprocess.run(
            [sys.executable, str(ROOT / "Scripts/CI/validate_pt6_privacy_contract.py")],
            cwd=ROOT,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout)

        main_manifest = plistlib.loads((ROOT / "PooToolsSource/Resource/PrivacyInfo.xcprivacy").read_bytes())
        device_manifest = plistlib.loads((ROOT / "PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy").read_bytes())
        main_types = {item["NSPrivacyAccessedAPIType"]: item for item in main_manifest["NSPrivacyAccessedAPITypes"]}
        device_types = {item["NSPrivacyAccessedAPIType"]: item for item in device_manifest["NSPrivacyAccessedAPITypes"]}
        self.assertIn("NSPrivacyAccessedAPICategoryDiskSpace", main_types)
        self.assertEqual(set(device_types), {"NSPrivacyAccessedAPICategoryDiskSpace"})
        self.assertEqual(device_types["NSPrivacyAccessedAPICategoryDiskSpace"]["NSPrivacyAccessedAPITypeReasons"], ["85F4.1"])


if __name__ == "__main__":
    unittest.main()
