# PT6-V6-001～088 实施状态

- 版本：`6.0.0`
- source revision：`402216bd4881cb54a662143977c464064c604b92`
- sourceInputsDigest：`28f69430f46f5987b0b43baa8c5c876fe82b40cd1bfe30a3fccd5d91263c00de`
- 生成时间：`2026-12-24T16:39:48+08:00`（Asia/Shanghai）
- 工作树：`DIRTY`；dirty tree 不构成 release candidate 通过证据。
- 真机、签名、Archive、权限、相机/音频/BLE/Face ID、多 Scene 和最终 Xcode consumer build 由 Jax 验证；本台账统一记为 `PENDING_JAX` 或 `NOT_RUN`。
- PT6-V6-088 只记录授权边界，本轮不自动 commit、tag、push 或 publish。

## 总体汇总

- 实施：`61` CODE_DONE，`26` NO_CHANGE_VERIFIED，`1` BLOCKED，`0` TODO
- 静态：`86` PASS，`0` FAIL，`2` BLOCKED_ENV，`0` NOT_RUN
- 单元/集成：`0` PASS，`0` FAIL，`0` BLOCKED_ENV，`0` NOT_RUN
- Consumer：`0` PASS，`0` FAIL，`0` BLOCKED_ENV，`88` NOT_RUN
- 真机：`88` PENDING_JAX，`0` PASS，`0` FAIL

## 分阶段进度

| 阶段 | 范围 | 实施闭环 | 静态 PASS/任务数 | Consumer PASS/任务数 | 真机待 Jax |
| --- | --- | ---: | ---: | ---: | ---: |
| A · Baseline and V5 residue | `PT6-V6-001～PT6-V6-015` | 14/15 | 14/15 | 0/15 | 15 |
| B · PTModel native capability convergence | `PT6-V6-016～PT6-V6-035` | 20/20 | 20/20 | 0/20 | 20 |
| C · Demo, Network and dependency retirement | `PT6-V6-036～PT6-V6-053` | 18/18 | 18/18 | 0/18 | 18 |
| D · Documentation and current 6.0.0 contract | `PT6-V6-054～PT6-V6-067` | 14/14 | 14/14 | 0/14 | 14 |
| E · SwiftPM, consumer and governance evidence | `PT6-V6-068～PT6-V6-080` | 13/13 | 13/13 | 0/13 | 13 |
| F · Final RC handoff | `PT6-V6-081～PT6-V6-088` | 8/8 | 7/8 | 0/8 | 8 |

## 逐项 ledger

