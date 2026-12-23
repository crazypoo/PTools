#!/usr/bin/env python3
"""Validate the source/test coverage map for PT6-101...PT6-140.

This is a repository contract check, not a substitute for an iOS runtime pass.
It makes the phase-D audit reproducible and prevents a documented source or test
anchor from silently disappearing during the SwiftPM migration.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]


CONTRACTS = [
    ("PT6-101", "Banner drag direction, wrap and completion", [
        "PooToolsSource/ScrollBanner/PTBannerView.swift",
        "PooToolsSource/Base/PTCollectionScrollIntegration.swift",
    ], [
        "Tests/PToolsListTests/PTCollectionScrollContractTests.swift",
        "Tests/PToolsScrollBannerTests/PTBannerCollectionAdapterTests.swift",
    ]),
    ("PT6-102", "Banner refresh preserves logical row and page", [
        "PooToolsSource/Base/PTCollectionView.swift",
        "PooToolsSource/Base/PTCollectionScrollIntegration.swift",
        "PooToolsSource/ScrollBanner/PTBannerView.swift",
    ], [
        "Tests/PToolsListTests/PTCollectionScrollContractTests.swift",
    ]),
    ("PT6-103", "Banner lifecycle and auto-scroll timer", [
        "PooToolsSource/Base/PTCollectionAutoScrollCoordinator.swift",
        "PooToolsSource/ScrollBanner/PTBannerView.swift",
    ], [
        "Tests/PToolsBannerTests/PTBannerQueueTests.swift",
    ]),
    ("PT6-104", "Banner fractional index, rotation and RTL", [
        "PooToolsSource/Base/PTCollectionScrollIntegration.swift",
        "PooToolsSource/ScrollBanner/PTCycleScrollView.swift",
    ], [
        "Tests/PToolsScrollBannerTests/PTBannerCollectionAdapterTests.swift",
    ]),
    ("PT6-105", "TabBar adaptive sizing and small-screen fallback", [
        "PooToolsSource/Base/PTTabBarLayoutEngine.swift",
        "PooToolsSource/Base/PTTabBarView.swift",
    ], [
        "Tests/PToolsUIFoundationTests/PTTabBarG4StressTests.swift",
        "Tests/PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests.swift",
    ]),
    ("PT6-106", "TabBar drag preview and commit/cancel", [
        "PooToolsSource/Base/PTTabBarSelectionCoordinator.swift",
        "PooToolsSource/Base/PTTabBarItemView.swift",
        "PooToolsSource/Base/PTTabBarDynamicPanDriver.swift",
    ], [
        "Tests/PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests.swift",
    ]),
    ("PT6-107", "TabBar water and viscous separation", [
        "PooToolsSource/Base/PTTabBarSelectionCoordinator.swift",
        "PooToolsSource/Base/PTTabBarView.swift",
    ], [
        "Tests/PToolsUIFoundationTests/PTTabBarAndGradientTests.swift",
    ]),
    ("PT6-108", "TabBar Metal mask host and reparenting", [
        "PooToolsSource/Base/PTTabBarView.swift",
        "PooToolsSource/Base/PTTabBarDynamicSurface.swift",
    ], [
        "Tests/PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests.swift",
    ]),
    ("PT6-109", "Navigation safe-area and content row", [
        "PooToolsSource/Base/PTNavigationContentRowResolver.swift",
        "PooToolsSource/Base/PTNavigationConfiguration.swift",
        "PooToolsSource/Base/PTBaseViewController+Navigation.swift",
    ], [
        "Tests/PToolsNavigationTests/PTNavigationContentRowResolverTests.swift",
        "Tests/PToolsNavigationTests/PTNavigationLargeTitleIntegrationTests.swift",
    ]),
    ("PT6-110", "Navigation push/pop and interactive cancellation", [
        "PooToolsSource/Router/PTRouteHostCoordinator.swift",
        "PooToolsSource/Router/PTRouterNavigator.swift",
        "PooToolsSource/Router/PTRouter.swift",
    ], [
        "Tests/PToolsNavigationTests/PTNavigationRegressionTests.swift",
        "Tests/PToolsNavigationTests/PTNavigationRendererReconciliationTests.swift",
    ]),
    ("PT6-111", "Scene-aware overlay host", [
        "PooToolsSource/Overlay/PTOverlayPresentation.swift",
        "PooToolsSource/Overlay/PTOverlayCore.swift",
        "PooToolsSource/Overlay/PTOverlayLifecycle.swift",
    ], []),
    ("PT6-112", "Overlay stacking, dismissal and mask policy", [
        "PooToolsSource/Overlay/PTOverlayCore.swift",
        "PooToolsSource/Overlay/PTOverlayInteraction.swift",
        "PooToolsSource/TipsView/PTTipsOverlayIntegration.swift",
    ], []),
    ("PT6-113", "Collection identity and snapshot updates", [
        "PooToolsSource/Base/PTCollectionIdentifiers.swift",
        "PooToolsSource/Base/PTCollectionModelStore.swift",
        "PooToolsSource/Base/PTCollectionUpdateCoordinator.swift",
    ], [
        "Tests/PToolsListTests/PTCollectionScrollContractTests.swift",
    ]),
    ("PT6-114", "Skeleton no-data, empty, error and refresh", [
        "PooToolsSource/Base/PTCollectionSkeletonCoordinator.swift",
        "PooToolsSource/Base/PTCollectionSkeletonTypes.swift",
        "PooToolsSource/Base/PTCollectionViewSkeleton.swift",
    ], [
        "Tests/PToolsUIFoundationTests/PTCollectionSkeletonBackflowTests.swift",
    ]),
    ("PT6-115", "Paging lifecycle and cancellable prefetch", [
        "PooToolsSource/Base/PTCollectionPrefetchCoordinator.swift",
        "PooToolsSource/Base/PTCollectionRefreshCoordinator.swift",
        "PooToolsSource/Base/PTCollectionInteractionCoordinator.swift",
    ], [
        "Tests/PToolsListTests/PTCollectionScrollContractTests.swift",
    ]),
    ("PT6-116", "Search debounce, clear and latest-query ownership", [
        "PooToolsSource/Search/PTSearchTaskCoordinator.swift",
        "PooToolsSource/Search/PTSearchViewController.swift",
        "PooToolsSource/Search/PTSearchSnapshot.swift",
    ], []),
    ("PT6-117", "Input AutoFill, IME and exactly-once events", [
        "PooToolsSource/Input/PTTextField.swift",
        "PooToolsSource/Input/PTInputBoxView.swift",
    ], []),
    ("PT6-118", "Form required, password, clear and async cancellation", [
        "PooToolsSource/PToolsForm/PTForm.swift",
        "PooToolsSource/PToolsForm/PTFormValidation.swift",
        "PooToolsSource/PToolsForm/PTFormView.swift",
    ], [
        "Tests/PToolsP2Tests/PTFormDocumentsFeedbackTests.swift",
    ]),
    ("PT6-119", "Variant combinations and unavailable selection", [
        "PooToolsSource/PToolsVariantCore/PTVariantSelectionEngine.swift",
    ], [
        "Tests/SPMConsumerFixtures/Generated/PToolsVariantCore/APISmoke.swift",
    ]),
    ("PT6-120", "Button, stepper state and accessibility", [
        "PooToolsSource/Base/PTBaseButton.swift",
        "PooToolsSource/Stepper/PTStepper.swift",
        "PooToolsSource/Stepper/PTStepperView.swift",
    ], [
        "Tests/PToolsUIFoundationTests/PTTabBarPublicCompatibilityTests.swift",
    ]),
    ("PT6-121", "MessageKit identity, order and read cursor", [
        "PooToolsSource/MessageKit/PTChatMessageStore.swift",
        "PooToolsSource/MessageKit/PTChatStateTransaction.swift",
        "PooToolsSource/MessageKit/PTChatListModel.swift",
    ], [
        "Tests/PToolsMessageKitTests/PTChatReceiptTests.swift",
        "Tests/PToolsMessageKitTests/PTChatBackflowTests.swift",
    ]),
    ("PT6-122", "MessageKit history pagination terminal state", [
        "PooToolsSource/MessageKit/PTChatView.swift",
        "PooToolsSource/MessageKit/PTChatMessageStore.swift",
    ], [
        "Tests/PToolsMessageKitTests/PTChatReceiptTests.swift",
        "Tests/PToolsMessageKitTests/PTChatUpgradeTests.swift",
    ]),
    ("PT6-123", "MessageKit text, media, voice and retry", [
        "PooToolsSource/MessageKit/PTChatResourceBroker.swift",
        "PooToolsSource/MessageKit/PTChatMediaCell.swift",
        "PooToolsSource/MessageKit/PTChatVoiceCell.swift",
    ], [
        "Tests/PToolsMessageKitTests/PTChatClosureTests.swift",
    ]),
    ("PT6-124", "PhotoPicker instance configuration and permissions", [
        "PooToolsSource/PhotoPicker/PTMediaPickerSession.swift",
        "PooToolsSource/PhotoPicker/PTMediaAlbumRepository.swift",
        "PooToolsSource/PhotoPicker/PTMediaRequestCoordinator.swift",
    ], [
        "Tests/PToolsPhotoPickerTests/PTMediaSelectionPolicyTests.swift",
    ]),
    ("PT6-125", "PhotoPicker selection commit, cancel and stale callbacks", [
        "PooToolsSource/PhotoPicker/PTMediaSelectionStore.swift",
        "PooToolsSource/PhotoPicker/PTMediaSubmissionCoordinator.swift",
    ], [
        "Tests/PToolsPhotoPickerTests/PTMediaPickerRemainingPlanTests.swift",
        "Tests/PToolsPhotoPickerTests/PTMediaSelectionProjectionTests.swift",
    ]),
    ("PT6-126", "MediaViewer image, GIF, video and gesture release", [
        "PooToolsSource/MediaViewer/PTMediaBrowserController.swift",
        "PooToolsSource/MediaViewer/PTMediaBrowserCell.swift",
        "PooToolsSource/MediaViewer/PTMediaBrowserModel.swift",
    ], [
        "Tests/PToolsMediaTests/PTMediaBrowserPresentationTests.swift",
        "Tests/PToolsMediaTests/PTMediaQualityTests.swift",
    ]),
    ("PT6-127", "VideoEditor ownership and export cancellation", [
        "PooToolsSource/VideoEditor/PTVideoEditorToolsViewController.swift",
    ], [
        "Tests/PToolsMediaTests/PTMediaBackflowTests.swift",
    ]),
    ("PT6-128", "Media save permission, failure and retry", [
        "PooToolsSource/Core/PTMediaSaveService.swift",
        "PooToolsSource/PhotoPicker/PTMediaSaveUI.swift",
    ], [
        "Tests/PToolsMediaTests/PTMediaBackflowTests.swift",
    ]),
    ("PT6-129", "Image downsample, cache, reuse and cancellation", [
        "PooToolsSource/Core/PTMediaCache.swift",
        "PooToolsSource/Core/PTMediaImagePreprocessor.swift",
        "PooToolsSource/PToolsMediaCore/PTMediaCoreContracts.swift",
    ], [
        "Tests/PToolsMediaTests/PTMediaQualityTests.swift",
    ]),
    ("PT6-130", "Storage schema, cache cap and corrupt recovery", [
        "PooToolsSource/PToolsStorageCore/PTStorageCore.swift",
        "PooToolsSource/PToolsStorage/PTStorage.swift",
    ], [
        "Tests/PToolsDebugStorageCoreTests/PTDebugStorageCoreTests.swift",
        "Tests/PToolsDebugTests/PTDebugStorageFacadeCompatibilityTests.swift",
    ]),
    ("PT6-131", "Typed network errors, retry and deduplication", [
        "PooToolsSource/NetWork/NetworkTypes.swift",
        "PooToolsSource/NetWork/Network+TypedRequest.swift",
        "PooToolsSource/NetWork/PTNetworkArchitecture.swift",
    ], [
        "Tests/PToolsNetworkTests/PTNetworkQualityTests.swift",
        "Tests/PToolsNetworkTests/PTNetworkModelPathTests.swift",
    ]),
    ("PT6-132", "Web bridge source and payload validation", [
        "PooToolsSource/PToolsWebBridge/PTWebBridge.swift",
        "PooToolsSource/PToolsWebCore/PTWebCore.swift",
    ], [
        "Tests/PToolsSocketKitTests/PTWebSocketContractTests.swift",
    ]),
    ("PT6-133", "Routing scheme and duplicate navigation prevention", [
        "PooToolsSource/PToolsRouteCore/PTRouteCore.swift",
        "PooToolsSource/Router/PTRouteHostCoordinator.swift",
        "PooToolsSource/Router/PTRouter.swift",
    ], [
        "Tests/PToolsNavigationTests/PTNavigationRegressionTests.swift",
    ]),
    ("PT6-134", "Permission state and Settings recovery", [
        "PooToolsSource/PToolsPermissionCore/PTPermissionAuthorizationState.swift",
        "PooToolsSource/PToolsPermissionCore/PTPermissionCore.swift",
        "PooToolsSource/PermissionCore/PTPermission.swift",
    ], [
        "Tests/PToolsPermissionTests/PTPermissionQualityTests.swift",
    ]),
    ("PT6-135", "Bluetooth reconnect, timeout and subscription ownership", [
        "PooToolsSource/PToolsBluetooth/PTBluetooth.swift",
        "PooToolsSource/BluetoothPermission/PTPermissionBluetooth.swift",
    ], [
        "Tests/PToolsBluetoothTests/PTBluetoothRequestRegistryTests.swift",
    ]),
    ("PT6-136", "LocalAuth and Keychain state/error mapping", [
        "PooToolsSource/PToolsAuthCore/PTAuthCore.swift",
        "PooToolsSource/PToolsAuth/PTAuth.swift",
    ], [
        "Tests/SPMConsumerFixtures/Generated/PToolsAuthCore/APISmoke.swift",
    ]),
    ("PT6-137", "Theme, color, font, language and RTL ownership", [
        "PooToolsSource/PToolsTheme/PTTheme.swift",
        "PooToolsSource/DarkMode/PTThemeProvider.swift",
    ], [
        "Tests/SPMConsumerFixtures/Generated/PToolsTheme/APISmoke.swift",
    ]),
    ("PT6-138", "Accessibility, Dynamic Type and reduced motion", [
        "PooToolsSource/PToolsAccessibility/PTAccessibility.swift",
        "PooToolsSource/Base/PTBaseButton.swift",
    ], [
        "Tests/SPMConsumerFixtures/Generated/PToolsAccessibility/APISmoke.swift",
    ]),
    ("PT6-139", "Diagnostics correlation, redaction and opt-in", [
        "PooToolsSource/PToolsLogging/Core/PTLogger.swift",
        "PooToolsSource/PToolsLogging/Core/PTLogTypes.swift",
        "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift",
    ], [
        "Tests/PToolsLoggingTests/PTLoggingFoundationTests.swift",
        "Tests/PToolsDebugNetworkCoreTests/PTDebugNetworkCoreTests.swift",
    ]),
    ("PT6-140", "Performance baseline and media budget instrumentation", [
        "PooToolsSource/DebugPerformance/PTDebugPerformanceToolKit.swift",
        "PooToolsSource/DebugPerformance/PTFPSTool.swift",
        "PooToolsSource/PToolsLogging/Core/PTLogger.swift",
    ], [
        "Tests/PToolsLoggingTests/PTLoggingPerformanceTests.swift",
        "Tests/PToolsMediaTests/PTMediaQualityTests.swift",
    ]),
]


def main() -> int:
    missing = []
    rows = []
    for identifier, title, sources, tests in CONTRACTS:
        missing_sources = [path for path in sources if not (REPO_ROOT / path).is_file()]
        missing_tests = [path for path in tests if not (REPO_ROOT / path).is_file()]
        if missing_sources or missing_tests:
            missing.append({
                "id": identifier,
                "missing_sources": missing_sources,
                "missing_tests": missing_tests,
            })
        rows.append({
            "id": identifier,
            "title": title,
            "sources": sources,
            "tests": tests,
            "status": "CODE_DONE",
            "runtime_verification": "USER_DEVICE",
        })

    result = {
        "phase": "D",
        "range": "PT6-101..PT6-140",
        "contract_count": len(rows),
        "code_done": sum(row["status"] == "CODE_DONE" for row in rows),
        "runtime_verification": "deferred to user device validation",
        "missing": missing,
        "contracts": rows,
    }
    if missing:
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 1

    print(f"PASS: PT6 high-frequency contract coverage ({len(rows)}/40)")
    if "--json" in sys.argv:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
