#!/usr/bin/env bash

set -euo pipefail

# English: Gate the package, dependency, API, test, and documentation contracts across 5.x.
# Español: Protege los contratos de paquetes, dependencias, API, pruebas y documentación en 5.x.
# 中文：统一门禁 5.x 的包、依赖、API、测试和文档契约。

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"
source "$repo_root/Scripts/CI/pt6_swiftpm_env.sh"

version="$(tr -d '[:space:]' < VERSION)"
[[ "$version" =~ ^6\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || { printf 'FAIL: package/docs gate requires a 6.x SwiftPM VERSION, got %s\n' "$version" >&2; exit 1; }

required_files=(
  docs/architecture/PACKAGE_MATRIX.md
  docs/architecture/DEPENDENCY_MATRIX.md
  docs/maintainers/TEST_MATRIX.md
  docs/maintainers/MODULE_CHECKLIST.md
  api-baseline/README.md
  api-baseline/5.18.2/public_api.json
  Scripts/naming_debt_registry.json
)
for file in "${required_files[@]}"; do
  [[ -f "$file" ]] || { printf 'FAIL: package/docs required file is missing: %s\n' "$file" >&2; exit 1; }
done

for matrix in docs/architecture/PACKAGE_MATRIX.md docs/architecture/DEPENDENCY_MATRIX.md; do
  rg -q --fixed-strings "Version source: $version" "$matrix" \
    || { printf 'FAIL: matrix is not generated from VERSION: %s\n' "$matrix" >&2; exit 1; }
done
ruby - "docs/architecture/PACKAGE_MATRIX.md" <<'RUBY'
path = ARGV.fetch(0)
rows = File.readlines(path).map do |line|
  match = line.match(/^\| `[^`]+` \| ([A-F]) \|/)
  match && match[1]
end.compact
abort "FAIL: package matrix has no module rows" if rows.empty?
invalid = rows.reject { |status| ("A".."F").include?(status) }
abort "FAIL: package matrix contains an invalid status: #{invalid.inspect}" unless invalid.empty?
abort "FAIL: package matrix does not include a deprecated compatibility status D" unless rows.include?("D")
status_counts = rows.each_with_object(Hash.new(0)) { |status, counts| counts[status] += 1 }
puts "PASS: package matrix module statuses=#{status_counts.inspect}"
RUBY
rg -q --fixed-strings '| Target | Direct internal dependencies | Direct third-party dependencies | Can remove | 6.0 decision |' \
  docs/architecture/DEPENDENCY_MATRIX.md \
  || { printf 'FAIL: dependency matrix header is incomplete\n' >&2; exit 1; }

bash Scripts/validate_test_matrix.sh
bash Scripts/validate_naming_debt.sh
bash Scripts/validate_api_baseline.sh
bash Scripts/validate_deprecated_inventory.sh
pt6_swift_package dump-package >/dev/null
bash Scripts/validate_spm_module_contract.sh --check
bash Scripts/CI/check_p2_modern_modules.sh
git diff --check

printf 'PASS: PTools package / dependency / tests / docs contracts (%s)\n' "$version"
