# PTools 6.0.0 — PT6-V3-001～060 实施进度（历史）

> 本文件是 V3 历史证据，已由 `PT6-V6-001～088` supersede。当前 6.0.0 状态以
> [`PT6_V6_001_088_IMPLEMENTATION_STATUS.md`](PT6_V6_001_088_IMPLEMENTATION_STATUS.md) 为准；
> 本文件不得作为 active product、dependency 或 release gate 输入。

更新时间：2026-12-23（Asia/Shanghai）  
范围：`PTools` 主仓库当前工作树  
基线：`e5059d67b1b2ee2b646e8657d717669835aa1d77`  
当前状态：代码改造已完成，未创建提交；真机、外部消费者和正式归档由 Jax 验证。

## 总体结果

| 指标 | 结果 |
|---|---:|
| PT6-V3 code_done | **60 / 60** |
| 静态门禁通过 | **50 / 60** |
| 外部宿主/归档/真机待验证 | **10 / 60** |
| SwiftPM manifest products | **173** |
| SwiftPM targets | **211** |
| library consumer fixtures | **167** |
| YD1688 historical mappings | **44 / 44** |
| PTools-owned active deprecated symbols | **0** |
| Demo SPM/Pod overlap | **0** |

## 分阶段实施

| 阶段 | IDs | 实施内容 | 结果 |
|---|---|---|---|
| A | PT6-V3-001～010 | 6.0.0 合约、旧入口审计、manifest/产品基线 | CODE_DONE；静态通过 |
| B | PT6-V3-011～020 | 网络、模型、安全、存储、输入、路由、分段控件等 canonical API 收口 | CODE_DONE；静态通过 |
| C | PT6-V3-021～030 | 媒体、Socket、Debug、字体生成器、Keychain/BioID、API gate 收口 | CODE_DONE；静态通过 |
| D | PT6-V3-031～040 | Demo 直接 leaf products、删除 `PooTools` umbrella、SPM/Pod 重叠清理 | CODE_DONE；静态通过 |
| E | PT6-V3-041～050 | manifest、registry、fixture、YD1688 44 行映射、one-pass/V3 总门禁 | CODE_DONE；静态通过 |
| F | PT6-V3-051～060 | consumer/build/release handoff 与验证记录 | 代码/门禁已准备；宿主构建、归档、签名、真机待 Jax |

## 已完成的关键变更

- `VERSION` 固定为 `6.0.0`；PTools 自有 deprecated/renamed 公开入口、兼容 wrapper 和旧别名已移除。
- 删除 `PooTools` umbrella product/target，以及 `PooToolsDataEncrypt`、旧网络拼写和已退休的旧产品；安全能力统一使用 `PooToolsSecurity` / `PTSecurity`。
- Demo 改为直接依赖 leaf SwiftPM products；Alamofire、SmartCodable、SnapKit、CryptoSwift、IQKeyboardToolbarManager 只保留 SPM 图，已从 `Podfile`/`Podfile.lock` 移除。
- 字体目录生成器改为只接受 canonical catalog，不再提供 `--from-legacy` 迁移入口；生成结果已通过字体生成校验。
- `Tests/SPMConsumerFixtures` 和 `Tests/SPMConsumerHost` 已按当前 manifest 重新生成；不存在旧 DataEncrypt fixture/scheme。
- 新增 `validate_pt6_v3_contract.py`、V3 状态台账和总门禁接入，用于固定检查产品图、旧入口、SPM/Pod overlap、YD 映射和 fixture 一致性。

## 关键产物

- `Data/pt6-v3-status.json`：001～060 逐项台账。
- `Scripts/CI/validate_pt6_v3_contract.py`：6.0.0 V3 总合约。
- `report/spm/onepass/summary.md`：当前 one-pass 结果。
- `docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md`：当前 products/import 矩阵。
- `Tests/SPMConsumerFixtures/ProductImportMatrix.json`：当前 consumer fixture 矩阵。

## 门禁执行记录

以下命令已在当前工作树执行并通过：

```text
bash Scripts/CI/run_spm_onepass_audit.sh --inventory-only          PASS
python3 Scripts/Docs/audit_docs.py --write-all                    PASS
python3 Scripts/Docs/audit_docs.py --check                        PASS
python3 Scripts/CI/validate_pt6_v3_contract.py                    PASS
python3 Scripts/CI/validate_pt6_documentation_gate.py              PASS
python3 Scripts/CI/validate_pt6_consumer_release_contract.py       PASS
python3 Scripts/CI/check_yd1688_spm_products.py                    PASS (44/44)
python3 Scripts/CI/audit_spm_symbol_ownership.py --strict          PASS (open=0)
python3 Scripts/Governance/validate_dependency_freeze.py           PASS
bash Scripts/validate_spm_module_contract.sh --check              PASS
bash Scripts/validate_spm_distribution_contract.sh                PASS
bash Scripts/Font/verify-generated-fonts.sh                        PASS
QUALITY_REPORT_DIR=/tmp/pt6-v3-final-quality-spm-3 bash Scripts/CI/quality_gate.sh spm          PASS
QUALITY_REPORT_DIR=/tmp/pt6-v3-final-quality-governance-14 bash Scripts/CI/quality_gate.sh governance  PASS（静态；运行时由 Jax）
python3 Scripts/CI/validate_pt6_host_migration_packet.py           PASS
git diff --check                                                   PASS
```

## 仍待 Jax 验证

1. Demo 在实际 Xcode 环境的 Debug/Release 编译、独立 consumer host 编译。
2. 真机启动、页面交互、网络/Keychain/BioID/媒体/字体和 MessageKit 回归。
3. Archive、签名、导出以及正式发布包检查。
4. YD1688 外部消费者的实际迁移编译；本仓库只完成了 44 行映射和静态 fixture。

本地托管环境尝试执行 Xcode 工程枚举/构建时，SwiftPM 用户缓存和 CoreSimulator 服务被环境权限阻断；因此没有把该次结果伪造为 build pass，也没有把它计入 `buildVerified`。工程产品图已通过 Ruby `xcodeproj` 静态解析，实际 Debug/Release 编译仍由 Jax 在本机 Xcode 环境执行。

这些项目没有被伪造为已验证，已记录在 `Data/pt6-v3-status.json` 的 `PENDING_JAX` 项中。

## 报告模板对应项

```text
Base SHA / Head SHA:
e5059d67b1b2ee2b646e8657d717669835aa1d77 / working-tree（未提交）

本阶段 V3 IDs:
PT6-V3-001～060；code_done 60/60；静态通过 50/60；外部验证待 10/60。

V3 全部:
code_done 60/60；设备/归档 verified 0/60（按约定由 Jax 处理）。

原 PT6、DEPRECATED、CLOSE 对应的尚未实施和验收项:
没有剩余的本仓库代码收口项；外部 consumer build、archive/signing、真机和发布证据待 Jax。

新增/删除/仍出现的 deprecated qualified symbols、generated entries:
新增 canonical PTBiologyVerifyStatus；删除旧兼容入口和旧 DataEncrypt/Network fixture；活动源码扫描为 0。

Manifest library products / fixture rows:
173 / 167；YD1688 44/44。

Demo SPM/Pod graph overlap 个数、实际 lock 差异:
0；Podfile.lock 已移除五个重叠直接依赖及其对应锁定条目，未执行 pod update。
```
