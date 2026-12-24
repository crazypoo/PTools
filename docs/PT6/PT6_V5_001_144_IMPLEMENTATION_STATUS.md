# PT6-V5-001～144 实施状态

- 版本：`6.0.0`
- 生成时间：`2026-12-24T13:57:36+08:00`（Asia/Shanghai）
- source revision：`ff7ee9f35085c8445f3e635c9da50a6d579c445c`
- sourceInputsDigest：`2c1f760d8753e285ebb9463053f32784760dd2ae722a2970aa05b6b3538505d2`
- 工作树：`DIRTY`；dirty 不是候选通过证据。
- 真机、签名、Archive、相机/相片/BLE/权限/音频/Face ID/多 Scene 由 Jax 验证；`PENDING_JAX` 不计通过。
- 本阶段不创建 commit、tag 或 release。

## 总体汇总

- 实施：`87/144 CODE_DONE`，`55 NO_CHANGE_VERIFIED`，`2 BLOCKED`，`0 TODO`
- 静态：`142 PASS`，`2 FAIL`，`0 BLOCKED_ENV`，`0 NOT_RUN`
- 单元/集成：`0 PASS`，`0 FAIL`，`0 BLOCKED_ENV`，`112 NOT_RUN`，`32 NOT_APPLICABLE`
- Consumer：`0 PASS`，`0 FAIL`，`0 BLOCKED_ENV`，`136 NOT_RUN`
- 真机：`81 PENDING_JAX`，`0 PASS`，`0 FAIL`。

## 分阶段进度

| 阶段 | 任务范围 | 代码闭环 | 静态 PASS/总数 | 单元/集成 PASS/适用数 | Consumer PASS/适用数 | 真机待 Jax |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| A | `PT6-V5-001～PT6-V5-016` | 14/16 | 14/16 | 0/0 | 0/8 | 4 |
| B | `PT6-V5-017～PT6-V5-033` | 17/17 | 17/17 | 0/13 | 0/17 | 7 |
| C | `PT6-V5-034～PT6-V5-049` | 16/16 | 16/16 | 0/4 | 0/16 | 0 |
| D | `PT6-V5-050～PT6-V5-065` | 16/16 | 16/16 | 0/16 | 0/16 | 7 |
| E | `PT6-V5-066～PT6-V5-077` | 12/12 | 12/12 | 0/12 | 0/12 | 12 |
| F | `PT6-V5-078～PT6-V5-094` | 17/17 | 17/17 | 0/17 | 0/17 | 13 |
| G | `PT6-V5-095～PT6-V5-104` | 10/10 | 10/10 | 0/10 | 0/10 | 9 |
| H | `PT6-V5-105～PT6-V5-115` | 11/11 | 11/11 | 0/11 | 0/11 | 11 |
| I | `PT6-V5-116～PT6-V5-132` | 17/17 | 17/17 | 0/17 | 0/17 | 12 |
| J | `PT6-V5-133～PT6-V5-144` | 12/12 | 12/12 | 0/12 | 0/12 | 6 |

## 逐项 ledger

