# PT6 P1 Debug / Release policy

This policy closes the P1 debug boundary without changing the existing `PooToolsAll` compatibility aggregate.

## Source of truth

- `PooToolsAll` is an explicit development aggregate. It includes `PooToolsDEBUG`, `PooToolsDEBUGTrackingEyes`, and `PooToolsLaunchTimeProfiler` for hosts that intentionally choose the all-in-one development product.
- Production hosts should import leaf products and must not use `PooToolsAll` as their Release dependency.
- The debug products remain independently addressable so a host can opt into Inspector, Console, Metrics, Network capture, or Studio bridge separately.

## CocoaPods

`FLEX`, `InAppViewDebugger`, and `LookinServer` are declared with `:configurations => ['Debug']` in `Podfile`. They therefore do not participate in Release or Archive link phases. `Podfile.lock` may still retain their resolved versions; resolution metadata is not a production linkage claim.

## Runtime privacy

Debug exporters redact URL queries, credentials, authorization headers, cookies, tokens, passwords, secrets, and request/response body previews by default. Raw export is an explicit debug-only call and is not part of the production observability path.

## Acceptance

The P1 static gate checks all of the following:

1. interactive CocoaPods are Debug-only;
2. PooToolsAll's debug membership is explicit and documented;
3. the DebugNetwork privacy policy retains redaction at the export boundary;
4. no production source target imports FLEX, InAppViewDebugger, or LookinServer.

Device and Archive validation remain pending the host's real Xcode run.
