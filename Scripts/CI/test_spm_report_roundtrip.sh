#!/usr/bin/env bash
# English: Verify that the SwiftPM report survives an upload/download-style round trip.
# Español: Verifica que el informe SwiftPM sobreviva a un round trip de subida/descarga.
# 中文：验证 SwiftPM 报告经过上传/下载式 round-trip 后仍能恢复到相同路径。

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
report_root="$repo_root/report"
roundtrip_dir="$(mktemp -d "${TMPDIR:-/tmp}/ptools-spm-report-roundtrip.XXXXXX")"
trap 'rm -rf "$roundtrip_dir"' EXIT

required_files=(
  "spm/onepass/environment.txt"
  "spm/onepass/manifest.json"
  "spm/onepass/product_import_map.json"
  "spm/onepass/summary.md"
  "spm/spm_product_matrix.csv"
)

for relative_path in "${required_files[@]}"; do
  if [[ ! -f "$report_root/$relative_path" ]]; then
    echo "FAIL: report is missing $relative_path" >&2
    exit 1
  fi
done

archive="$roundtrip_dir/report.tar"
mkdir -p "$roundtrip_dir/download/report"
tar -C "$report_root" -cf "$archive" .
tar -xf "$archive" -C "$roundtrip_dir/download/report"

for relative_path in "${required_files[@]}"; do
  if ! cmp -s "$report_root/$relative_path" "$roundtrip_dir/download/report/$relative_path"; then
    echo "FAIL: report changed after round trip: $relative_path" >&2
    exit 1
  fi
done

echo "PASS: SwiftPM report upload/download round trip preserves report/ paths"
