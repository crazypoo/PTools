#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

critical_files=(
  PooToolsSource/Router/PTRouter.swift
  PooToolsSource/Picker
  PooToolsSource/Share/PTActivityViewController.swift
  PooToolsSource/Category/UIApplication+PTEX.swift
  PooToolsSource/Contact/PTContact.swift
  PooToolsSource/Debug/PTDebugFunction.swift
  PooToolsSource/CheckUpdate/PTCheckUpdateFunction.swift
  PooToolsSource/Animation/PTAnimationFunction.swift
  PooToolsSource/QRCodeScan/PTScanQRController.swift
  PooToolsSource/ImagePicker
  PooToolsSource/Category/UIScreen+PTEX.swift
  PooToolsSource/Category/UIViewController+Swizzled.swift
  PooToolsSource/LocalConsole/LocalConsole.swift
  PooToolsSource/PhotoPicker
  PooToolsSource/VideoEditor
)

if rg -n 'try!|as!' "${critical_files[@]}"; then
  printf 'FAIL: forceful error/type casts remain in production Swift sources\n' >&2
  exit 1
fi

# Report the complete Core surface without making the legacy inventory a false pass.
# Informa de toda la superficie Core sin convertir el inventario heredado en un falso aprobado.
# 扫描完整 Core 范围，但不把历史问题伪装成新问题或误报为通过。
core_source_dirs=(
  Core Blur ActionsheetAndAlert Base AppStore ApplicationFunction BlackMagic Button
  Category Log StatusBar Protocol Animation PermissionCore PhotoLibraryPermission
  AppDelegate Foundation Language DarkMode Line Badge Rotation Switch Colors Font
  FloatPanel SideMenuControl iCloud
)
core_forceful_report="$(rg -n --glob '*.swift' 'try!|as!' "${core_source_dirs[@]/#/PooToolsSource/}" || true)"
if [[ -n "$core_forceful_report" ]]; then
  printf 'INFO: legacy forceful operations in the complete Core surface:\n' >&2
  printf '%s\n' "$core_forceful_report" | head -120 >&2
fi

if rg -n --glob '*.swift' '(^|[[:space:]])(import Alamofire|Network\.share)' "${core_source_dirs[@]/#/PooToolsSource/}"; then
  printf 'FAIL: Core source must not depend directly on the Network target\n' >&2
  exit 1
fi

bash Scripts/report_duplicate_entries.sh >/dev/null
bash Scripts/report_semantic_capability_ownership.sh >/dev/null
bash Scripts/validate_localizations.sh
bash Scripts/validate_file_size_gate.sh >/dev/null

# English: Refresh current concurrency and compatibility inventories as part of every quality run.
# Español: Actualiza los inventarios actuales de concurrencia y compatibilidad en cada ejecución de calidad.
# 中文：每次质量扫描都刷新当前并发和兼容性清单。
ruby Scripts/report_concurrency.rb >/dev/null
ruby Scripts/report_public_api.rb >/dev/null
ruby Scripts/report_sendable_exceptions.rb >/dev/null
ruby Scripts/report_cache_inventory.rb >/dev/null
ruby Scripts/report_singletons.rb >/dev/null
ruby Scripts/report_accessibility.rb >/dev/null
bash Scripts/validate_concurrency_5_19.sh

# English: Keep the SwiftPM module and distribution contracts in the regular quality gate.
# Español: Mantén los contratos de módulos y distribución SwiftPM en la puerta de calidad habitual.
# 中文：将 SwiftPM 模块契约和分发契约纳入常规质量门禁。
bash Scripts/validate_spm_module_contract.sh --check
bash Scripts/validate_spm_distribution_contract.sh

# English: Validate the 5.67.x single-source-of-truth ledgers before any migration is trusted.
# Español: Valida los registros de fuente única de 5.67.x antes de confiar en cualquier migración.
# 中文：在信任任何 5.67.x 迁移之前，先验证单一实现来源台账。
python3 - "$repo_root" <<'PY'
import json
import pathlib
import sys

# English: Keep this gate intentionally small; it validates decisions and evidence, not generated API completeness.
# Español: Esta puerta es deliberadamente pequeña; valida decisiones y evidencia, no la integridad total de API generada.
# 中文：这个门禁保持小而明确，只验证决策和证据，不伪装成完整 API 生成报告。
root = pathlib.Path(sys.argv[1])
architecture = root / "report" / "architecture"
duplication_path = architecture / "FUNCTION_DUPLICATION_AUDIT.json"
api_path = architecture / "API_COMPATIBILITY_BASELINE.json"
matrix_path = architecture / "FUNCTION_OWNERSHIP_MATRIX.md"
parity_path = architecture / "SPM_PODS_PARITY.md"
required = (duplication_path, api_path, matrix_path, parity_path)
missing = [str(path.relative_to(root)) for path in required if not path.is_file()]
if missing:
    raise SystemExit(f"FAIL: function deduplication ledgers are missing: {missing}")

def load_json(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SystemExit(f"FAIL: invalid architecture ledger {path}: {error}") from error

duplication = load_json(duplication_path)
allowed_statuses = {"candidate", "confirmed", "designed", "migrated", "verified", "rejected", "blocked"}
entries = duplication.get("entries")
if duplication.get("sourceRevision") != "b5898d124c409bcf25ba824e40cdd616cf9284df":
    raise SystemExit("FAIL: function duplication ledger source revision is not the 5.67.2 baseline")
if duplication.get("version") != "5.67.2":
    raise SystemExit("FAIL: function duplication ledger version is not 5.67.2")
if not isinstance(entries, list) or not entries:
    raise SystemExit("FAIL: function duplication ledger has no entries")
feature_ids = []
for entry in entries:
    feature_id = entry.get("featureID")
    feature_ids.append(feature_id)
    for field in ("featureID", "capability", "primaryEntry", "evidence", "confirmedOwner", "decision", "status"):
        if not isinstance(entry.get(field), str) or not entry[field].strip():
            raise SystemExit(f"FAIL: duplication entry {feature_id!r} is missing {field}")
    if entry["status"] not in allowed_statuses:
        raise SystemExit(f"FAIL: duplication entry {feature_id!r} has invalid status {entry['status']!r}")
    if not isinstance(entry.get("evidenceLines"), list) or not entry["evidenceLines"]:
        raise SystemExit(f"FAIL: duplication entry {feature_id!r} has no evidence lines")
    if entry["status"] == "verified" and not entry.get("testIDs"):
        raise SystemExit(f"FAIL: verified duplication entry {feature_id!r} has no test IDs")
    if entry["status"] == "rejected" and not entry.get("blockedReason"):
        raise SystemExit(f"FAIL: rejected duplication entry {feature_id!r} has no decision reason")
if len(feature_ids) != len(set(feature_ids)):
    raise SystemExit("FAIL: function duplication ledger contains duplicate feature IDs")

api = load_json(api_path)
if api.get("sourceRevision") != duplication["sourceRevision"] or api.get("version") != duplication["version"]:
    raise SystemExit("FAIL: API compatibility baseline does not match the duplication baseline")
surfaces = api.get("surfaces")
if not isinstance(surfaces, list) or not surfaces:
    raise SystemExit("FAIL: API compatibility baseline has no surfaces")
surface_ids = []
for surface in surfaces:
    surface_id = surface.get("surfaceID")
    surface_ids.append(surface_id)
    for field in ("surfaceID", "featureID", "ownerTarget", "primaryEntry", "compatibilityStatus"):
        if not isinstance(surface.get(field), str) or not surface[field].strip():
            raise SystemExit(f"FAIL: API surface {surface_id!r} is missing {field}")
if len(surface_ids) != len(set(surface_ids)):
    raise SystemExit("FAIL: API compatibility baseline contains duplicate surface IDs")

for path in (matrix_path, parity_path):
    content = path.read_text(encoding="utf-8")
    if duplication["sourceRevision"] not in content:
        raise SystemExit(f"FAIL: {path.relative_to(root)} does not declare the baseline source revision")

print("PASS: 5.67.x function ownership and SPM/Pods parity ledgers")
PY
# English: Refresh the complete SwiftPM ownership, symbol, conditional, and resource reports.
# Español: Actualiza los informes completos de propiedad, símbolos, condiciones y recursos de SwiftPM.
# 中文：刷新完整的 SwiftPM 归属、符号、条件编译和资源报告。
python3 Scripts/CI/audit_spm_target_graph.py --strict
python3 Scripts/CI/audit_spm_symbol_ownership.py --strict
python3 Scripts/CI/audit_spm_conditional_compilation.py
python3 Scripts/CI/audit_spm_resources.py
python3 Scripts/CI/generate_spm_consumer_fixtures.py
if [[ "${PTOOLS_SPM_RELEASE_GATE:-0}" == "1" ]]; then
  python3 Scripts/CI/validate_spm_release_gate.py
fi
# English: Hard-gate the three CocoaPods / SwiftPM compatibility products and removed ownerships.
# Español: Bloquea estrictamente los tres productos de compatibilidad y las dependencias cuya propiedad fue retirada.
# 中文：将三个 CocoaPods / SwiftPM 兼容产品及已移除依赖所有权纳入硬门禁。
bash Scripts/validate_spm_distribution_contract.sh
bash Scripts/CI/check_p0_platform_modules.sh
bash Scripts/CI/check_p1_advanced_modules.sh
bash Scripts/CI/check_p2_modern_modules.sh
bash Scripts/validate_logging_foundation_5_20.sh
bash Scripts/validate_logging_5_21.sh
bash Scripts/validate_logging_5_22.sh
bash Scripts/validate_519_package_tests_docs.sh
bash Scripts/validate_deprecated_inventory.sh
bash Scripts/validate_dependency_direction.sh
bash Scripts/validate_core_boundary_5_12.sh
bash Scripts/validate_ui_5_13_contract.sh
bash Scripts/validate_debug_foundation_5_10.sh
bash Scripts/validate_instruments_5_11.sh
bash Scripts/validate_debug_instruments_5_18.sh
bash Scripts/validate_permission_source_contract.sh
bash Scripts/validate_swifterswift_removal.sh
bash Scripts/validate_symbols_5_24.sh
bash Scripts/validate_attributedstring_absorption_5_25.sh
bash Scripts/validate_swiftdate_removal_5_26.sh
bash Scripts/validate_socketrocket_removal_5_27.sh
bash Scripts/validate_gcdwebserver_removal_5_28.sh
bash Scripts/CI/check_jx_paging_removed.sh
# English: Keep the native Popover implementation free of the removed third-party dependency and duplicate overlay infrastructure.
# Español: Mantén el Popover nativo libre de la dependencia eliminada y de infraestructura overlay duplicada.
# 中文：确保原生 Popover 不重新引入已移除的第三方依赖，也不复制 Overlay 基建。
bash Scripts/CI/check_popovers_removed.sh
bash Scripts/CI/check_overlay_architecture.sh
bash Scripts/validate_file_size_gate.sh >/dev/null
ruby Scripts/report_current_summaries.rb >/dev/null

if rg -n --glob '*.swift' 'nonisolated\(unsafe\)' PooToolsSource/CheckUpdate PooToolsSource/Contact PooToolsSource/NFC PooToolsSource/NetWork PooToolsSource/PhotoPicker PooToolsSource/VideoEditor; then
  printf 'FAIL: business-level nonisolated(unsafe) remains in P0 modules\n' >&2
  exit 1
fi

allowlist="Scripts/unchecked_sendable_allowlist.txt"
current_unchecked="$(rg -l --glob '*.swift' '@unchecked Sendable' PooToolsSource | sort)"
allowed_unchecked="$(rg -v '^\s*(#|$)' "$allowlist" | sort)"

# English: Every unchecked boundary must have a category, protection invariant, and replacement plan.
# Español: Cada límite unchecked debe tener una categoría, una invariante de protección y un plan de reemplazo.
# 中文：每个 unchecked 边界都必须登记分类、保护不变量和替代计划。
concurrency_registry="Scripts/concurrency_exception_registry.json"
ruby - "$allowlist" "$concurrency_registry" <<'RUBY'
require "json"

allowlist_path, registry_path = ARGV
allowed = File.readlines(allowlist_path, chomp: true).reject { |line| line.match?(/^\s*(#|$)/) }.sort
registry = JSON.parse(File.read(registry_path))
required_fields = registry.fetch("required_fields")
categories = registry.fetch("category_definitions")
entries = registry.fetch("exceptions")
paths = entries.map { |entry| entry.fetch("path") }.uniq.sort
if paths != allowed
  missing = allowed - paths
  extra = paths - allowed
  abort "FAIL: concurrency registry does not match unchecked allowlist; missing=#{missing.inspect} extra=#{extra.inspect}"
end
entries.each do |entry|
  abort "FAIL: concurrency registry entry is missing path" unless entry["path"].is_a?(String) && !entry["path"].strip.empty?
  required_fields.each do |field|
    value = entry[field]
    abort "FAIL: concurrency registry entry is missing #{field}" unless value.is_a?(String) && !value.strip.empty? || field == "removeIn"
  end
  category = entry.fetch("category")
  abort "FAIL: unknown concurrency registry category #{category.inspect}" unless categories.key?(category)
  abort "FAIL: concurrency registry path is missing #{entry.fetch("path")}" unless File.file?(entry.fetch("path"))
end
categories.each do |category, definition|
  %w[system_type protection replacement_plan].each do |field|
    value = definition[field]
    abort "FAIL: concurrency category #{category} is missing #{field}" unless value.is_a?(String) && !value.strip.empty?
  end
end
actual_unsafe = Dir.glob("PooToolsSource/**/*.swift").select do |path|
  File.read(path).include?("nonisolated(unsafe)")
end.sort
registered_unsafe = registry.fetch("nonisolated_unsafe_files").sort
abort "FAIL: nonisolated(unsafe) registry mismatch; actual=#{actual_unsafe.inspect} registered=#{registered_unsafe.inspect}" unless actual_unsafe == registered_unsafe
RUBY

unlisted_unchecked="$(comm -23 <(printf '%s\n' "$current_unchecked") <(printf '%s\n' "$allowed_unchecked") || true)"
if [[ -n "$unlisted_unchecked" ]]; then
  printf '%s\n' "$unlisted_unchecked" >&2
  printf 'FAIL: @unchecked Sendable declaration is outside the centralized allowlist\n' >&2
  exit 1
fi

# Stale allowlist entries hide drift and must be removed when a declaration disappears.
# Las entradas obsoletas de la lista ocultan cambios y deben eliminarse cuando desaparece una declaración.
# 过期白名单条目会掩盖代码漂移，声明消失后必须同步删除。
stale_unchecked="$(comm -13 <(printf '%s\n' "$current_unchecked") <(printf '%s\n' "$allowed_unchecked") || true)"
if [[ -n "$stale_unchecked" ]]; then
  printf '%s\n' "$stale_unchecked" >&2
  printf 'FAIL: @unchecked Sendable allowlist contains files without a declaration\n' >&2
  exit 1
fi

# Only immutable SDK type metadata, system object boxes and the lock-protected matcher cache may use this narrow compatibility exception.
# Solo los metadatos de tipo inmutables del SDK, las cajas de objetos del sistema y la caché de matchers protegida por bloqueo pueden usar esta excepción.
# 仅不可变 SDK 类型元数据、系统对象包装器和加锁匹配器缓存可以使用这个窄范围兼容例外。
# A protocol-only migration can add the new Codable protocol name to an existing
# legacy SDK wrapper line without adding a new unchecked boundary.
# Una migración de protocolo puede añadir el nuevo nombre de protocolo Codable a una línea
# existente de un wrapper legado del SDK sin añadir un nuevo límite unchecked.
# 仅协议迁移可能会把新的 Codable 协议名加入既有 SDK 兼容包装器行，这不代表新增 unchecked 边界。
# English: The URLSession delegate proxy is the only newly approved system callback bridge.
# Español: El proxy delegado de URLSession es el único puente nuevo de callbacks del sistema aprobado.
# 中文：URLSession 委托代理是本轮唯一批准新增的系统回调桥接点。
new_unchecked="$(git diff --unified=0 -- '*.swift' | rg '^\+[^+].*@unchecked Sendable' | rg -v 'PTSystemPixelBufferBox|PTSystemAVAssetBox|PTSystemCGImageBox|PTLegacyModelTypeBox|PTCodableModelProtocol.*@unchecked Sendable|PTVideoAssetSendableBox|PTTextMatcherCache|PTURLSessionWebSocketDelegateProxy|PTActivityKitSendableBox|PTSendableAVAsset|PTHeartRateSampleBufferBox|PTSQLiteHandle|PTTransferDownloadController' || true)"
if [[ -n "$new_unchecked" ]]; then
  printf '%s\n' "$new_unchecked" >&2
  printf 'FAIL: this change introduces a new @unchecked Sendable declaration\n' >&2
  exit 1
fi

new_unsafe="$(git diff --unified=0 -- '*.swift' | rg '^\+[^+].*nonisolated\(unsafe\)' || true)"
if [[ -n "$new_unsafe" ]]; then
  printf '%s\n' "$new_unsafe" >&2
  printf 'FAIL: this change introduces a new nonisolated(unsafe) declaration\n' >&2
  exit 1
fi

new_forceful_operations="$(git diff --unified=0 -- '*.swift' \
  | rg '^\+[^+]' \
  | rg 'try!|as!' \
  | rg -v '^\+[[:space:]]*(//|/\*|\*)' || true)"
if [[ -n "$new_forceful_operations" ]]; then
  printf '%s\n' "$new_forceful_operations" >&2
  printf 'FAIL: this change introduces a new try! or as! operation\n' >&2
  exit 1
fi

# English: The V6 contract is the only active PT6 architecture/release gate.
# Español: El contrato V6 es la única puerta activa de arquitectura/lanzamiento de PT6.
# 中文：V6 contract 是 PT6 当前唯一生效的架构与发布门禁。
python3 Scripts/CI/validate_pt6_v6_contract.py

# English: Include Phase P cache, MainActor-heavy-work, and extraction contracts in the normal quality gate.
# Español: Incluye los contratos de caché, trabajo pesado de MainActor y extracción de la Fase P en la puerta normal.
# 中文：将 Phase P 的缓存、MainActor 重活和文件拆分契约纳入常规质量门禁。
bash Scripts/validate_p2_performance_closure.sh
bash Scripts/validate_network_security.sh
bash Scripts/validate_515_media.sh
bash Scripts/validate_516_permission.sh
bash Scripts/validate_517_ui.sh
bash Scripts/validate_search_5_18_1.sh

printf 'PASS: Swift 6 safety scans\n'
