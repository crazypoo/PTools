# PTools Bluetooth and phone device motion — integration and verification

Development baseline: 5.69.0 (no new release tag). This patch is a generic framework implementation, not a NeonOcean protocol implementation. Keep the existing legacy entry points and the old PTMotion class.

## Module entry points

| Feature | SwiftPM product / import | CocoaPods subspec / import |
|---|---|---|
| BLE | PToolsBluetooth / PToolsBluetooth | PooTools/Bluetooth / PooTools |
| Lightweight phone motion | PooToolsMotion / PooToolsMotion | PooTools/Motion / PooTools |

The motion session owns only a CMMotionManager. The existing Motion product still depends on Core and MotionPermission for its legacy APIs; this patch does not claim a dependency-free package. Set the host's Bluetooth usage description (NSBluetoothAlwaysUsageDescription), and review applicable motion usage descriptions for the host. Foreground-first; do not opt into Bluetooth background modes or state restoration without host lifecycle configuration and testing.

## BLE usage

```swift
import PToolsBluetooth

let central = PTBluetoothCentral()
try await central.waitUntilPoweredOn(timeout: 10)
let results = await central.scanResults(policy: .init(serviceUUIDs: [serviceUUID], timeout: 8))
for try await peripheral in results {
    // Display results, then select explicitly; stop scanning before connection.
}
await central.stopScan()
let link = try await central.connect(to: selectedPeripheral)
let capabilities = try await link.characteristics()
let maxWrite = try await link.maximumWriteValueLength(withResponse: true)
let status = try await link.subscribe(service: serviceUUID, characteristic: statusUUID)
let reader = Task {
    for try await bytes in status.values {
        // Match application-level ACK/request ID in the host protocol layer.
    }
}
try await link.write(command, service: serviceUUID, characteristic: controlUUID)
reader.cancel()
await status.cancel()
await link.disconnect()
```

The snippet assumes UUIDs, selection and command are defined by the host. Use systemStates() for authorization/radio state, states()/currentInfo() for link state, and connect(identifier:) to reattach a known CoreBluetooth UUID (not a MAC address). Restoration identifiers and restored peripheral snapshots are supported; the host must explicitly reconnect/discover and subscribe. Reconnect policy is for initial connect attempts, not automatic replay of application commands. Existing scan() and notifications() remain source-compatible, but scan() cannot report errors and notifications() alone does not establish a subscription-ready barrier.

- Only one pending request per operation/characteristic key; competing callers receive an operationFailed error. Serialize protocol operations in the host. A timeout or cancellation of an ambiguous in-flight GATT operation invalidates the link and fences reconnect until the terminal delegate event or radio reset. No stale handle may write to a newer connection.
- Subscribe is confirmed through didUpdateNotificationStateFor. Explicit cancel waits for cleanup; if cleanup fails the link is invalidated. CoreBluetooth uses the same value callback for notification and read: do not read the same characteristic while subscribed. Cancel the subscription before a fallback read.
- Maximum write size uses the negotiated CoreBluetooth limit. Oversize writes fail, never silently fragment. Without-response writes await the peripheral credit callback when necessary; completion means enqueue, not application ACK. Host owns chunking and retries.
- Notification buffering is bounded; overflow fails the link instead of silently dropping protocol ACKs. The legacy relay also reports its own overflow. Scan buffering retains recent discovery snapshots. Explicitly cancel readers and stop scans when leaving a screen.
- Link encryption, pairing/trust and permissions are OS/peripheral responsibilities. No automatic pairing bypass, BLE MAC access, application ACK, frame codec or OTA policy is provided by this generic library.

## Phone-only motion

```swift
import PooToolsMotion

@MainActor
func startFeedingMotion(session: PTDeviceMotionSession) throws -> Task<Void, Never> {
    let samples = try session.start(configuration: .init(sampleRate: 60))
    return Task {
        do {
            for try await sample in samples {
                // sample.gravity, userAcceleration, rotationRate, relativeAttitude
                // Feed a host-owned physics engine; use sample.timestamp for dt.
            }
        } catch {
            // Show unavailable/stalled sensor state.
        }
    }
}
```