| 任务 | 优先级 | 实施 | 静态 | 单元/集成 | Consumer | 真机 | 证据/阻塞 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `PT6-V6-001` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PT6 V6 baseline captured at HEAD 402216bd4881cb54a662143977c464064c604b92 |
| `PT6-V6-002` | P0 | BLOCKED | BLOCKED_ENV | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Current Work Mode denies .git/index.lock creation; Jax must stage the case-only rename on a writable Git checkout |
| `PT6-V6-003` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Canonical PooToolsNetwork fixture/scheme regenerated; retired PooToolsNetWork remains negative-only |
| `PT6-V6-004` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | V6 baseline, release, migration, architecture and privacy entry documents added |
| `PT6-V6-005` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Active Scripts/Docs path references normalized |
| `PT6-V6-006` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Static gate now checks PTWebSecurityPolicy ownership and bridge policy consumption |
| `PT6-V6-007` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTWebCore/PTWebBridge origin, payload, generation and main-frame contracts remain present |
| `PT6-V6-008` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Live dump-package manifest and provenance regenerated |
| `PT6-V6-009` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | V6 governance no longer requires removed legacy products |
| `PT6-V6-010` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Current public API report/classification regenerated and 224 removals reviewed with 0 unexpected/stale entries |
| `PT6-V6-011` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Active source scan and privacy/security contract pass; lifecycle/device evidence remains Jax-owned |
| `PT6-V6-012` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Ledger separates static, unit, consumer and device status axes |
| `PT6-V6-013` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Old generated fixtures, schemes and lock pins removed |
| `PT6-V6-014` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Package target graph keeps PTModelCore and NetworkModelCore Foundation-first boundaries |
| `PT6-V6-015` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Live product index is the current host mapping source |
| `PT6-V6-016` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | V6 PTModel capability matrix added |
| `PT6-V6-017` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTModelDecoder/PTModelEncoder/PTStaticCodec and typed Network facade identified as canonical |
| `PT6-V6-018` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTJSONValue/PTModelCodec and existing core tests cover JSON conversion boundaries |
| `PT6-V6-019` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTJSONNumber raw representation and compatible/strict policy remain in ModelCore |
| `PT6-V6-020` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTFieldRecovery/PTModelPolicy and macro defaults provide missing/null/invalid semantics |
| `PT6-V6-021` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTKey/PTPath schema mapping and duplicate-key policy remain covered |
| `PT6-V6-022` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTFlat static field scanner and macro golden fixture remain present |
| `PT6-V6-023` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTAnyJSONValueBridge/PTStringifiedValue are explicit typed boundaries |
| `PT6-V6-024` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTStaticClassModel/PTSubclass and generic macro fixtures remain present |
| `PT6-V6-025` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Nested object, array, dictionary and optional model tests remain present |
| `PT6-V6-026` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTLossyCollectionStrategy and raw collection decode paths remain present |
| `PT6-V6-027` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTModelFoundationCodecs remains the Foundation codec boundary |
| `PT6-V6-028` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTTransform/PTValidate annotation lifecycle remains in schema codec |
| `PT6-V6-029` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Polymorphism registry and explicit extras round-trip remain present |
| `PT6-V6-030` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTModelRuntime patch/diff/migration APIs and property tests remain present |
| `PT6-V6-031` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Macro and manual Codable/PTStaticModel fallback fixtures remain present |
| `PT6-V6-032` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Model core public value/session types retain Sendable annotations |
| `PT6-V6-033` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Chunk decoder, byte sinks, scanner limits and cleanup tests remain present |
| `PT6-V6-034` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Benchmark runner and manifest retain P99/concurrency measurement entry points |
| `PT6-V6-035` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Capability matrix and V6 contract gate added |
| `PT6-V6-036` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Popover Demo models migrated to native Codable structs |
| `PT6-V6-037` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Banner envelope/result/data models migrated to native Codable structs |
| `PT6-V6-038` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTModelNetworkDemoViewController already uses canonical PTNetworkResponseDecoder/PTModel paths |
| `PT6-V6-039` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | SmartCodable target/product/source/fixture removed |
| `PT6-V6-040` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | KakaJSON target/product/source/fixture removed |
| `PT6-V6-041` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Network legacy adapter target/source removed |
| `PT6-V6-042` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTNetworkDecoderKind now retains only ptModel/codable |
| `PT6-V6-043` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Network+TypedRequest and NetworkModelBridge are canonical typed entry points |
| `PT6-V6-044` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PToolsNetworkModelCore and response snapshot sources retained |
| `PT6-V6-045` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Three legacy library products removed from manifest |
| `PT6-V6-046` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Three legacy executable fixture products removed from manifest |
| `PT6-V6-047` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | SmartCodable/KakaJSON package declarations and pins removed |
| `PT6-V6-048` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Demo Xcode direct SmartCodable package dependency removed |
| `PT6-V6-049` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | lock/comment residue removed |
| `PT6-V6-050` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | obsolete model migration/audit gates retired |
| `PT6-V6-051` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Removed products, decoder cases, fixtures and spelling map to canonical 6.0.0 replacements |
| `PT6-V6-052` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | 5.x model/network consumer migration guide added |
| `PT6-V6-053` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | active manifest/registry/source scan has zero retired codec imports |
| `PT6-V6-054` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Scripts/Docs/audit_docs.py --write-all and --check pass; inventory regenerated from canonical docs/ |
| `PT6-V6-055` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | VERSION is the only version source; one V6 current version-history entry now points historical detail to CHANGELOG |
| `PT6-V6-056` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | PTModel guide now describes only Codable/PTModel and typed Network paths; retired codec products are documented as removed |
| `PT6-V6-057` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Final report consolidates CLOSE/P0/P1/V3/V5 history and points current status to the V6 ledger |
| `PT6-V6-058` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Historical migration/release docs are explicitly superseded and link to the current V6 migration/contract |
| `PT6-V6-059` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Retired generated legacy module guides removed from active docs; historical decisions remain in V6 retirement/retention docs |
| `PT6-V6-060` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Current module guide contract records canonical model/network products, dependency ownership and validation responsibility |
| `PT6-V6-061` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | README, release guide and Demo guide now point to the V6 6.0.0 contract and migration entry |
| `PT6-V6-062` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Current architecture, privacy/security, quality and evidence owners are indexed without replacing runtime/device evidence |
| `PT6-V6-063` | P2 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Retention policy separates current rules, historical reports and generated evidence |
| `PT6-V6-064` | P1 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | LICENSE, third-party notices and acknowledgement guide contain no removed SmartCodable/KakaJSON dependency entry |
| `PT6-V6-065` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Generators and current required-path documentation assets use canonical docs/ and live module identities |
| `PT6-V6-066` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Historical docs remain traceable and are marked superseded; active V6 gates do not consume historical task ledgers |
| `PT6-V6-067` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | 6.x roadmap is separate from V6 cleanup and explicitly forbids turning cleanup into a 6.1 API |
| `PT6-V6-068` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Live SwiftPM one-pass inventory regenerated: targets=209, products=170, sources=1537, anomalies=0, cycles=0; generated consumer products=170 |
| `PT6-V6-069` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Module freeze and V6 module parity pass: products=170, libraries=167, targets=209; registry has no retired active product |
| `PT6-V6-070` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | SmartCodable/KakaJSON and retired product allowlist decisions removed from active dependency gates |
| `PT6-V6-071` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Active workflow and visible quality gate now use PT6 V6 contracts; old P0/P1 identifiers are historical only |
| `PT6-V6-072` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Current reports pass SwiftPM-only distribution and dependency-direction checks with violations=0 and allowlisted=0 |
| `PT6-V6-073` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Negative consumer contract retains retired import/product rejection while canonical PooToolsNetwork remains positive |
| `PT6-V6-074` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Generated test assets and schemes contain only current canonical products; demo coverage check passes |
| `PT6-V6-075` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Foundation-oriented headless inventory completed with diagnostics=0 and no graph anomalies; Xcode build remains NOT_RUN |
| `PT6-V6-076` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Debug/Release consumer scheme matrix regenerated for 167 library products; actual Xcode consumer build intentionally left NOT_RUN |
| `PT6-V6-077` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Privacy, debug/release boundary and current governance reports pass static checks; runtime/device evidence remains Jax-owned |
| `PT6-V6-078` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Acknowledgements manifest generated with 25 entries and strict validation passes using local checkout license provenance |
| `PT6-V6-079` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | VERSION, source revision, sourceInputsDigest, manifest provenance and benchmark entry points are retained; no floating release claim added |
| `PT6-V6-080` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | V6 machine-readable ledger and human-readable stage report regenerated after Phase E evidence updates |
| `PT6-V6-081` | P0 | CODE_DONE | BLOCKED_ENV | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Run case-only rename in a writable checkout, then rerun final_pt6_v6_scan.py |
| `PT6-V6-082` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Demo dependency, scheme, canonical model/network entry and runtime/device validation responsibility are documented |
| `PT6-V6-083` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Jax-owned checklist covers Xcode Debug/Release, Archive/signing, consumer schemes, permissions, media, BLE, Face ID, multi Scene and device evidence format |
| `PT6-V6-084` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Canonical migration packet added for NeonOcean_iOS, CrazyDashboard and YD1688 without modifying external host repositories |
| `PT6-V6-085` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | V6 cleanup timeline records removed codec/network products while preserving historical version detail |
| `PT6-V6-086` | P1 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | 6.x roadmap explicitly separates future requirements from the completed 6.0.0 cleanup and does not add a new API |
| `PT6-V6-087` | P0 | CODE_DONE | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Final report, evidence index and machine-readable status ledger now include all 88 V6 tasks and explicit Jax handoff boundaries |
| `PT6-V6-088` | P0 | NO_CHANGE_VERIFIED | PASS | NOT_APPLICABLE | NOT_RUN | PENDING_JAX | Publish authorization was intentionally not exercised; no commit, tag, GitHub release or push was created |

## 结论

只有同一 source revision、同一 sourceInputsDigest 的原始 evidence 才能进入 release candidate。NOT_RUN、BLOCKED_ENV、PENDING_JAX 和 dirty tree 均不等于通过。