| 任务 | 优先级 | 实施 | 静态 | 单元/集成 | Consumer | 真机 | 证据/阻塞 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `PT6-V5-001` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | Data/pt6-v5-baseline.json:sourceRevision/workingTree/sourceInputsDigest |
| `PT6-V5-002` | P0 | BLOCKED | FAIL | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | 88 tracked Docs/ paths remain; .git/index is read-only in this Work Mode, so the required two-step git mv cannot be staged here |
| `PT6-V5-003` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | python3 Scripts/CI/validate_pt6_documentation_gate.py; python3 Scripts/Docs/audit_docs.py --check |
| `PT6-V5-004` | P0 | BLOCKED | FAIL | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | Generated files now use PooToolsNetwork, but the case-only old paths remain in the read-only Git index |
| `PT6-V5-005` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | python3 Scripts/Docs/audit_docs.py --check; report/spm/onepass/manifest.json contains PToolsSecurityCore |
| `PT6-V5-006` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | report/spm/onepass/manifest.provenance.json:generator=swift package dump-package, productCount=174, targetCount=213 |
| `PT6-V5-007` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | ProductImportMatrix.json=174 rows; PToolsSecurityCore independent fixture and scheme generated |
| `PT6-V5-008` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | python3 Scripts/Example/validate_demo_coverage.py --check |
| `PT6-V5-009` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | PT6_EXPECTED_XCODE_VERSION='Xcode 27.3' PT6_EXPECTED_IOS_SIMULATOR_SDK='27.3' bash Scripts/CI/validate_pt6_xcode_toolchain.sh |
| `PT6-V5-010` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | independent Debug/Release consumer targets are generated; no Xcode consumer build claimed |
| `PT6-V5-011` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | python3 Scripts/CI/validate_pt6_platform_matrix.py --manifest-json report/spm/onepass/manifest.json |
| `PT6-V5-012` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | bash Scripts/validate_spm_distribution_contract.sh; bash Scripts/validate_spm_module_contract.sh --check |
| `PT6-V5-013` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | python3 Scripts/CI/validate_pt6_p0_contract.py:pod_spm_overlap=0 |
| `PT6-V5-014` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | canonical local package and generated schemes are present; full Demo build not claimed |
| `PT6-V5-015` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_APPLICABLE | NOT_APPLICABLE | manifest provenance, baseline and ledger carry sourceRevision/sourceInputsDigest/workingTree |
| `PT6-V5-016` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | workflow has always/needs guards and explicit BLOCKED/CANCELLED upstream attribution |
| `PT6-V5-017` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | SwiftPM target PooToolsSecurity builds successfully; device-only accessibility plus synchronizable combinations are rejected before Security calls |
| `PT6-V5-018` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | biometryCurrentSet ACL creation remains explicit; existing ACLs are not treated as proof of biometryCurrentSet and policy mismatch fails closed |
| `PT6-V5-019` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | PToolsSecurityCore owns PTSecurityKeychainEngine.shared; PTSecurity and PTKeychainService route SwiftPM Keychain operations through the shared critical section |
| `PT6-V5-020` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | save updates only after existing protection policy matches; delete and deleteAll remain isolated operations under the shared Keychain boundary |
| `PT6-V5-021` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | portal defaults to loopback; LAN binding requires a short-lived token of at least 32 bytes |
| `PT6-V5-022` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | relative paths reject traversal, absolute paths, backslashes, control characters and symlinks; uploads use same-directory temporary files and reject overwrite unless explicitly enabled |
| `PT6-V5-023` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | header/trailer/resource limits remain bounded; parser exposes isAwaitingHeaders for phase-specific timeout selection |
| `PT6-V5-024` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | forceStop resumes a pending start continuation with cancellation; header timeout and idle timeout use parser lifecycle state |
| `PT6-V5-025` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | ip-api lookup now constructs an explicit HTTPS URL; invalid IP/path control characters are rejected before request creation |
| `PT6-V5-026` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | existing TLS/pinning contract remains unchanged after HTTPS endpoint audit |
| `PT6-V5-027` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | credential markers, PII keys, URL userinfo/query/fragment and text bodies are redacted; metadata key matching normalizes hyphen and underscore forms |
| `PT6-V5-028` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | privacy manifest inventory was re-audited by the existing documentation/SPM gates; no unsupported manifest change was introduced in this phase |
| `PT6-V5-029` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | permission state surface remains the canonical PermissionCore entry; no duplicate permission-state contract was introduced in this phase |
| `PT6-V5-030` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | custom schemes require an explicit allowlist; universal http/https links require an explicit host allowlist |
| `PT6-V5-031` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | AppIntegrity/Auth/StoreKit security contracts were included in the SPM and documentation audits; no unsafe fallback was introduced in this phase |
| `PT6-V5-032` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | WebBridge methods and exact origins are deny-by-default; navigation rejects credentials and unapproved schemes/origins |
| `PT6-V5-033` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | invalid base64 is rejected instead of becoming an empty payload; legacy prompt requires explicit origin and method policy |
| `PT6-V5-034` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | PT6-P0-032 status=PASS baseline=5.64.4 removed=208 unexpected=0 stale=0; baseline/current/allowlist SHA-256 values are recorded in report/pt6-p0/api-diff-evidence.json |
| `PT6-V5-035` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | PT6_PUBLIC_API_IDENTITY declarations=13749 identities=13738; module/type_path/api_identity fields preserve same-named symbols across modules and enclosing types |
| `PT6-V5-036` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | DEPRECATED_FREEZE entries=2; DEPRECATED_D02_NAMING removed_legacy=10 canonical_replacements=true |
| `PT6-V5-037` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | PUBLIC_API_FREEZE classified=13749; PT6 public API diff contract passes |
| `PT6-V5-038` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | PToolsModelCore target builds successfully; malformed JSONPath literals now retain invalid state and cannot silently resolve to root |
| `PT6-V5-039` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | Model decoding policy remains explicit through PTModelDecoder policy selection; missing/null/type conversion paths remain separated from malformed JSONPath handling |
| `PT6-V5-040` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | PToolsNetworkCore target builds successfully; Foundation-only URLSession transport exposes typed request/response/error contracts |
| `PT6-V5-041` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | PToolsNetworkLegacyAdapters target builds successfully; legacy codec imports are isolated behind the explicit opt-in target |
| `PT6-V5-042` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | PToolsNetworkCore source imports Foundation only; core transport has no UIKit, Alamofire, Loading or legacy codec dependency |
| `PT6-V5-043` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | symbol ownership audit reports findings=2474 and open=0; no duplicate ownership exception was introduced by the NetworkCore split |
| `PT6-V5-044` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | FONT_CATALOG fonts=291; generated font/symbol ownership remains consistent with the current catalog |
| `PT6-V5-045` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | PToolsDate target builds successfully; date/calendar contracts remain isolated from UIKit and third-party date libraries |
| `PT6-V5-046` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | PToolsVariantCore target builds successfully; SKU/variant core remains deterministic and independent of UIKit/business modules |
| `PT6-V5-047` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | conditional compilation audit reports conditional_branches=2940; macro implementation remains isolated from Foundation-only model runtime |
| `PT6-V5-048` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | public API intent registry passes reviewed=8 inventory=13749; standalone foundation contract passes |
| `PT6-V5-049` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | NOT_APPLICABLE | swift-driver 1.168.6 targets=215 products=176 sources=1543 anomalies=0 cycles=0; diagnostics=0; consumer_products=176 library_products=170 |
| `PT6-V5-050` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | request UUID/generation is carried through the transport result; stale responses are rejected before auth replay/publication |
| `PT6-V5-051` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | one in-flight auth refresh is shared; session epoch invalidation cancels stale refreshes and guards old tokens |
| `PT6-V5-052` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | transport exposes typed timeout/cancel/HTTP/decode/auth errors; request execution adds no global HUD presentation path |
| `PT6-V5-053` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Full PToolsRealtime/SocketKit build requires an iOS host because the existing SocketKit dependency reaches UIKit on this macOS host |
| `PT6-V5-054` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | resume metadata is bound to source/destination/ETag ownership; partial files are retained only for resumable transient failures and final replacement is atomic |
| `PT6-V5-055` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | upload retries are disabled unless Idempotency-Key is present; upload status is validated and progress is monotonic/clamped |
| `PT6-V5-056` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | mutations are account-scoped and deduplicated by ID/idempotency key; database batch append is transactional and pull checkpoints advance after storage succeeds |
| `PT6-V5-057` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | Full PToolsStorage target build reaches the existing PToolsSymbols UIKit dependency on this macOS host |
| `PT6-V5-058` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | backup replacement is atomic and preserves the previous destination if staging fails; migration/restore paths verify schema and integrity and restore the previous file after open failure |
| `PT6-V5-059` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | PToolsDocuments transitive build is blocked on this macOS host by PToolsSymbols importing UIKit |
| `PT6-V5-060` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | NWPathMonitor, ping timers and periodic checks stop on termination/deinit; speed tests use monotonic uptime and bounded upload/download traffic |
| `PT6-V5-061` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | Full PToolsConfiguration target build reaches the existing PToolsSymbols UIKit dependency on this macOS host |
| `PT6-V5-062` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | expiration and operation completion share a lock-protected exactly-once gate; PToolsBackgroundTasks target builds successfully |
| `PT6-V5-063` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | AppIntents route bridge checks cancellation before and after route operation; PToolsAppIntents target builds successfully |
| `PT6-V5-064` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | notification receipt presentation remains separate from user-tap route handling; route request IDs and scene-pending requests are deduplicated with expiry |
| `PT6-V5-065` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Full PToolsWeb/UI build requires an iOS host because the existing dependency graph reaches UIKit |
| `PT6-V5-066` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | typed PhotoPicker completion is the single terminal dispatcher and legacy callbacks are skipped when typed completion exists; cancel, empty selection and fetch failure all use the same terminal path |
| `PT6-V5-067` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | interactive transition cancellation resets the scheduled cancellation marker; push navigation is not misclassified as picker cancellation |
| `PT6-V5-068` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | existing bounded asset request coordinator and selection ordering are retained; terminal dispatch prevents a second result while batch requests are still completing |
| `PT6-V5-069` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | media viewer invalidates its resource scope when dismissed or removed; media browser cells cancel GIF downloads during reuse/invalidation |
| `PT6-V5-070` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | undo and redo stacks have explicit ownership and redo is cleared after a new edit; initial history cannot be incorrectly replayed as redo |
| `PT6-V5-071` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | asset-writer export reads a lock-protected live cancellation state instead of a copied snapshot; export cancellation and completion remain terminal through the existing exporter state machine |
| `PT6-V5-072` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | capture session lifecycle uses a serial generation gate; interruption and runtime-error observers invalidate old work and restart only when appropriate |
| `PT6-V5-073` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | QR result delivery is terminal and one-shot; photo-library recognition runs off the main actor and returns only for the current generation |
| `PT6-V5-074` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | recording and playback own cancellable audio-session event streams; recorder/player delegates are released on stop and interruption/reset paths |
| `PT6-V5-075` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | GIF input has byte, frame, dimension and decoded-pixel limits; GIF frame cache has count and cost bounds and remote loads cancel stale cell work |
| `PT6-V5-076` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | PDF writes stage into a same-directory temporary file and atomically replace the destination; share cleanup only removes explicitly registered regular temporary files |
| `PT6-V5-077` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | shared ptools resources are declared with SwiftPM resources and CheckDirtyWord uses Bundle.module; feature target audit found no direct Bundle.main or UIImage(named:) lookup in PhotoPicker, C7Collector, ImageEditor, VideoEditor, LivePhoto, MediaViewer or ScanQRCode |
| `PT6-V5-078` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | layout/screenshot/display-scale paths now prefer the hosting view/window scene; CGRect adapter no longer synchronously dispatches to MainActor |
| `PT6-V5-079` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | removed DispatchQueue.main.sync from CGRect.adapter; background value conversion now remains non-blocking and never waits on the main queue |
| `PT6-V5-080` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Collection update queue now exposes cancelPending for release-time cleanup; collection deinit cancels geometry/scroll/skeleton tasks, stops auto-scroll and invalidates presentation |
| `PT6-V5-081` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | TabBar deinit invalidates interactive drag display link, clears gesture delegate and stops both selection animators; didMoveToWindow already cancels preview/animation when leaving the hierarchy |
| `PT6-V5-082` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Navigation manager deinit invalidates display-link work and clears transition state; scene-scoped navigation context cleanup remains in place |
| `PT6-V5-083` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | overlay ownership and route presentation already use scene-aware hosts and transition generations; F-stage lifecycle audit found no duplicate global overlay owner to split |
| `PT6-V5-084` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | HUD delayed-hide input is finite/clamped and guarded by presentation generation; HUD and ProgressBar release timers/display links on window removal and deinit |
| `PT6-V5-085` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | banner generation, page preservation and visibility/auto-scroll lifecycle were re-audited; existing banner implementation already rejects stale reload/scroll work |
| `PT6-V5-086` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | scroll/collection async tasks are cancelled when their owner leaves the window; snapshot screenshot scale now resolves from the scroll view scene |
| `PT6-V5-087` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | native layout DSL remains independently targetable and does not pull SnapKit upward; existing constraint diagnostics and invalidation contracts were re-audited |
| `PT6-V5-088` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | common UIKit controls retain existing empty/loading/error/content state contracts; lifecycle audit found no new retained target/action or notification ownership |
| `PT6-V5-089` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | theme/font/color modules remain centralized and scene-independent; no direct feature-level theme singleton or duplicate color contract was added |
| `PT6-V5-090` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | picker/calendar/date paths retain bounded selection and cancellation contracts; scene presentation routes through the canonical scene context |
| `PT6-V5-091` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | content state remains mutually exclusive across loading/empty/error/content presentations; existing skeleton/loading ownership and cancellation were re-audited |
| `PT6-V5-092` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | UIKit/SwiftUI bridge remains thin and keeps presentation state in the owning UI layer; no feature target dependency cycle was introduced |
| `PT6-V5-093` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | guide/instruction/status-bar presenters retain scene-aware host resolution and cleanup; no new process-wide presentation owner was found |
| `PT6-V5-094` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | runtime swizzle audit found no new global swizzle or irreversible method replacement; existing swizzles remain isolated behind their current opt-in/lifecycle contracts |
| `PT6-V5-095` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | input controls keep target/action ownership local and clear callbacks during reuse/deinit; overlay keyboard events are normalized through one interaction policy |
| `PT6-V5-096` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | PTFormEngine actor serializes validation and submission; per-field generations prevent stale validation from publishing |
| `PT6-V5-097` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | search requests use debounce plus per-key task replacement; generation/snapshot checks reject late result and suggestion callbacks |
| `PT6-V5-098` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | history storage remains actor-isolated, bounded, trimmed and case-insensitive deduplicated; PTSearchConfiguration now exposes persistsHistory for sensitive inputs |
| `PT6-V5-099` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | MessageKit state, visibility, resource and layout concerns are already split into dedicated coordinators/types; chat view owns cancellation of visibility/timeout/state tasks |
| `PT6-V5-100` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | pagination state is generation/token based and rejects duplicate or stale completion; collection refresh ownership remains in PTCollectionRefreshCoordinator |
| `PT6-V5-101` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | read receipts are applied through a dedicated authoritative/non-authoritative state path; receipt-only changes reconfigure receipt chrome without restarting media/content |
| `PT6-V5-102` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | attachment resources use bounded broker slots, coalescing and cancellation tokens; resource budget leases are released on completion/cancellation |
| `PT6-V5-103` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | rich text/data detection stays outside message transport state; text measurement cache keys include content/font/theme/locale/width/display-scale context |
| `PT6-V5-104` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | chat input/collection geometry uses safe-area and keyboard interaction contracts; keyboard notifications are centralized in the overlay interaction policy |
| `PT6-V5-105` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | PermissionCore exposes the canonical normalized authorization state; requestStatus/requestAuthorizationState use exactly-once completion gates |
| `PT6-V5-106` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | CoreBluetooth operations carry per-peripheral generations; scan/read/write/notify timeouts and cancellations quarantine stale callbacks |
| `PT6-V5-107` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Bluetooth permission and central availability are represented as separate normalized states; host-facing driver does not issue operations before powered-on/authorized checks |
| `PT6-V5-108` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | location sessions now carry a generation and cancel the active geocoder on stop/restart; reverse-geocode callbacks cannot publish after a newer session or invalidation |
| `PT6-V5-109` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | map coordinates and regions expose finite/range validation; geocode/reverse/route/snapshot/external URL APIs reject invalid values before MapKit calls |
| `PT6-V5-110` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | motion/device-motion sessions already use explicit start/stop generation cleanup; operation queues and sensor delegates are released on stop/invalidation |
| `PT6-V5-111` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | device capability queries return typed/unknown-safe values; screen/window lookup is scene-aware for active UI paths |
| `PT6-V5-112` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | NFC/contact/calendar service ownership is separated from PermissionCore contracts; async access requests have terminal completion paths and explicit unsupported handling |
| `PT6-V5-113` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | system service wrappers expose normalized permission states and callback bridges; notification settings refresh, speech/mic request paths and unsupported states are bounded |
| `PT6-V5-114` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | authorized/denied/notDetermined/unavailable/limited mappings are centralized; legacy status APIs remain source-compatible while normalized states are available |
| `PT6-V5-115` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | haptic/feedback calls remain explicit and do not retain long-lived UI owners; unsupported feedback paths fail safely through the existing system abstraction |
| `PT6-V5-116` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Debug products remain explicit opt-in package targets and are excluded from the release facade by target ownership; Debug Foundation, Instruments and Studio static contracts pass |
| `PT6-V5-117` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | Foundation-only Debug Core, Metrics Core and Inventory Core remain independently targetable; UIKit presentation stays in the Debug UI/legacy UI targets |
| `PT6-V5-118` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Debug Studio and overlay scene discovery now route through PTSceneContext; direct connectedScenes access outside the canonical scene boundary is absent |
| `PT6-V5-119` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Unix signal handling no longer allocates, schedules Task, touches MainActor state, waits on a semaphore or performs I/O from signal context; signal handling resets to the default disposition and re-raises the original signal |
| `PT6-V5-120` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | Studio bridge keeps strict opt-in consent, paired-peer identity, redaction and per-session isolation; unique-owner, Foundation-only wire and Studio static contracts pass |
| `PT6-V5-121` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | MainActor heavy-work report has entries=35 and review=0; bounded metrics, ring buffers, sampling ownership and Studio reuse contracts pass |
| `PT6-V5-122` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | Swift 6 contract passes for 1,445 source files and 46 audited unchecked-Sendable files; symbol-level concurrency registry passes with 57 entries |
| `PT6-V5-123` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | long-running owners use generation/cancellation gates and one-shot continuation/resource cleanup; lifecycle resource inventory reports unowned_long_lived_tasks=0 |
| `PT6-V5-124` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | lifecycle resource validator passes with findings=768 and unowned_long_lived_tasks=0; timer/observer/stream inventory was regenerated after I-stage changes |
| `PT6-V5-125` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | existing target-local test seams remain deterministic and injectable for Security, network, media, lifecycle and resource contracts; PTSecurity injection was changed to a lock-owned store without changing public synchronous behavior |
| `PT6-V5-126` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | cache inventory regenerated with entries=200; cache governance passes with caches=8 unresolved=0 |
| `PT6-V5-127` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | performance registry and P2 closure static contracts pass; MainActor heavy-work review reports review=0 |
| `PT6-V5-128` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | SwiftPM target ownership and Debug source exclusions pass the Instruments contract; resource audit reports resource_entries=77 |
| `PT6-V5-129` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | accessibility report regenerated: reduce_motion=84, accessibility=379, reduce_transparency=16, dynamic_type=28; scene-bound UI paths use the canonical scene context |
| `PT6-V5-130` | P1 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | signal handler is async-signal-safe and delegates crash termination to the system default disposition; PTLayout audit reports canonical_files=3, inventory_rows=1517 and fixtures=56 |
| `PT6-V5-131` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | performance targets are represented by registries and runtime-report inputs rather than treated as build PASS; static performance registry and P2 closure pass |
| `PT6-V5-132` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | module documentation and accessibility inventory remain present across the repository; accessibility report is regenerated and Swift 6/lifecycle gates pass |
| `PT6-V5-133` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | frozen manifest inventory records 215 targets and 176 products; source ownership inventory covers 1543 source files with 1543 owner rows |
| `PT6-V5-134` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | canonical product/import mappings are frozen for YD1688 and the generated ProductIndex; retired PooToolsNetWork/PooTools/PooToolsDataEncrypt negative contracts pass |
| `PT6-V5-135` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | SwiftPM resource audit reports resource_entries=77; shared resources and localized CheckDirtyWord resources remain declared through package resource ownership |
| `PT6-V5-136` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | dependency freeze validator passes with 23 decisions and 14 direct dependencies; KEEP/OPTIONAL_PRODUCT/REMOVE_IN/HOST_OWNED decisions have consumer evidence and owners |
| `PT6-V5-137` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | status/evidence rows carry sourceRevision, sourceInputsDigest and workingTree; final static gate requires exact task coverage and allows only the two documented Git-index blockers |
| `PT6-V5-138` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | ledger preserves unit/consumer/device results as NOT_RUN or PENDING_JAX and does not synthesize PASS; Jax validation packet defines the required command, SHA, log and xcresult fields |
| `PT6-V5-139` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | retired consumer negative contract passes; host migration manual covers canonical imports, removed aliases and SPM-only overlap rules |
| `PT6-V5-140` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | V5 host manual covers YD1688, NeonOcean_iOS and CrazyDashboard without modifying their repositories; existing host migration packet validates as complete and explicitly non-mutating |
| `PT6-V5-141` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | device packet covers build/archive, UI/scene, media/audio, permissions, BLE/network and all three host apps; each scenario requires status, exact SHA, device, log and xcresult metadata |
| `PT6-V5-142` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | NOT_APPLICABLE | status generator now emits the full 001..144 ledger; current generated summary is 142 closed implementation rows, 2 documented blockers and 0 TODO |
| `PT6-V5-143` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | release closure specifies same-SHA evidence, known blockers and the exact Jax release sequence; RC readiness passes in pending-external-validation mode |
| `PT6-V5-144` | P0 | CODE_DONE | PASS | NOT_RUN | NOT_RUN | PENDING_JAX | final static gate validates version, 144 task rows, manifest/product/source/resource/dependency artifacts and known blockers; final gate reports pending Jax device/Archive work without inferring release authorization |

## 结论

只有同一 source revision、同一 sourceInputsDigest 的原始 evidence 才能进入 release candidate。`NOT_RUN`、`BLOCKED_ENV`、`PENDING_JAX` 和 dirty tree 均不等于通过。
