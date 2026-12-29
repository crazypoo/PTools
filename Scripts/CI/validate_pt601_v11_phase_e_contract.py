#!/usr/bin/env python3
"""Static contracts for PT601-V11 Phase E identity, scene and API work.

This validator deliberately records safe no-change decisions for compatibility
and dependency edges when the source still has direct symbol use. It does not
pretend that a source scan is an independent consumer or runtime test.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V11_PHASE_E] {message}", file=sys.stderr)
    return 1


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def main() -> int:
    try:
        tabbar = read("PooToolsSource/Base/PTTabBarView.swift")
        layout = read("PooToolsSource/PToolsConstraintLayout/PTLayoutEngine.swift")
        form = read("PooToolsSource/PToolsForm/PTForm.swift")
        resolver = read("PooToolsSource/PToolsUIFoundation/PTUIKitSceneResolver.swift")
        screen = read("PooToolsSource/Category/UIScreen+PTEX.swift")
        scale = read("PooToolsSource/Category/AutoScale+PTEX.swift")
        macros = read("PooToolsSource/Core/PTMarcos_swift.swift")
        instruments = read("PooToolsSource/PToolsDebugRuntime/PTInstruments.swift")
        inspector_runtime = read("PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift")
        search = read("PooToolsSource/Search/PTSearchViewController.swift")
        chat = read("PooToolsSource/MessageKit/PTChatView.swift")
        message_model = read("PooToolsSource/MessageKit/PTChatListModel.swift")
        message_store = read("PooToolsSource/MessageKit/PTChatMessageStore.swift")
        resource = read("PooToolsSource/MessageKit/PTChatResourceBroker.swift")
        media = read("PooToolsSource/MessageKit/PTChatMediaCell.swift")
        file_cell = read("PooToolsSource/MessageKit/PTChatFileCell.swift")
        growing = read("PooToolsSource/Input/PTGrowingText.swift")
        picker = read("PooToolsSource/Picker/PTBasePickerView.swift")
        compatibility_filter = read("PooToolsSource/FilterCamera/PTFilterCameraCompatibility.swift")
        compatibility_router = read("PooToolsSource/Router/PTRouterLegacyCompatibility.swift")
        compatibility_codable = read("PooToolsSource/PToolsCore/PTCoreCodable.swift")
        package = read("Package.swift")
        dependency_audit = json.loads(read("Data/pt601-v11-phase-e-dependency-audit.json"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(str(error))

    if "Dictionary(uniqueKeysWithValues:" in tabbar:
        return fail("TabBar still builds a lookup table with an unchecked unique-key initializer")
    for needle in ("validatedDynamicIndices", "result.updateValue(index, forKey: id)", "projection disabled"):
        if needle not in tabbar:
            return fail(f"TabBar identity contract missing {needle}")
    if "Set(ids).count == ids.count" in tabbar:
        return fail("TabBar still relies on a silent Set-only uniqueness guard")

    for value, needles in (
        (layout, ("Set(resolved.map(\\.draftID)).count", "resolvedByID.updateValue(entry, forKey: entry.draftID")),
        (form, ("sectionIDs.insert(section.id).inserted", "membership.updateValue(Set(section.fieldIDs), forKey: section.id")),
    ):
        if any(needle not in value for needle in needles):
            return fail(f"validated unique-key boundary missing one of {needles!r}")

    for value, needles in (
        (resolver, ("connectedWindowScenes", "displayScale(for view", "UIScreen.main.scale")),
        (screen, ("display metadata only", "size(for window")),
        (scale, ("autoWidth(in window", "autoHeight(in window", "autoWidth(in view", "cold-start compatibility fallback")),
        (macros, ("PTSceneContext.activeWindow()", "at read time")),
        (instruments, ("scene-owned measurement", "maximumFramesPerSecond ?? 0")),
        (inspector_runtime, ("guard let screen = view.window?.screen else { return nil }",)),
    ):
        if any(needle not in value for needle in needles):
            return fail(f"scene/fallback contract missing one of {needles!r}")

    if "view.window?.screen.scale ?? UIScreen.main.scale" in inspector_runtime:
        return fail("Inspector preview still falls back to another scene's screen scale")

    for needle in ("resultIdentifier(for item", "resultContentHash(for item", "diffHash: resultContentHash(for: item)"):
        if needle not in search:
            return fail(f"Search stable identity contract missing {needle}")
    if 'diffId: "PTSearch.result.\\(index)"' in search:
        return fail("Search result rows still use index identity")
    for needle in ("currentSnapshot == snapshot", "taskCoordinator.cancel", "pagination.reset"):
        if needle not in search:
            return fail(f"Search stale-request fence missing {needle}")

    for value, needles in (
        (chat, ("paginationSeenTokens", "applyReadReceipts", "keyboardNotificationAffectsChatWindow", "didMoveToWindow")),
        (message_model, ("applyReadReceipt", "new < old", "supportsReadReceipt")),
        (message_store, ("localMatches", "externalMatches", "identityDiagnostics")),
        (resource, ("maximumActive", "cancel(_ token", "budget")),
        (media, ("loadGeneration", "downloadGeneration", "thumbnailBroker.cancel")),
        (file_cell, ("fileInfoGeneration", "broker.cancel", "Task.detached")),
    ):
        if any(needle not in value for needle in needles):
            return fail(f"MessageKit transaction/resource contract missing one of {needles!r}")

    for value, needles in (
        (growing, ("lastMeasuredWidth", "registerForTraitChanges", "effectiveMinHeight")),
        (picker, ("treePickerTextOverflowPolicy", "textKey", "layoutDirection", "showFullName")),
    ):
        if any(needle not in value for needle in needles):
            return fail(f"input/localization contract missing one of {needles!r}")
    if "traitCollectionDidChange(" in growing:
        return fail("PTGrowingText still uses the deprecated traitCollectionDidChange override")

    if "@_exported import PooToolsHarbethKit" not in compatibility_filter:
        return fail("FilterCamera compatibility bridge changed unexpectedly")
    for needle in ("public extension PTRouter", "service", "routeJump"):
        if needle not in compatibility_router:
            return fail(f"Router compatibility bridge missing {needle}")
    for needle in ("PTCoreJSONValue", "typealias PTJSONValue", "!POOTOOLS_MODEL_CORE"):
        if needle not in compatibility_codable:
            return fail(f"Codable compatibility alias contract missing {needle}")

    if "KakaJSON" in package or "SmartCodable" in package:
        return fail("legacy model codec re-entered Package.swift")
    for target in ("PooToolsSearch", "PooToolsMessageKit", "PooToolsPhotoPicker", "PooToolsScrollBanner"):
        if f'name: "{target}"' not in package:
            return fail(f"dependency audit target missing {target}")
    if dependency_audit.get("safeRemovals") != 0 or dependency_audit.get("result") != "NO_CHANGE_VERIFIED_STATIC":
        return fail("dependency audit is not a safe no-change result")
    for row in dependency_audit.get("rows", []):
        if row.get("disposition") != "RETAIN" or row.get("safeRemoval") is not False:
            return fail("dependency audit contains an unproved removal")

    if "withUnsafeContinuation" in "\n".join(
        path.read_text(encoding="utf-8")
        for path in (ROOT / "PooToolsSource").rglob("*.swift")
    ):
        return fail("unsafe continuation re-entered the source tree")
    active_source = "\n".join(
        "\n".join(line for line in path.read_text(encoding="utf-8").splitlines()
                 if not line.lstrip().startswith("//"))
        for path in (ROOT / "PooToolsSource").rglob("*.swift")
    )
    if re.search(r"@available\([^\n]*deprecated", active_source, re.IGNORECASE):
        return fail("new active deprecated API marker found in source")

    print("PASS [PT601_V11_PHASE_E] unique-keys=validated scene-fallback=owner-window search-identity=stable messagekit=transactional input=scene-dynamic-type-rtl compatibility=classified dependencies=no-safe-removal async=audited")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
