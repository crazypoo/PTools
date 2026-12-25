# PT601-V5 Phase B status

Plan range: `PT601-V5-008..020`  
Implementation status: `CODE_DONE` (13/13)  
Static status: `STATIC_PASS`  
External validation: `PENDING_JAX`

Phase B closes the durable-owner boundaries for authentication, SQLite,
storage, transfer resume data, App Integrity, configuration and router
services:

- authentication credentials are serialized and unauthorized replay is fenced
  by both token and session identity;
- in-memory SQLite is explicit, isolated per database, and transaction handles
  are closed after the scoped transaction commits or rolls back;
- database lifecycle changes invalidate a transaction before commit, while
  nested transactions fail closed;
- storage migrations block new operations, drain admitted reads/writes, and
  publish per-key revisions in same-key order;
- transfer resume records use owner generations and compare-and-swap cleanup;
  foreground partial files validate `Content-Range`, `If-Range` and ETag before
  append, and destination scope includes a one-way header digest;
- App Integrity key generation has an epoch fence and challenge retention lasts
  through the challenge expiration boundary;
- configuration snapshots and last-known-good values are context-scoped with a
  persisted revision, including a guarded legacy-key migration;
- router service registration invalidates stale cache entries and uses
  reflecting type keys for module-safe identity.

Deterministic behavior tests and negative fixtures were added to the existing
application-infrastructure and platform test targets. The local SwiftPM test
command is currently `BLOCKED_ENV` by the managed sandbox's
`sandbox_apply/ModuleCache` restriction; this is not reported as a source
failure. Xcode consumer builds, Archive, runtime, real-device compilation,
visual behavior and performance measurements remain Jax-owned validation.
