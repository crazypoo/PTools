import XCTest
@testable import PooToolsDEBUG

final class PTInstrumentLatestSampleTests: XCTestCase {
    func testLastSampleSurvivesRingWrapWithoutFullTimeline() async {
        let metadata = PTInstrumentSessionMetadata(
            bundleIdentifier: "tests", appVersion: "1",
            operatingSystem: "iOS", deviceModel: "Simulator", screenRefreshRate: 60)
        let policy = PTInstrumentSamplingPolicy(maxSampleCount: 8)
        let session = PTInstrumentSession(selectedInstruments: [.fps],
                                          metadata: metadata, policy: policy)
        for index in 0..<1_000 {
            await session.recordSample(PTInstrumentSample(kind: .fps, value: Double(index), unit: "fps"))
        }
        let latest = await session.latestSamples(for: [.fps, .cpu])
        XCTAssertEqual(latest[.fps]?.value, 999)
        XCTAssertNil(latest[.cpu])
    }

    func testLatestReadDoesNotStopOrModifyRecording() async {
        let metadata = PTInstrumentSessionMetadata(
            bundleIdentifier: "tests", appVersion: "1",
            operatingSystem: "iOS", deviceModel: "Simulator", screenRefreshRate: 60)
        let session = PTInstrumentSession(selectedInstruments: [.memory], metadata: metadata)
        await session.recordSample(PTInstrumentSample(kind: .memory, value: 32, unit: "MB"))
        let first = await session.latestSamples(for: [.memory])
        let second = await session.latestSamples(for: [.memory])
        XCTAssertEqual(first[.memory], second[.memory])
        let state = await session.currentState()
        XCTAssertEqual(state, .recording)
    }

    func testSessionAddsMonotonicIdentityAndPersistsSamplingPolicy() async {
        let metadata = PTInstrumentSessionMetadata(
            bundleIdentifier: "tests", appVersion: "1",
            operatingSystem: "iOS", deviceModel: "Simulator", screenRefreshRate: 60)
        let policy = PTInstrumentSamplingPolicy(cpuMemoryInterval: .infinity,
                                                maxSampleCount: 4,
                                                maxTraceSizeBytes: 10 * 1024 * 1024)
        let session = PTInstrumentSession(selectedInstruments: [.cpu],
                                          metadata: metadata,
                                          policy: policy)
        await session.recordSample(PTInstrumentSample(kind: .cpu, value: 12, unit: "%"))
        let snapshot = await session.snapshot()
        let sample = snapshot.timeline.samples().first
        XCTAssertEqual(sample?.sessionID, snapshot.id)
        XCTAssertNotNil(sample?.monotonicNanoseconds)
        XCTAssertEqual(snapshot.samplingPolicy, policy)
        XCTAssertEqual(snapshot.summary["samplingProfileCode"], 1)
    }

    func testSamplingPolicyDecodeAndNanosecondsKeepSubsecondSemantics() throws {
        let payload = Data(#"""
            {
            "cpuMemoryInterval": -10,
            "fpsSampleInterval": 0,
            "mainThreadStallInterval": 0.25,
            "mainThreadStallThreshold": -1,
            "maxEventCount": -1,
            "maxSampleCount": 999999999,
            "maxSessionDuration": 0,
            "maxTraceSizeBytes": 1,
            "captureNetworkBodies": true,
            "logRetention": 0
        }
        """#.utf8)
        let policy = try JSONDecoder().decode(PTInstrumentSamplingPolicy.self, from: payload)
        XCTAssertEqual(policy.cpuMemoryInterval, 0.1)
        XCTAssertEqual(policy.fpsSampleInterval, 0.05)
        XCTAssertEqual(policy.mainThreadStallInterval, 0.25)
        XCTAssertEqual(policy.maxEventCount, 1)
        XCTAssertEqual(policy.maxSampleCount, 100_000)
        XCTAssertEqual(policy.maxSessionDuration, 1)
        XCTAssertEqual(policy.maxTraceSizeBytes, 1_024)
        XCTAssertEqual(PTInstrumentSamplingPolicy.nanoseconds(for: 0.25), 250_000_000)
    }

    func testTraceTokenRecordsMonotonicSpanAndOnlyOnce() async {
        let metadata = PTInstrumentSessionMetadata(
            bundleIdentifier: "tests", appVersion: "1",
            operatingSystem: "iOS", deviceModel: "Simulator", screenRefreshRate: 60)
        let session = PTInstrumentSession(selectedInstruments: [.custom], metadata: metadata)
        let token = PTTrace.begin("unit-span", session: session)
        token.end()
        token.end()
        try? await Task.sleep(nanoseconds: 10_000_000)
        let events = await session.timeline().events(kinds: [.custom])
        XCTAssertEqual(events.count, 1)
        XCTAssertNotNil(events.first?.monotonicNanoseconds)
        let snapshot = await session.snapshot()
        XCTAssertEqual(events.first?.sessionID, snapshot.id)
    }

    @MainActor
    func testStudioOwnedRecorderStopsButLocalTakeoverSurvivesDisconnect() async {
        let studioOnly = PTInstrumentRecorder()
        studioOnly.startStudioSamplerIfNeeded()
        XCTAssertTrue(studioOnly.isRecording)
        await studioOnly.releaseStudioSamplerIfOwned()
        XCTAssertFalse(studioOnly.isRecording)

        let sharedWithLocalUI = PTInstrumentRecorder()
        sharedWithLocalUI.startStudioSamplerIfNeeded()
        let localSession = sharedWithLocalUI.start(instruments: [.fps])
        await sharedWithLocalUI.releaseStudioSamplerIfOwned()
        XCTAssertTrue(sharedWithLocalUI.isRecording)
        XCTAssertTrue(sharedWithLocalUI.session === localSession)
        _ = await sharedWithLocalUI.stop()
    }

    @MainActor
    func testRecorderOwnerLeasesAreStableAndOnlyLastReleaseStopsSession() async {
        let recorder = PTInstrumentRecorder()
        let first = recorder.acquire(owner: "scene-a", instruments: [.cpu])
        let repeated = recorder.acquire(owner: "scene-a", instruments: [.cpu])
        let second = recorder.acquire(owner: "scene-b", instruments: [.cpu])
        XCTAssertNotNil(first)
        XCTAssertEqual(first?.id, repeated?.id)
        XCTAssertEqual(first?.sessionID, second?.sessionID)

        if let first {
            let releasedFirst = await recorder.release(first)
            XCTAssertTrue(releasedFirst)
            XCTAssertTrue(recorder.isRecording)
            let releasedStale = await recorder.release(first)
            XCTAssertFalse(releasedStale)
        }
        if let second {
            let releasedSecond = await recorder.release(second)
            XCTAssertTrue(releasedSecond)
        }
        XCTAssertFalse(recorder.isRecording)
    }
}
