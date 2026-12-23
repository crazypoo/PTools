#!/usr/bin/env ruby

# English: Generate the current SwiftPM-only package matrix from the manifest report.
# Español: Genera la matriz actual solo de SwiftPM a partir del informe del manifiesto.
# 中文：根据当前 SwiftPM manifest 报告生成仅 SwiftPM 的包矩阵。

require "json"
require "open3"
require "time"

repo_root = File.expand_path("..", __dir__)
report_root = File.join(repo_root, "report", "current")
output_path = File.join(repo_root, "docs", "architecture", "PACKAGE_MATRIX.md")

spm = JSON.parse(File.read(File.join(report_root, "spm_dependency_graph.json")))
version = File.read(File.join(repo_root, "VERSION")).strip
revision = Open3.capture2("git", "rev-parse", "HEAD", chdir: repo_root).first.strip

products = spm.fetch("products", []).select { |product| product.fetch("type", {}).key?("library") }
rows = products.sort_by { |product| product.fetch("name") }.map do |product|
  [product.fetch("name"), "C", product.fetch("targets", []), "SwiftPM-only; maintained"]
end

legacy_rows = [
  ["Legacy Network spelling", "D", "PooToolsNetWork", "PooToolsNetwork", "Removed; use the canonical PooToolsNetwork module"],
  ["Removed IAP compatibility product", "D", "PooToolsIAP", "PToolsStoreKit", "Removed; use the canonical PToolsStoreKit product"],
  ["Removed Tabbar compatibility product", "D", "PooToolsTabbar", "ptools", "Removed; use the canonical aggregate product and tab bar APIs"],
  ["Removed Flag compatibility product", "D", "PooToolsFlag", "ptools", "Removed; use the canonical aggregate product"],
  ["Removed NotificationBanner compatibility product", "D", "PooToolsNotificationBanner", "PooToolsBanner", "Removed; use the canonical banner product"],
  ["Legacy typo compile flags", "D", "POOTOOLS_COCOAPODS and historical aliases", "—", "Removed from the 6.x SwiftPM-only line"]
]

markdown = []
markdown << "<!--"
markdown << "AUTO-GENERATED FILE."
markdown << "DO NOT EDIT MANUALLY."
markdown << ""
markdown << "Generator: Scripts/generate_package_matrix.rb"
markdown << "Source revision: #{revision}"
markdown << "Generated at: #{Time.now.utc.iso8601}"
markdown << "Version source: #{version}"
markdown << "-->"
markdown << ""
markdown << "# SwiftPM Package Matrix"
markdown << ""
markdown << "The current 6.x distribution is SwiftPM-only. Status C means a maintained SwiftPM product; status D records a removed historical compatibility entry."
markdown << ""
markdown << "| Product | Status | SwiftPM targets | 6.0 action |"
markdown << "| --- | --- | --- | --- |"
rows.each do |name, status, targets, action|
  target_text = targets.empty? ? "—" : targets.map { |value| "`#{value}`" }.join(" / ")
  markdown << "| `#{name}` | #{status} | #{target_text} | #{action} |"
end
markdown << ""
markdown << "## Removed compatibility entries"
markdown << ""
markdown << "| Entry | Status | Historical name | Current replacement | Migration |"
markdown << "| --- | --- | --- | --- | --- |"
legacy_rows.each do |name, status, historical_name, replacement, migration|
  markdown << "| `#{name}` | #{status} | `#{historical_name}` | `#{replacement}` | #{migration} |"
end
markdown << ""
markdown << "## Rules"
markdown << ""
markdown << "- New modules are added to `Package.swift` and verified by the SwiftPM module/distribution contracts."
markdown << "- PTools has no current Podspec, PTools CocoaPods declaration, or CocoaPods-only compile flag."
markdown << "- The Demo may retain third-party CocoaPods that are unrelated to PTools; that host exception is documented separately."
markdown << "- The matrix is generated from `report/current/spm_dependency_graph.json`; run `ruby Scripts/generate_package_matrix.rb` after changing package metadata."

File.write(output_path, markdown.join("\n") + "\n")
puts "Generated #{output_path}"
