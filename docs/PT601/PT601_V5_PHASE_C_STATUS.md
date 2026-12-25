# PT601-V5 Phase C status

Plan range: `PT601-V5-021..032`  
Implementation status: `CODE_DONE` (12/12)  
Static status: `STATIC_PASS`  
External validation: `PENDING_JAX`

Phase C closes the network, HTTP, realtime and Web boundaries:

- HTTP listener attempts are generation-fenced and cancellation only resolves
  the matching start operation; response framing is owned by the writer with
  validated headers and explicit HEAD/1xx/204/304 handling.
- FilePortal mutations revalidate the root/parent immediately before mutation,
  stage uploads before replacement, and bound directory listing pages by item
  and byte budgets.
- SSE parsing is incremental and bounded before line materialization; EOF uses
  bounded reconnect backoff. WebSocket subscriptions, heartbeat tasks and
  Connectivity monitor callbacks are fenced by current revisions/generations.
- External Web schemes require an explicit allowlist, main-frame navigation and
  a user gesture. WebBridge payload decoding is preflighted and top-level
  document navigation cancels replies from the previous epoch.
- DeepLink reserved query keys, duplicate security keys, non-finite values and
  custom scheme host/port policy fail closed.
- Network request identity uses a true SHA-256 fallback, keeps stream bodies
  opaque/non-replayable, and removes raw identity material from canonical logs.

Deterministic behavior markers and the Phase C fixture validator were added.
Xcode consumer builds, Archive, runtime, real-device compilation, visual
behavior and performance measurements remain Jax-owned validation.