Retain the session and task, call calibrateZeroPoint() when the user selects a neutral pose, and stop() plus task.cancel() on screen exit or scene deactivation. Default sampling is 60 Hz, configurable from 1 to 120 Hz; actual cadence is hardware dependent. BufferingNewest(1) intentionally discards stale pose values. Quaternion-relative calibration avoids Euler wrap; Euler degrees are presentation-only near singularities. Raw gravity/user acceleration are in g; angular rate in radians/second. Background stop is enabled by default; app lifecycle should additionally stop before suspension. No pedometer, altimeter, AirPods, or activity monitoring starts. The old PTMotion behavior is unchanged. No feeding physics or gesture-to-particle conversion belongs in this module.

## Closure matrix (source implemented, not device acceptance)

| ID | Source / regression | Acceptance remaining |
|---|---|---|
| PT-BLE-001 | state stream and power readiness wait | first launch, denied permission, radio off/on |
| PT-BLE-002 | tokenized scan timeout/stop/cancellation | rapid stop/restart and replacement on phone |
| PT-BLE-003 | negotiated write length and bound check | minimum and larger negotiated payload |
| PT-BLE-004 | credit wait, bounded write and cancellation | sustained 10–20 Hz writes, saturation |
| PT-BLE-005 | confirmed subscribe and cancel | delayed notification enable, rejection, immediate ACK |
| PT-BLE-006 | state stream, disconnect drains requests/subscriptions | disconnect during read/write/subscribe |
| PT-BLE-007 | per-operation key reservation | simultaneous duplicate operations and independent operations |
| PT-BLE-008 | tokenized timeout, cancellation and generation fence | late callbacks, reconnect and old handle rejection |
| PT-BLE-009 | service/characteristic snapshot | feature discovery, missing service, service invalidation |
| PT-BLE-010 | restored ID/reattach, host-facing APIs | app relaunch, OS restoration, two real peripherals |
| PT-MOTION-001 | independent phone-only manager | no activity/altimeter/headphone startup |
| PT-MOTION-002 | 1–120 Hz validated configuration | measure 30/60 Hz cadence |
| PT-MOTION-003 | typed vector and quaternion samples | orientation axes, units, monotonic samples |
| PT-MOTION-004 | relative quaternion calibration | neutral pose, rotate through 180 degrees |
| PT-MOTION-005 | bounded latest-sample stream | slow consumer and rapid cancellation |
| PT-MOTION-006 | tokenized start/stop, background stop, no-sample timeout | repeat start/stop, background/foreground, sensor unavailable |

New XCTest targets: PToolsBluetoothTests (registry collision, stale timeout token, independent requests, UUID and state contract); PooToolsMotionTests (quaternion calibration, Euler wrap, sample rate and idempotent stop). These deterministic tests do not emulate CoreBluetooth delegate timing or physical sensors. Run both on the iOS test host, then build the external SwiftPM consumer in Debug and Release and CocoaPods Example. Record actual device, OS, Pi/peripheral, negotiated maximum writes, timings and logs. No macOS Xcode or physical device was available during implementation, so do not mark this matrix passed from source inspection.

The motion test target requires UIKit/iOS (do not use an unfiltered macOS swift test as proof). Bluetooth pure registry tests can also run in an isolated Swift package. Run the existing consumer-product and symbol ownership audit scripts after resolving packages. Treat all physical acceptance rows as pending until recorded.

### Authoring-time verification

An isolated Swift 6.2.1 Linux probe using the copied registry and quaternion arithmetic passed duplicate-request and stale-token checks, normalization, neutral calibration, 179°/-179° wrap and 90° roll. A separate Swift 6 typecheck of the motion stream/task/deinit pattern passed. These are narrow probes, not execution of the repository XCTest targets or a CoreBluetooth/CoreMotion build. iOS simulator/device, full SPM host and CocoaPods verification remain pending.
