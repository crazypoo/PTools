import XCTest
import PToolsStudioProtocolCore
import PToolsDebugInspectorCore

final class PTDebugInspectorCoreTests: XCTestCase {
    func testFingerprintStableAcrossRepeatedEncodesAndPreviewChanges() {
        let node = PTStudioDiagnosticEntry(id: "node", parentID: "window",
            kind: "UIView", name: "UILabel",
            frame: PTStudioRect(x: 10, y: 20, width: 80, height: 30),
            attributes: ["alpha": "1", "hidden": "false"],
            previewBase64: "aGVsbG8=")
        let withoutPreview = PTStudioDiagnosticEntry(
            id: node.id, parentID: node.parentID, kind: node.kind,
            name: node.name, frame: node.frame, attributes: node.attributes)
        let original = PTStudioDiagnosticSignature.fingerprint(entries: [node])
        XCTAssertNotNil(original)
        XCTAssertEqual(original,
            PTStudioDiagnosticSignature.fingerprint(entries: [node]))
        XCTAssertEqual(original,
            PTStudioDiagnosticSignature.fingerprint(entries: [withoutPreview]))
    }

    func testPropertyChangesInvalidateFingerprint() {
        let before = PTStudioDiagnosticEntry(id: "node", kind: "UIView",
            name: "UIView", attributes: ["alpha": "1.0"])
        let after = PTStudioDiagnosticEntry(id: "node", kind: "UIView",
            name: "UIView", attributes: ["alpha": "0.5"])
        XCTAssertNotEqual(
            PTStudioDiagnosticSignature.fingerprint(entries: [before]),
            PTStudioDiagnosticSignature.fingerprint(entries: [after]))
    }
    func testReadOnlyConstraintMetadataChangesFingerprintWithoutChangingWireShape() throws {
        let id = "view-123"
        let oldEntry = PTStudioDiagnosticEntry(
            id: id, kind: "UIView", name: "UILabel",
            frame: .init(x: 10, y: 20, width: 90, height: 30),
            attributes: ["ownActiveConstraints": "0",
                         "translatesAutoresizingMaskIntoConstraints": "false"])
        var changed = oldEntry
        changed.attributes["ownActiveConstraints"] = "2"
        let before = PTStudioDiagnosticSignature.fingerprint(entries: [oldEntry])
        let after = PTStudioDiagnosticSignature.fingerprint(entries: [changed])
        XCTAssertNotEqual(before, after)
        let data = try JSONEncoder().encode(changed)
        let decoded = try JSONDecoder().decode(PTStudioDiagnosticEntry.self, from: data)
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.attributes["ownActiveConstraints"], "2")
    }

    func testConstraintMetadataChangesFingerprintAndLegacyPayloadsStillDecode() throws {
        let constraint = PTStudioConstraint(
            identifier: "title-width",
            firstItem: "UILabel",
            secondItem: nil,
            axis: "horizontal",
            relation: "equal",
            constant: 120,
            multiplier: 1,
            priority: 750,
            isActive: true)
        let before = PTStudioDiagnosticEntry(id: "node", kind: "UIView", name: "UILabel")
        let after = PTStudioDiagnosticEntry(id: "node", kind: "UIView", name: "UILabel",
                                            constraints: [constraint])
        XCTAssertNotEqual(
            PTStudioDiagnosticSignature.fingerprint(entries: [before]),
            PTStudioDiagnosticSignature.fingerprint(entries: [after]))

        let legacyEntryData = Data(#"{"id":"legacy","kind":"UIView","name":"UIView","attributes":{}}"#.utf8)
        let legacyEntry = try JSONDecoder().decode(PTStudioDiagnosticEntry.self, from: legacyEntryData)
        XCTAssertTrue(legacyEntry.constraints.isEmpty)

        let legacyNodeData = Data(#"{"id":"legacy","kind":"UIView","name":"UIView","attributes":{},"depth":0}"#.utf8)
        let legacyNode = try JSONDecoder().decode(PTDebugInspectorNode.self, from: legacyNodeData)
        XCTAssertTrue(legacyNode.constraints.isEmpty)
    }

    func testPropertyDescriptorsKeepLocalizationAndEditabilityOutOfTheWireShape() {
        let node = PTDebugInspectorNode(
            id: "node",
            kind: "UIView",
            name: "UIView",
            attributes: ["alpha": "0.50", "isHidden": "false", "subviewCount": "3"])
        let descriptors = node.propertyDescriptors
        XCTAssertEqual(descriptors.map(\.key), ["alpha", "isHidden", "subviewCount"])
        XCTAssertEqual(descriptors.first?.localizationKey, "inspector.property.alpha")
        XCTAssertTrue(descriptors.first?.isEditable == true)
        XCTAssertFalse(descriptors.last?.isEditable == true)
    }

    func testCoreSnapshotDiffIgnoresPreviewButTracksMoveAndValueChanges() {
        let first = PTDebugInspectorSnapshot(
            sessionID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            nodes: [
                PTDebugInspectorNode(id: "root", kind: "UIView", name: "UIView"),
                PTDebugInspectorNode(id: "label", parentID: "root", kind: "UIView",
                                     name: "UILabel", attributes: ["alpha": "1"],
                                     previewBase64: "old")
            ])
        let second = PTDebugInspectorSnapshot(
            sessionID: first.sessionID,
            nodes: [
                PTDebugInspectorNode(id: "root", kind: "UIView", name: "UIView"),
                PTDebugInspectorNode(id: "label", parentID: nil, kind: "UIView",
                                     name: "UILabel", attributes: ["alpha": "0.5"],
                                     previewBase64: "new")
            ])

        let diff = PTDebugInspectorSnapshotDiff.between(first, second)
        XCTAssertEqual(diff.insertedIDs, [])
        XCTAssertEqual(diff.removedIDs, [])
        XCTAssertEqual(diff.updatedIDs, ["label"])
        XCTAssertEqual(diff.movedIDs, ["label"])
        XCTAssertEqual(PTDebugInspectorSnapshotSignature.fingerprint(snapshot: first),
                       PTDebugInspectorSnapshotSignature.fingerprint(snapshot: first))
        XCTAssertNotEqual(PTDebugInspectorSnapshotSignature.fingerprint(snapshot: first),
                          PTDebugInspectorSnapshotSignature.fingerprint(snapshot: second))
    }

    func testCoreFilterKeepsAncestorsAndDotMeansAllTree() {
        let snapshot = PTDebugInspectorSnapshot(sessionID: UUID(), nodes: [
            PTDebugInspectorNode(id: "window", kind: "UIView", name: "UIWindow"),
            PTDebugInspectorNode(id: "container", parentID: "window", kind: "UIView", name: "Container"),
            PTDebugInspectorNode(id: "target", parentID: "container", kind: "UIView", name: "CJK 标签")
        ])

        XCTAssertEqual(snapshot.filtered(query: "标签").map(\.id), ["window", "container", "target"])
        XCTAssertEqual(snapshot.filtered(query: ".").map(\.id), ["window", "container", "target"])
        XCTAssertTrue(snapshot.filtered(query: "does-not-exist").isEmpty)
    }

    func testSnapshotValidationRejectsDuplicateOrOrphanGraphWithoutDiffTrap() {
        let duplicate = PTDebugInspectorSnapshot(
            sessionID: UUID(),
            nodes: [
                PTDebugInspectorNode(id: "same", kind: "UIView", name: "A"),
                PTDebugInspectorNode(id: "same", kind: "UIView", name: "B")
            ])
        XCTAssertFalse(duplicate.isValid)
        XCTAssertTrue(duplicate.filtered(query: ".").isEmpty)

        let orphan = PTDebugInspectorSnapshot(
            sessionID: UUID(),
            nodes: [PTDebugInspectorNode(id: "child", parentID: "missing", kind: "UIView", name: "Child")])
        XCTAssertFalse(orphan.isValid)
        let diff = PTDebugInspectorSnapshotDiff.between(duplicate, orphan)
        XCTAssertEqual(diff.insertedIDs, ["child"])
    }

    func testDecodedSnapshotUsesBoundedOptionsAndRejectsInvalidGraph() throws {
        let options = try JSONDecoder().decode(
            PTDebugInspectorSnapshotOptions.self,
            from: Data(#"{"maxNodes":-1,"maxDepth":999,"maxPreviewBytes":9999999,"maxPreviewPixels":999999999}"#.utf8))
        XCTAssertEqual(options.maxNodes, 1)
        XCTAssertEqual(options.maxDepth, 128)
        XCTAssertEqual(options.maxPreviewBytes, 512_000)
        XCTAssertEqual(options.maxPreviewPixels, 16_777_216)
        XCTAssertEqual(options.maxConstraints, 4_000)
        XCTAssertEqual(options.maxTraversalMilliseconds, 50)

        let invalid = Data(#"{"sessionID":"00000000-0000-0000-0000-000000000001","sceneCount":1,"nodes":[{"id":"child","parentID":"missing","kind":"UIView","name":"Child","depth":0}],"wasTruncated":false}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(PTDebugInspectorSnapshot.self, from: invalid))
    }

    func testSnapshotOptionsStayWithinCollectorBudget() {
        let options = PTDebugInspectorSnapshotOptions(maxNodes: 99_999,
                                                       maxDepth: 0,
                                                       maxPreviewCount: 99,
                                                       maxPreviewBytes: 9_999_999,
                                                       maxPreviewPixels: 99_999_999)
        XCTAssertEqual(options.maxNodes, 10_000)
        XCTAssertEqual(options.maxDepth, 1)
        XCTAssertEqual(options.maxPreviewCount, 4)
        XCTAssertEqual(options.maxPreviewBytes, 512_000)
        XCTAssertEqual(options.maxPreviewPixels, 16_777_216)
        XCTAssertEqual(options.maxConstraints, 50_000)
        XCTAssertEqual(options.maxTraversalMilliseconds, 2_000)
    }

    func testSnapshotEnvelopeBindsRevisionAndSceneScope() {
        let snapshot = PTDebugInspectorSnapshot(sessionID: UUID(), sceneCount: 1)
        let envelope = PTDebugInspectorSnapshotEnvelope(
            snapshot: snapshot, revision: 42, sceneIdentifier: "scene-a")
        XCTAssertEqual(envelope.snapshot.sessionID, snapshot.sessionID)
        XCTAssertEqual(envelope.revision, 42)
        XCTAssertEqual(envelope.sceneIdentifier, "scene-a")
    }

    func testSnapshotChunksKeepRevisionScopeAndBoundNodeCount() {
        let sessionID = UUID()
        let snapshot = PTDebugInspectorSnapshot(
            sessionID: sessionID,
            nodes: (0..<5).map { index in
                PTDebugInspectorNode(id: "node-\(index)", kind: "UIView", name: "View")
            },
            wasTruncated: true)

        let chunks = snapshot.chunked(maxNodesPerChunk: 2,
                                      revision: 7,
                                      sceneIdentifier: "scene-a")
        XCTAssertEqual(chunks.count, 3)
        XCTAssertEqual(chunks.map(\.index), [0, 1, 2])
        XCTAssertEqual(chunks.map(\.nodes.count), [2, 2, 1])
        XCTAssertTrue(chunks.allSatisfy {
            $0.sessionID == sessionID && $0.revision == 7 &&
            $0.sceneIdentifier == "scene-a" && $0.wasTruncated
        })
    }

    func testConstraintDiagnosticsAreDescriptiveAndReadOnly() {
        let inactive = PTDebugInspectorConstraintSnapshot(
            identifier: nil, firstItem: "UIView", secondItem: nil,
            axis: .unknown, relation: .equal, constant: 0, multiplier: 0,
            priority: 250, isActive: false,
            canEditConstant: false, canEditPriority: false,
            canEditIdentifier: false)
        XCTAssertEqual(Set(inactive?.diagnosticTags ?? []),
                       Set(["inactive", "lowerPriority", "invalidMultiplier", "ambiguousItem"]))
        XCTAssertFalse(inactive?.canEditConstant == true)
    }

}
