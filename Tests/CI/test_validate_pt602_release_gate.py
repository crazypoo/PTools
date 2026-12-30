#!/usr/bin/env python3
"""Small negative/utility tests for the PT602 candidate gate.

These tests deliberately avoid Swift/Xcode so a missing host tool is not
mistaken for a source failure.
"""

from __future__ import annotations

import importlib.util
import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "Scripts/CI/validate_pt602_release_gate.py"
SPEC = importlib.util.spec_from_file_location("pt602_release_gate", SCRIPT)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class ReleaseGateTests(unittest.TestCase):
    def test_rename_status_contains_both_paths(self) -> None:
        payload = b"R100\0old/file.swift\0new/file.swift\0"
        self.assertEqual(
            MODULE.paths_from_name_status(payload),
            {"old/file.swift", "new/file.swift"},
        )

    def test_missing_tool_is_blocked_environment(self) -> None:
        message, code = MODULE.classify_tool_failure(FileNotFoundError("swiftc"))
        self.assertEqual(code, 78)
        self.assertIn("unavailable", message)

    def test_syntax_failure_is_not_environment_blocked(self) -> None:
        message, code = MODULE.classify_tool_failure(RuntimeError("syntax error"))
        self.assertEqual(code, 1)
        self.assertEqual(message, "syntax error")


if __name__ == "__main__":
    unittest.main()
