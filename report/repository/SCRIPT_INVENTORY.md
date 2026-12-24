<!-- AUTO-GENERATED FILE. DO NOT EDIT.
Generator: Scripts/Governance/audit_repository.py
Source revision: 4eb621ff583cb9ffb6f12a5a605ef81a31e18888 -->
# Script Inventory

- Version: `6.0.0`
- Records: `244`

| path | language | category | status | action | consumers |
| --- | --- | --- | --- | --- | --- |
| Package.swift | swift | ptools-script-audit | ACTIVE | KEEP | .github/workflows/pt-tabbar-adaptive.yml, .github/workflows/spm-full-module-matrix.yml, CHANGELOG.md, Data/pt6-p0-baseline.json, Data/pt6-p0-status.json, Data/pt6-p1-status.json, Data/pt6-v5-baseline.json, Data/pt6-v5-status.json … |
| Scripts/CI/audit_layout.py | py | CI | ACTIVE | KEEP | Scripts/CI/run_ptlayout_performance_tests.sh, Scripts/CI/validate_ptlayout_release.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml, docs/guides/PTLAYOUT_MIGRATION_CHECKLIST.md |
| Scripts/CI/audit_ptlayout_crash_safety.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/CI/audit_ptlayout_dependencies.py | py | CI | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/CI/audit_ptlayout_dsl_coverage.py | py | CI | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/CI/audit_ptlayout_migration.py | py | CI | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/CI/audit_spm_api_surface.py | py | CI | ACTIVE | KEEP | Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/CI/audit_spm_conditional_compilation.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/guides/SPM_COCOAPODS_PARITY_GUIDE.md, docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md |
| Scripts/CI/audit_spm_resources.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md |
| Scripts/CI/audit_spm_symbol_ownership.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_quality_scans.sh, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml, docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md |
| Scripts/CI/audit_spm_target_graph.py | py | CI | ACTIVE | KEEP | Scripts/CI/build_spm_consumer_matrix.sh, Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_quality_scans.sh, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml, docs/guides/SPM_PRODUCT_MODULE_IMPORT_MATRIX.md |
| Scripts/CI/build_spm_consumer_matrix.sh | sh | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v5-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/run_spm_onepass_audit.sh, Scripts/CI/validate_pt6_consumer_release_contract.py, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_CONSUMER_RELEASE_AUDIT.md, docs/_meta/scripts.yml … |
| Scripts/CI/capture_pt6_p0_baseline.py | py | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/capture_pt6_v5_baseline.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, docs/_meta/scripts.yml |
| Scripts/CI/check_devicekit_removed.sh | sh | CI | ACTIVE | KEEP | Scripts/validate_build_entries.sh, docs/_meta/scripts.yml, docs/audits/DEVICEKIT_USAGE_AUDIT.md |
| Scripts/CI/check_example_source_ownership.rb | rb | CI | ACTIVE | KEEP | Scripts/validate_build_entries.sh, docs/_meta/scripts.yml, docs/audits/SIMULATOR_BUILD_BASELINE.md |
| Scripts/CI/check_instructions_architecture.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/audits/INSTRUCTIONS_USAGE_AUDIT.md |
| Scripts/CI/check_instructions_removed.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/audits/INSTRUCTIONS_USAGE_AUDIT.md |
| Scripts/CI/check_jx_paging_removed.sh | sh | CI | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/audits/JX_PAGING_SEGMENTED_USAGE_AUDIT.md |
| Scripts/CI/check_notification_banner_removed.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/check_overlay_architecture.sh | sh | CI | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/CI/check_p0_platform_modules.sh | sh | CI | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/architecture/PTOOLS_PLATFORM_INFRASTRUCTURE.md |
| Scripts/CI/check_p1_advanced_modules.sh | sh | CI | ACTIVE | KEEP | Scripts/validate_build_entries.sh, Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/migration/YD1688_PTools_SPM_Parity_Plan.md |
| Scripts/CI/check_p2_modern_modules.sh | sh | CI | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, Scripts/validate_build_entries.sh, Scripts/validate_package_tests_docs.sh, Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/guides/PTOOLS_P2_MODERN_EXTENSIONS.md |
| Scripts/CI/check_popovers_removed.sh | sh | CI | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/CI/check_repository_governance.sh | sh | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, Scripts/CI/run_pt6_p0_gates.py, Scripts/Docs/audit_docs.py, docs/_meta/scripts.yml, docs/guides/PTOOLS_5_56_2_CLOSURE.md, docs/maintainers/TEST_GOVERNANCE.md, docs/maintenance/DOCUMENTATION_AND_ASSET_GOVERNANCE.md |
| Scripts/CI/check_yd1688_spm_products.py | py | CI | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml, docs/migration/YD1688_PTools_SPM_Parity_Plan.md |
| Scripts/CI/classify_pt6_matrix_gate.py | py | CI | ACTIVE | KEEP | .github/workflows/spm-full-module-matrix.yml, Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, docs/_meta/scripts.yml |
| Scripts/CI/final_pt6_v6_scan.py | py | CI | ACTIVE | KEEP | Data/pt6-v6-status.json, docs/PT6/PT6_V6_EVIDENCE_INDEX.md, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_api_diff_evidence.py | py | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, Data/pt6-p0-status.json, Data/pt6-v5-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/quality_gate.sh, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_documentation_gate.py, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_close_audit.py | py | CI | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, docs/PT6/PT6_CLOSE_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_docs_path_migration.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/run_pt6_p0_gates.py, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_p0_status.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Scripts/CI/validate_pt6_documentation_gate.py, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_p1_architecture_evidence.py | py | CI | ACTIVE | KEEP | Data/pt6-p1-status.json, Scripts/CI/run_pt6_p1_gates.py, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_p1_status.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_pt6_p1_contract.py, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_v3_status.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/validate_pt6_documentation_gate.py, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_v5_status.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_v6_baseline.py | py | CI | ACTIVE | KEEP | Data/pt6-v6-status.json, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_v6_module_parity.py | py | CI | ACTIVE | KEEP | Data/pt6-v6-status.json, Scripts/Governance/generate_all_current_reports.sh, docs/_meta/scripts.yml |
| Scripts/CI/generate_pt6_v6_status.py | py | CI | ACTIVE | KEEP | Data/pt6-v6-status.json, docs/_meta/scripts.yml |
| Scripts/CI/generate_spm_consumer_fixtures.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, Scripts/CI/build_spm_consumer_matrix.sh, Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_quality_scans.sh, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md … |
| Scripts/CI/generate_spm_consumer_host.rb | rb | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v6-status.json, Scripts/CI/build_spm_consumer_matrix.sh, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/run_spm_onepass_audit.sh, docs/_meta/scripts.yml |
| Scripts/CI/generate_spm_onepass_reports.py | py | CI | ACTIVE | KEEP | Scripts/CI/run_spm_onepass_audit.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/CI/merge_spm_diagnostics.py | py | CI | ACTIVE | KEEP | Scripts/CI/run_spm_onepass_audit.sh, docs/_meta/scripts.yml |
| Scripts/CI/migrate_example_to_local_spm.rb | rb | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/normalize_docs_case.sh | sh | CI | ACTIVE | KEEP | Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, docs/_meta/scripts.yml |
| Scripts/CI/prepare_demo_host_dependencies.sh | sh | CI | ACTIVE | KEEP | .github/workflows/quality.yml, docs/_meta/scripts.yml |
| Scripts/CI/prepare_quality_environment.sh | sh | CI | ACTIVE | KEEP | .github/workflows/pt-tabbar-adaptive.yml, .github/workflows/quality.yml, docs/_meta/scripts.yml |
| Scripts/CI/pt6_swiftpm.py | py | CI | ACTIVE | KEEP | docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/pt6_swiftpm_env.sh | sh | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, .github/workflows/quality.yml, Data/pt6-p1-status.json, Scripts/CI/build_spm_consumer_matrix.sh, Scripts/CI/run_pt6_p1_gates.py, Scripts/CI/run_pt6_p1_security_xctest.sh, Scripts/CI/run_ptlayout_typecheck.sh, Scripts/CI/run_spm_onepass_audit.sh … |
| Scripts/CI/pt6_v5_catalog.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-baseline.json, docs/_meta/scripts.yml |
| Scripts/CI/pt6_v6_catalog.py | py | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/quality_gate.sh | sh | CI | ACTIVE | KEEP | .github/workflows/quality.yml, Data/pt6-p0-status.json, Data/pt6-v6-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/quality_gates.yml, Scripts/ptools.py, Scripts/registry.yml, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md … |
| Scripts/CI/run_pt6_p0_gates.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v5-baseline.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/validate_pt6_documentation_gate.py, docs/_meta/scripts.yml |
| Scripts/CI/run_pt6_p1_gates.py | py | CI | ACTIVE | KEEP | Data/pt6-p1-status.json, Data/pt6-v5-baseline.json, Scripts/CI/generate_pt6_p1_status.py, Scripts/CI/validate_pt6_p1_contract.py, docs/PT6/PT6_P1_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/run_pt6_p1_security_xctest.sh | sh | CI | ACTIVE | KEEP | Data/pt6-p1-status.json, Scripts/CI/run_pt6_p1_gates.py, docs/_meta/scripts.yml |
| Scripts/CI/run_ptlayout_differential_tests.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/guides/PTLAYOUT_MIGRATION_CHECKLIST.md |
| Scripts/CI/run_ptlayout_performance_tests.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/run_ptlayout_typecheck.sh | sh | CI | ACTIVE | KEEP | Scripts/CI/run_ptlayout_differential_tests.sh, Scripts/CI/validate_ptlayout_release.sh, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/run_ptlayout_visual_regression.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/run_spm_onepass_audit.sh | sh | CI | ACTIVE | KEEP | .github/workflows/spm-full-module-matrix.yml, Data/pt6-p0-status.json, Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, Scripts/CI/generate_pt6_p0_status.py, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md … |
| Scripts/CI/run_swift6_foundation_audit.sh | sh | CI | ACTIVE | KEEP | docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_SWIFT6_CONCURRENCY_MATRIX.md, docs/_meta/scripts.yml |
| Scripts/CI/test_spm_report_roundtrip.sh | sh | CI | ACTIVE | KEEP | .github/workflows/spm-full-module-matrix.yml, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_CONSUMER_RELEASE_AUDIT.md, docs/_meta/scripts.yml |
| Scripts/CI/test_tabbar_dynamic.sh | sh | CI | ACTIVE | KEEP | .github/workflows/pt-tabbar-adaptive.yml, Scripts/CI/quality_gate.sh, Scripts/registry.yml, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml, docs/guides/PT_TABBAR_ADAPTIVE_001_100.md |
| Scripts/CI/validate_layout_api_contract.py | py | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/validate_layout_demo_catalog.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_ptlayout_release.sh, docs/_meta/scripts.yml |
| Scripts/CI/validate_layout_migration_coverage.py | py | CI | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/CI/validate_layout_negative_fixtures.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_ptlayout_release.sh, docs/_meta/scripts.yml, docs/guides/PTLAYOUT_MIGRATION_CHECKLIST.md |
| Scripts/CI/validate_layout_no_snapkit_dependency.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_ptlayout_release.sh, docs/_meta/scripts.yml |
| Scripts/CI/validate_layout_source_ownership.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_ptlayout_release.sh, docs/_meta/scripts.yml |
| Scripts/CI/validate_p1_ios_targets.sh | sh | CI | ACTIVE | KEEP | Scripts/CI/run_pt6_p1_gates.py, Scripts/CI/validate_pt6_p1_contract.py, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_api_diff_contract.py | py | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, .github/workflows/spm-full-module-matrix.yml, Data/pt6-v5-status.json, Scripts/CI/final_pt6_v6_scan.py, Scripts/CI/quality_gates.yml, Scripts/CI/run_pt6_p0_gates.py, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md … |
| Scripts/CI/validate_pt6_consumer_negative_contract.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_consumer_release_contract.py, Scripts/CI/validate_pt6_p0_contract.py, docs/PT6/PT6_V5_HOST_APP_MIGRATION.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_consumer_release_contract.py | py | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, .github/workflows/spm-full-module-matrix.yml, Data/pt6-p0-status.json, Data/pt6-v5-baseline.json, Scripts/CI/final_pt6_v6_scan.py, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/quality_gates.yml, Scripts/CI/run_pt6_p0_gates.py … |
| Scripts/CI/validate_pt6_demo_direct_dependencies.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v6-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/quality_gate.sh, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_consumer_release_contract.py, Scripts/CI/validate_pt6_documentation_gate.py, Scripts/CI/validate_pt6_p0_contract.py … |
| Scripts/CI/validate_pt6_docs_path_case.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v5-status.json, Scripts/CI/final_pt6_v6_scan.py, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_documentation_gate.py, Scripts/CI/validate_pt6_p0_contract.py, Scripts/CI/validate_pt6_v6_contract.py … |
| Scripts/CI/validate_pt6_documentation_gate.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v5-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/run_pt6_p0_gates.py, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md, docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md … |
| Scripts/CI/validate_pt6_high_frequency.py | py | CI | ACTIVE | KEEP | Scripts/CI/run_pt6_p0_gates.py, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_HIGH_FREQUENCY_AUDIT.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_host_migration_packet.py | py | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, Data/pt6-v5-status.json, Scripts/CI/run_pt6_p0_gates.py, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_RC_READINESS.md, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_V5_HOST_APP_MIGRATION.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_p0_contract.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v5-status.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_documentation_gate.py, docs/PT6/PT6_V5_001_144_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_p1_contract.py | py | CI | ACTIVE | KEEP | Data/pt6-p1-status.json, Data/pt6-v6-status.json, Scripts/CI/run_pt6_p1_gates.py, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_platform_matrix.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, docs/PT6/PT6_V5_001_144_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_privacy_contract.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v6-status.json, Scripts/CI/final_pt6_v6_scan.py, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_v6_contract.py, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md … |
| Scripts/CI/validate_pt6_public_api_identity.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_rc_readiness.py | py | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, Data/pt6-v5-status.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_RC_READINESS.md, docs/PT6/PT6_V5_HOST_APP_MIGRATION.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_v3_contract.py | py | CI | ACTIVE | KEEP | Data/pt6-p0-status.json, Data/pt6-v3-status.json, Data/pt6-v5-baseline.json, Scripts/CI/generate_pt6_p0_status.py, Scripts/CI/generate_pt6_v3_status.py, Scripts/CI/run_pt6_p0_gates.py, Scripts/CI/validate_pt6_documentation_gate.py, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md … |
| Scripts/CI/validate_pt6_v5_final_gate.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, docs/PT6/PT6_V5_HOST_APP_MIGRATION.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_pt6_v6_contract.py | py | CI | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, .github/workflows/spm-full-module-matrix.yml, Data/pt6-v6-status.json, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/CI/validate_pt6_consumer_release_contract.py, Scripts/registry.yml, Scripts/validate_quality_scans.sh … |
| Scripts/CI/validate_pt6_xcode_toolchain.sh | sh | CI | ACTIVE | KEEP | .github/workflows/spm-full-module-matrix.yml, Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_CONSUMER_RELEASE_AUDIT.md, docs/PT6/PT6_V5_001_144_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/CI/validate_ptlayout_migration_scope.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_ptlayout_release.sh, docs/_meta/scripts.yml |
| Scripts/CI/validate_ptlayout_release.sh | sh | CI | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/guides/PTLAYOUT_MIGRATION_CHECKLIST.md |
| Scripts/CI/validate_ptlayout_runtime_release_gate.py | py | CI | ACTIVE | KEEP | Scripts/CI/validate_ptlayout_release.sh, docs/_meta/scripts.yml |
| Scripts/CI/validate_spm_release_gate.py | py | CI | ACTIVE | KEEP | .github/workflows/spm-full-module-matrix.yml, Scripts/CI/validate_pt6_consumer_release_contract.py, Scripts/CI/validate_ptlayout_release.sh, Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/guides/SPM_COCOAPODS_PARITY_GUIDE.md |
| Scripts/CI/validate_swift6_contract.py | py | CI | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/run_swift6_foundation_audit.sh, docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_SWIFT6_CONCURRENCY_MATRIX.md, docs/_meta/scripts.yml |
| Scripts/CI/verify_studio_native_targets.sh | sh | CI | ACTIVE | KEEP | .github/workflows/quality.yml, docs/_meta/scripts.yml, docs/debug/STUDIO_PR56_PR60_RC_GATE.md |
| Scripts/CI/version_facts.rb | rb | CI | ACTIVE | KEEP | Scripts/CI/generate_pt6_api_diff_evidence.py, Scripts/validate_api_baseline.sh, Scripts/validate_document_versions.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/Device/check_unknown_identifiers.py | py | Device | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Device/diff_device_catalog.py | py | Device | ACTIVE | KEEP | .github/workflows/device-catalog-watch.yml, docs/_meta/scripts.yml, docs/maintenance/DEVICE_CATALOG_MAINTENANCE.md |
| Scripts/Device/generate_device_catalog.py | py | Device | ACTIVE | KEEP | PooToolsSource/PToolsDevice/Generated/PTAppleTVCatalog.generated.swift, PooToolsSource/PToolsDevice/Generated/PTAppleVisionCatalog.generated.swift, PooToolsSource/PToolsDevice/Generated/PTAppleWatchCatalog.generated.swift, PooToolsSource/PToolsDevice/Generated/PTDeviceIdentifierIndex.generated.swift, PooToolsSource/PToolsDevice/Generated/PTHomePodCatalog.generated.swift, PooToolsSource/PToolsDevice/Generated/PTMacCatalog.generated.swift, PooToolsSource/PToolsDevice/Generated/PTiPadCatalog.generated.swift, PooToolsSource/PToolsDevice/Generated/PTiPhoneCatalog.generated.swift … |
| Scripts/Device/update_device_catalog.py | py | Device | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Device/validate_device_catalog.py | py | Device | ACTIVE | KEEP | .github/workflows/device-catalog-watch.yml, Scripts/registry.yml, docs/_meta/scripts.yml, docs/maintenance/DEVICE_CATALOG_MAINTENANCE.md |
| Scripts/Docs/apply_cleanup.py | py | Docs | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, Scripts/ptools.py, Scripts/registry.yml, docs/_meta/scripts.yml |
| Scripts/Docs/audit_docs.py | py | Docs | ACTIVE | KEEP | .github/workflows/ptools-governance.yml, CHANGELOG.md, Data/pt6-p0-status.json, Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, Data/registry.yml, ROADMAP.md … |
| Scripts/Docs/test_version_source_stability.py | py | Docs | ACTIVE | KEEP | Scripts/registry.yml, docs/_meta/scripts.yml |
| Scripts/Example/generate_demo_registry.py | py | Example | ACTIVE | KEEP | Data/pt6-v5-baseline.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, docs/_meta/scripts.yml |
| Scripts/Example/validate_demo_coverage.py | py | Example | ACTIVE | KEEP | Data/pt6-v5-status.json, Data/registry.yml, Scripts/CI/final_pt6_v6_scan.py, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/CI/validate_pt6_documentation_gate.py, Scripts/Docs/audit_docs.py, Scripts/deprecated_6_authoritative_ledger.json … |
| Scripts/Font/collect-fonts.sh | sh | Font | ACTIVE | KEEP | Scripts/Font/update-font-catalog.sh, Scripts/registry.yml, docs/_meta/scripts.yml, docs/font/PTFONT_GUIDE.md |
| Scripts/Font/diff-font-catalog.py | py | Font | ACTIVE | KEEP | Scripts/Font/update-font-catalog.sh, Scripts/registry.yml, docs/_meta/scripts.yml |
| Scripts/Font/generate-font-catalog.py | py | Font | ACTIVE | KEEP | PooToolsSource/Font/Generated/PTFontCatalog.generated.swift, Scripts/Font/verify-generated-fonts.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/registry.yml, docs/_meta/scripts.yml, docs/font/PTFONT_GUIDE.md |
| Scripts/Font/update-font-catalog.sh | sh | Font | ACTIVE | KEEP | Scripts/registry.yml, docs/_meta/scripts.yml, docs/font/PTFONT_GUIDE.md |
| Scripts/Font/validate-font-catalog.py | py | Font | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/Font/verify-generated-fonts.sh, Scripts/registry.yml, docs/_meta/scripts.yml, docs/font/PTFONT_GUIDE.md |
| Scripts/Font/verify-generated-fonts.sh | sh | Font | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/registry.yml, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml, docs/font/PTFONT_GUIDE.md |
| Scripts/Governance/audit_data_assets.py | py | Governance | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Governance/audit_repository.py | py | Governance | ACTIVE | KEEP | Scripts/Docs/audit_docs.py, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/ptools.py, Scripts/registry.yml, docs/_meta/cleanup.yml, docs/_meta/scripts.yml |
| Scripts/Governance/audit_scripts.py | py | Governance | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Governance/audit_tests.py | py | Governance | ACTIVE | KEEP | Scripts/ptools.py, docs/_meta/scripts.yml |
| Scripts/Governance/compare_current_reports.rb | rb | Governance | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Tests/Governance/test_compare_current_reports.rb, docs/_meta/scripts.yml |
| Scripts/Governance/find_duplicates.py | py | Governance | ACTIVE | KEEP | Scripts/ptools.py, Scripts/registry.yml, docs/_meta/scripts.yml |
| Scripts/Governance/generate_all_current_reports.sh | sh | Governance | ACTIVE | KEEP | .github/workflows/quality.yml, .github/workflows/refresh-current-reports-pr46.yml, Data/pt6-v6-status.json, Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml, docs/debug/STUDIO_PR21_PR25_SPLIT_ACCEPTANCE.md, docs/debug/STUDIO_PR26_PR30_RELEASE_ACCEPTANCE.md, docs/debug/STUDIO_PR31_PR35_RELEASE_GATES.md … |
| Scripts/Governance/generate_concurrency_registry_v2.py | py | Governance | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Governance/generate_current_reports.rb | rb | Governance | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, docs/_meta/scripts.yml |
| Scripts/Governance/generate_deprecated_6_manifest.py | py | Governance | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Governance/generate_deprecated_audit.py | py | Governance | ACTIVE | KEEP | docs/PT6/PT6_DEPRECATED_001_100_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/Governance/generate_deprecated_freeze_manifest.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/Governance/generate_public_api_classification.py | py | Governance | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Governance/generate_runtime_validation_report.py | py | Governance | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/Governance/source_inputs_digest.rb | rb | Governance | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Scripts/Governance/validate_current_reports.sh, Scripts/report_runtime_safety.sh, docs/_meta/scripts.yml |
| Scripts/Governance/validate_cache_governance.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/Governance/validate_concurrency_registry.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml, docs/architecture/PTOOLS_5_60_CONCURRENCY_AUDIT.md |
| Scripts/Governance/validate_current_reports.sh | sh | Governance | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml |
| Scripts/Governance/validate_dependency_freeze.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_audit.py | py | Governance | ACTIVE | KEEP | Scripts/Governance/generate_deprecated_audit.py, docs/PT6/PT6_DEPRECATED_001_100_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_d02_naming.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_DEPRECATED_001_100_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DEPRECATED_D02_NAMING.md, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_d03_types_products.py | py | Governance | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_DEPRECATED_001_100_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DEPRECATED_D03_TYPES_PRODUCTS.md, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_d04_network_security.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/deprecated_6_authoritative_ledger.json, docs/PT6/PT6_DEPRECATED_001_100_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DEPRECATED_D04_NETWORK_SECURITY.md, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_d05_scene_ownership.py | py | Governance | ACTIVE | KEEP | docs/PT6/PT6_DEPRECATED_001_100_IMPLEMENTATION_STATUS.md, docs/PT6/PT6_DEPRECATED_D05_SCENE_OWNERSHIP.md, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_freeze.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/Governance/validate_deprecated_manifest.py | py | Governance | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/Governance/validate_haptic_backend.py | py | Governance | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml |
| Scripts/Governance/validate_lifecycle_resources.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/Governance/validate_module_freeze.py | py | Governance | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml |
| Scripts/Governance/validate_public_api_freeze.py | py | Governance | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml |
| Scripts/Governance/validate_ui_singleton_ownership.py | py | Governance | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml, docs/architecture/PTOOLS_5_60_UI_OWNERSHIP.md |
| Scripts/MessageKitCoreChecks.swift | swift | Scripts | ACTIVE | KEEP | Scripts/check_messagekit_core.sh, Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml |
| Scripts/Migration/cleanup_example_source_membership.rb | rb | Migration | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/PTModel/benchmark_models.swift | swift | PTModel | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml, docs/model/PTMODEL_GUIDE.md |
| Scripts/PTModel/run_benchmarks.sh | sh | PTModel | ACTIVE | KEEP | CHANGELOG.md, docs/_meta/scripts.yml, docs/model/PTMODEL_BENCHMARKS_5_58.md, docs/model/PTMODEL_GUIDE.md |
| Scripts/Privacy/validate_privacy_accessed_api.sh | sh | Privacy | ACTIVE | KEEP | Scripts/CI/validate_pt6_privacy_contract.py, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/ptools.py, Scripts/registry.yml, docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md, docs/_meta/scripts.yml |
| Scripts/Symbols/symbol-diff.sh | sh | Symbols | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/architecture/PTOOLS_SYMBOL_GUIDELINES.md, docs/reports/SYMBOL_CATALOG_DIFF.md |
| Scripts/Symbols/update-symbols.sh | sh | Symbols | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/architecture/PTOOLS_SYMBOL_GUIDELINES.md |
| Scripts/Symbols/verify-generated-symbols.sh | sh | Symbols | ACTIVE | KEEP | Scripts/validate_symbols.sh, docs/_meta/scripts.yml, docs/architecture/PTOOLS_SYMBOL_GUIDELINES.md, docs/audits/SAFESFSYMBOLS_USAGE_AUDIT.md |
| Scripts/audit_duo_uikit_coverage.py | py | Scripts | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_duo_adaptive_bars.sh, docs/_meta/scripts.yml, docs/guides/PTIPHONE_DUO_ADAPTIVE_BARS.md |
| Scripts/check_messagekit_core.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/compare_public_api.rb | rb | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/generate_pt6_api_diff_evidence.py, Scripts/validate_api_baseline.sh, api-baseline/README.md, docs/_meta/scripts.yml |
| Scripts/generate_dependency_matrix.rb | rb | Scripts | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml, docs/architecture/DEPENDENCY_MATRIX.md |
| Scripts/generate_package_matrix.rb | rb | Scripts | ACTIVE | KEEP | Scripts/deprecated_6_authoritative_ledger.json, docs/_meta/scripts.yml, docs/architecture/PACKAGE_MATRIX.md |
| Scripts/pt_acknowledgements_build.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-v6-status.json, README.md, docs/_meta/scripts.yml, docs/guides/PTACKNOWLEDGEMENTS_GUIDE.md |
| Scripts/ptools.py | py | Scripts | ACTIVE | KEEP | Scripts/Docs/audit_docs.py, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/registry.yml, docs/_meta/scripts.yml, docs/maintainers/TEST_GOVERNANCE.md, docs/maintenance/DOCUMENTATION_AND_ASSET_GOVERNANCE.md |
| Scripts/quality.sh | sh | Scripts | ACTIVE | KEEP | Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, docs/_meta/scripts.yml, docs/maintainers/QUALITY.md, docs/maintainers/RELEASE.md |
| Scripts/report_accessibility.rb | rb | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/report_cache_inventory.rb | rb | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_p2_performance_closure.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/report_concurrency.rb | rb | Scripts | ACTIVE | KEEP | Scripts/CI/run_swift6_foundation_audit.sh, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/report_current_summaries.rb | rb | Scripts | ACTIVE | KEEP | Data/pt6-v6-status.json, Scripts/Governance/generate_all_current_reports.sh, Scripts/deprecated_6_authoritative_ledger.json, Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/report_duplicate_entries.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/report_mainactor_heavy_work.rb | rb | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_p2_performance_closure.sh, docs/_meta/scripts.yml |
| Scripts/report_public_api.rb | rb | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, api-baseline/5.18.2/public_api.json, api-baseline/5.35.0/public_api.json … |
| Scripts/report_runtime_safety.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_runtime_safety_release.sh, docs/_meta/scripts.yml, docs/migrations/5.61_RUNTIME_SAFETY.md |
| Scripts/report_semantic_capability_ownership.sh | sh | Scripts | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_quality_scans.sh, Scripts/validate_runtime_safety_release.sh, docs/_meta/scripts.yml |
| Scripts/report_sendable_exceptions.rb | rb | Scripts | ACTIVE | KEEP | Scripts/CI/run_swift6_foundation_audit.sh, Scripts/Governance/generate_all_current_reports.sh, Scripts/ptools.py, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/report_singletons.rb | rb | Scripts | ACTIVE | KEEP | Scripts/Governance/__pycache__/audit_repository.cpython-312.pyc, Scripts/Governance/audit_repository.py, Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_lifecycle.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/report_spm_dependency_graph.rb | rb | Scripts | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Scripts/ptools.py, Scripts/validate_dependency_direction.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_acknowledgements.sh | sh | Scripts | ACTIVE | KEEP | README.md, docs/_meta/scripts.yml, docs/guides/PTACKNOWLEDGEMENTS_GUIDE.md |
| Scripts/validate_api_baseline.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_package_tests_docs.sh, api-baseline/README.md, docs/_meta/scripts.yml |
| Scripts/validate_application_infrastructure.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/guides/PTOOLS_APPLICATION_INFRASTRUCTURE_5_62.md |
| Scripts/validate_attributedstring_absorption.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_auth.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_backflow.sh | sh | Scripts | ACTIVE | KEEP | docs/Backflow202612/V2_1_ReleaseCandidate.md, docs/_meta/scripts.yml |
| Scripts/validate_bluetooth_isolated.sh | sh | Scripts | ACTIVE | KEEP | .github/workflows/bluetooth-isolated.yml, docs/_meta/scripts.yml |
| Scripts/validate_branch_dependencies.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_build_entries.sh | sh | Scripts | ACTIVE | KEEP | .github/workflows/pt-tabbar-adaptive.yml, ROADMAP.md, Scripts/CI/quality_gate.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml, docs/guides/PT_TABBAR_ADAPTIVE_001_100.md, docs/guides/SPM_COCOAPODS_PARITY_GUIDE.md, docs/maintainers/MODULE_CHECKLIST.md … |
| Scripts/validate_concurrency.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/architecture/CONCURRENCY.md |
| Scripts/validate_core_boundary.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_build_entries.sh, Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/guides/PT_TABBAR_ADAPTIVE_001_100.md |
| Scripts/validate_core_source_contract.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_backflow.sh, Scripts/validate_build_entries.sh, docs/_meta/scripts.yml |
| Scripts/validate_database.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_debug_foundation.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_debug_instruments.sh | sh | Scripts | ACTIVE | KEEP | ROADMAP.md, Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/maintainers/QUALITY.md, docs/migration/YD1688_PTools_SPM_Parity_Plan.md |
| Scripts/validate_debug_studio_pr54.py | py | Scripts | ACTIVE | KEEP | .github/workflows/quality.yml, Data/pt6-v5-status.json, docs/_meta/scripts.yml, docs/debug/STUDIO_PR51_PR55_RELEASE_CANDIDATE.md, docs/debug/STUDIO_PR56_PR60_RC_GATE.md |
| Scripts/validate_debugnetwork.sh | sh | Scripts | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, docs/_meta/scripts.yml |
| Scripts/validate_dependencies.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_dependency_direction.sh | sh | Scripts | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_deprecated_inventory.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_migration.sh, Scripts/validate_package_tests_docs.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_docs.sh | sh | Scripts | ACTIVE | KEEP | ROADMAP.md, Scripts/CI/quality_gate.sh, Scripts/validate_migration.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/maintainers/QUALITY.md |
| Scripts/validate_document_versions.sh | sh | Scripts | ACTIVE | KEEP | ROADMAP.md, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/validate_migration.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/maintainers/QUALITY.md |
| Scripts/validate_duo_adaptive_bars.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/guides/PTIPHONE_DUO_ADAPTIVE_BARS.md |
| Scripts/validate_file_size_gate.sh | sh | Scripts | ACTIVE | KEEP | Scripts/Governance/generate_all_current_reports.sh, Scripts/ptools.py, Scripts/validate_p2_performance_closure.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_gcdwebserver_removal.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/audits/GCDWEBSERVER_USAGE_AUDIT.md |
| Scripts/validate_instruments.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml, docs/debug/STUDIO_PR16_PR20_MODULE_MIGRATION.md, docs/debug/STUDIO_PR21_PR25_SPLIT_ACCEPTANCE.md, docs/debug/STUDIO_PR26_PR30_RELEASE_ACCEPTANCE.md |
| Scripts/validate_integrity.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_lifecycle.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_localizations.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_logging_dependency_boundary.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/audits/COCOALUMBERJACK_USAGE_AUDIT.md, docs/dependencies/DEPENDENCY_POLICY.md, docs/guides/MIGRATION_5_22_LOGGING.md |
| Scripts/validate_logging_foundation.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_build_entries.sh, Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_logging_migration.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_map.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_media.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_migration.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_naming_debt.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_package_tests_docs.sh, docs/_meta/scripts.yml |
| Scripts/validate_network_security.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_observability.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_p1_architecture_closure.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-p1-status.json, Scripts/CI/generate_pt6_p1_status.py, Scripts/CI/run_pt6_p1_gates.py, docs/PT6/PT6_P1_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/validate_p1_dependency_supply_chain.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-p1-status.json, Data/pt6-v5-status.json, Data/pt6-v6-status.json, Scripts/CI/run_pt6_p1_gates.py, Scripts/validate_p1_architecture_closure.sh, docs/_meta/scripts.yml |
| Scripts/validate_p1_legacy_and_release_boundaries.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-p1-status.json, Scripts/CI/generate_pt6_p1_status.py, Scripts/CI/run_pt6_p1_gates.py, Scripts/CI/validate_pt6_p1_contract.py, docs/PT6/PT6_P1_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/validate_p1_performance_registry.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-p1-status.json, Data/pt6-v5-status.json, Scripts/CI/run_pt6_p1_gates.py, Scripts/validate_p1_architecture_closure.sh, Scripts/validate_p2_performance_closure.sh, docs/_meta/scripts.yml |
| Scripts/validate_p1_public_api_intent.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/CI/run_pt6_p1_gates.py, Scripts/validate_p1_architecture_closure.sh, docs/_meta/scripts.yml |
| Scripts/validate_p1_standalone_modules.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-p1-status.json, Data/pt6-v5-status.json, Scripts/CI/generate_pt6_p1_status.py, Scripts/CI/run_pt6_p1_gates.py, Scripts/validate_p1_architecture_closure.sh, docs/PT6/PT6_P1_001_060_IMPLEMENTATION_STATUS.md, docs/_meta/scripts.yml |
| Scripts/validate_p2_performance_closure.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-v5-status.json, Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_package_tests_docs.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/maintainers/QUALITY.md |
| Scripts/validate_permission.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_permission_source_contract.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_build_entries.sh, Scripts/validate_quality_scans.sh, Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_ptmodel_network.sh | sh | Scripts | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/registry.yml, docs/_meta/scripts.yml |
| Scripts/validate_quality_scans.sh | sh | Scripts | ACTIVE | KEEP | Data/pt6-v6-status.json, ROADMAP.md, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/validate_repository_contracts.sh, Scripts/validate_runtime_safety_release.sh, docs/Backflow202612/V2_1_ReleaseCandidate.md, docs/_meta/scripts.yml … |
| Scripts/validate_realtime.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_regression_harness.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_repository_contracts.sh, docs/_meta/scripts.yml |
| Scripts/validate_release.sh | sh | Scripts | ACTIVE | KEEP | .github/workflows/release-validation.yml, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/ptools.py, Scripts/registry.yml, docs/_meta/scripts.yml, docs/guides/SPM_COCOAPODS_PARITY_GUIDE.md |
| Scripts/validate_remote_configuration.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_repository_contracts.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_runtime_safety_release.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml, docs/migrations/5.61_RUNTIME_SAFETY.md |
| Scripts/validate_search.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_socketrocket_removal.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_splitview_demo.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_runtime_safety_release.sh, docs/_meta/scripts.yml |
| Scripts/validate_spm_distribution_contract.sh | sh | Scripts | ACTIVE | KEEP | .github/workflows/pt-tabbar-adaptive.yml, Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/Governance/generate_all_current_reports.sh, Scripts/ptools.py, Scripts/validate_quality_scans.sh, Scripts/validate_release.sh … |
| Scripts/validate_spm_module_contract.sh | sh | Scripts | ACTIVE | KEEP | .github/workflows/pt-tabbar-adaptive.yml, Data/pt6-v5-status.json, Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, Scripts/Governance/generate_all_current_reports.sh, Scripts/ptools.py, Scripts/validate_package_tests_docs.sh, Scripts/validate_quality_scans.sh … |
| Scripts/validate_storekit.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_swiftdate_removal.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_swifterswift_removal.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/dependencies/DEPENDENCY_POLICY.md |
| Scripts/validate_symbols.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/audits/SAFESFSYMBOLS_USAGE_AUDIT.md |
| Scripts/validate_sync.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_test_matrix.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_package_tests_docs.sh, docs/_meta/scripts.yml, docs/maintainers/TEST_MATRIX.md |
| Scripts/validate_transfer.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_ui_components.sh | sh | Scripts | ACTIVE | KEEP | ROADMAP.md, Scripts/validate_quality_scans.sh, Scripts/validate_release.sh, docs/_meta/scripts.yml, docs/guides/MODULES.md, docs/maintainers/QUALITY.md, docs/ui/UI_COMPONENTS_5_17.md |
| Scripts/validate_ui_contract.sh | sh | Scripts | ACTIVE | KEEP | Scripts/validate_quality_scans.sh, docs/_meta/scripts.yml |
| Scripts/validate_web.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_webbridge.sh | sh | Scripts | ACTIVE | KEEP | docs/_meta/scripts.yml |
| Scripts/validate_xcode_source_warnings.sh | sh | Scripts | ACTIVE | KEEP | Scripts/CI/quality_gate.sh, Scripts/CI/quality_gates.yml, docs/_meta/scripts.yml |
