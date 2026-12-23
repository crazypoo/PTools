#!/usr/bin/env python3
# English: Validate the D05 scene ownership and shared mutable-state migration.
# Español: Valida la migración D05 de propiedad por escena y estado mutable compartido.
# 中文：验证 D05 场景归属与共享可变状态迁移。

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def read(path: str) -> str:
    return (ROOT / path).read_text(errors="ignore")


def main() -> int:
    failures: list[str] = []
    evidence_path = ROOT / "Scripts/deprecated_d05_scene_ownership.json"
    evidence = json.loads(evidence_path.read_text())
    tasks = [entry["task"] for entry in evidence["entries"]]
    expected_tasks = [f"PT6-DEPRECATED-{number:03d}" for number in range(41, 51)]
    if tasks != expected_tasks:
        failures.append("D05 evidence does not contain exactly PT6-DEPRECATED-041..050")
    if any(entry.get("status") != "CODE_DONE" for entry in evidence["entries"]):
        failures.append("every D05 task must be CODE_DONE before the phase can close")

    scene = read("PooToolsSource/Core/PTUtils+SceneConcurrency.swift")
    app_window = read("PooToolsSource/Category/UIApplication+PTEX.swift")
    macros = read("PooTools/PMacros.h")
    gcd = read("PooToolsSource/Core/PTGCDManager.swift")
    alerts = read("PooToolsSource/ActionsheetAndAlert/PTAlertManager.swift")
    alert_config = read("PooToolsSource/ActionsheetAndAlert/PTAlertConfig.swift")
    app_config = read("PooToolsSource/Base/PTAppBaseConfig.swift")
    launch_ad = read("PooToolsSource/ApplicationFunction/PTLaunchAdMonitor.swift")
    navigation = read("PooToolsSource/Base/PTNavigationBarManager.swift")
    camera = read("PooToolsSource/C7Collector/C7CollectorCamera.swift")
    camera_config = read("PooToolsSource/C7Collector/C7CameraConfig.swift")
    filter_config = read("PooToolsSource/C7Collector/PTCameraFilterConfig.swift")
    filter_controller = read("PooToolsSource/C7Collector/PTFilterCameraViewController.swift")
    theme = read("PooToolsSource/DarkMode/PTThemeProvider.swift")
    dark_mode = read("PooToolsSource/DarkMode/PTDrakModeOption.swift")
    ptools_theme = read("PooToolsSource/PToolsTheme/PTTheme.swift")
    color_picker = read("PooToolsSource/DebugColor/PTColorPickPlugin.swift")
    ruler = read("PooToolsSource/DebugRuler/PTViewRulerPlugin.swift")
    image_config = read("PooToolsSource/ImageEditor/PTImageEditorConfig.swift")
    hud = read("PooToolsSource/Loading/PTHudView.swift")
    profiler = read("PooToolsSource/LaunchTimeProfiler/PTLaunchProfiler.swift")

    for required in (
        "public enum PTSceneContext",
        "public static func connectedWindowScenes()",
        "public static func activeWindow(in scene: UIWindowScene? = nil)",
        "public struct PTDefaultSceneContextProvider",
        "public enum PTMainActorBridge",
    ):
        if required not in scene:
            failures.append(f"scene/concurrency primitive is missing: {required}")

    if "PTSceneContext._resolveActiveWindow()" not in app_window or "PTSceneContext._resolveActiveWindow()" not in read("PooToolsSource/Core/PTMarcos_swift.swift"):
        failures.append("legacy window adapters do not route through PTSceneContext")
    if macros.count("[UIApplication sharedApplication].keyWindow") != 1:
        failures.append("kKEYWINDOW compatibility macro changed unexpectedly")

    if "PTMainActorBridge.after(time, operation: block)" not in gcd or "PTMainActorBridge.perform(block)" not in gcd:
        failures.append("PTGCDManager main helpers do not use PTMainActorBridge")
    if "Task.detached" not in gcd:
        failures.append("background scheduling lost its explicit non-main boundary")

    for required in (
        "public init(sceneContextProvider: any PTSceneContextProviding",
        "private var sceneContainers: [String: SceneContainerBox]",
        "public func present(_ controller: PTAlertProtocol",
        "public func closeAll(completion: PTActionTask? = nil)",
    ):
        if required not in alerts:
            failures.append(f"alert instance boundary is missing: {required}")
    if "public override init()" not in alert_config:
        failures.append("PTAlertConfig has no instance initializer")

    for source, name in ((app_config, "PTAppBaseConfig"), (launch_ad, "PTLaunchAdMonitor")):
        if "public override init()" not in source:
            failures.append(f"{name} has no explicit instance initializer")
    if "PTAppBaseConfig.share.loadImageRetryMaxCount" in app_config or "PTAppBaseConfig.share.loadImageRetryInerval" in app_config:
        failures.append("PTAppBaseConfig instance method still reads retry values from shared")

    for required in (
        "public override init()",
        "private var navigationContextsBySceneID",
        "public func currentNavigationController(in scene: UIWindowScene)",
    ):
        if required not in navigation:
            failures.append(f"navigation scene owner is missing: {required}")

    for required in (
        "public let cameraConfig: C7CameraConfig",
        "public let filterConfig: PTCameraFilterConfig",
        "filterConfig: PTCameraFilterConfig = PTCameraFilterConfig()",
        "filterConfig.makeVideoExportFilePath()",
        "self.filterConfig.mergeVideos(fileUrls: self.recordUrls)",
    ):
        if required not in camera:
            failures.append(f"camera session configuration is missing: {required}")
    if "private let cameraConfig = PTCameraFilterConfig()" not in filter_controller:
        failures.append("filter camera controller still owns the shared filter config")
    if "public func makeVideoExportFilePath(format: String? = nil)" not in filter_config or "public func mergeVideos(fileUrls: [URL]" not in filter_config:
        failures.append("filter configuration has no instance export path helper")
    if "private let hudConfiguration = PTHudConfig()" not in camera_config or "PTHudView(config: self.hudConfiguration)" not in camera_config:
        failures.append("camera HUD is not session-owned")

    if "public init() {}" not in theme or "public struct PTTheme" not in theme:
        failures.append("theme provider does not expose an instance/value boundary")
    if "private final class PTDarkModeScheduleMonitor" not in dark_mode or "static let shared = PTDarkModeScheduleMonitor()" not in dark_mode:
        failures.append("dark-mode schedule monitor process owner is not documented in code")
    if "public final class PTThemeRegistry" not in ptools_theme or "case scene(String)" not in ptools_theme:
        failures.append("scene-aware theme registry evidence is missing")

    if "public func show(in scene: UIWindowScene)" not in color_picker or "public func show(in scene: UIWindowScene)" not in ruler:
        failures.append("debug overlay does not expose an explicit scene entry point")

    if "public override init()" not in image_config:
        failures.append("PTImageEditorConfig has no instance initializer")
    for required in ("public convenience init(config: PTHudConfig)", "public func configure(with config: PTHudConfig)"):
        if required not in hud:
            failures.append(f"HUD instance configuration is missing: {required}")

    for required in (
        "public init()",
        "public static let shared = LaunchVisualizer()",
        "func show(in scene: UIWindowScene)",
        "static let share = EntryWindow()",
    ):
        if required not in profiler:
            failures.append(f"launch profiler scene/process ownership evidence is missing: {required}")

    ownership = json.loads(read("Scripts/ui_singleton_ownership.json"))
    indexed_symbols = {entry["symbol"] for entry in ownership["entries"]}
    for symbol in (
        "PTAlertManager.shared",
        "PTNavigationBarManager.shared",
        "C7CameraConfig.share",
        "PTCameraFilterConfig.share",
        "PTHudConfig.share",
        "PTLaunchProfiler.shared",
        "LaunchVisualizer.shared",
        "EntryWindow.share",
    ):
        if symbol not in indexed_symbols:
            failures.append(f"shared ownership registry is missing {symbol}")

    if failures:
        for failure in failures:
            print(f"FAIL [DEPRECATED_D05_SCENE_OWNERSHIP] {failure}")
        return 1

    print("PASS [DEPRECATED_D05_SCENE_OWNERSHIP] scene=true mainActor=true alerts=true navigation=true camera=true theme=true debug=true hud=true launch=true")
    print("NOTE: shared compatibility entries remain intentionally available; D09 will decide final 6.0 removals after host/API evidence.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
