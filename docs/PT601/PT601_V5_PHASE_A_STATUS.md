# PT601-V5 Phase A status

Plan range: `PT601-V5-001..007`  
Implementation status: `CODE_DONE`  
Static status: `STATIC_PASS`  
External validation: `PENDING_JAX`

Phase A establishes the shared evidence and privacy boundary used by the later
V5 phases:

- provenance uses a Git-index canonical input set and excludes build/cache and
  generated outputs;
- precommit generation and clean-checkout attestation remain separate roles;
- `PTNetworkRequestIdentity` stores one-way URL/body/header digests only;
- release evidence requires an exact checkout SHA plus SDK, host, run, artifact,
  digest and capture date;
- the Foundation-only package now includes deterministic positive and negative
  behavior tests;
- the API gate retains the immutable 6.0.0 snapshot and reviewed 6.0.1
  removal manifest as explicit inputs.

The following remain intentionally external: Xcode consumer matrix, Archive,
runtime, real-device compilation, visual behavior and performance measurements.
