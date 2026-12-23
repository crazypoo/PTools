#!/usr/bin/env ruby

# English: Generate a direct SwiftPM dependency matrix without expanding transitive dependencies.
# Español: Genera una matriz de dependencias directas de SwiftPM sin expandir dependencias transitivas.
# 中文：生成 SwiftPM 直接依赖矩阵，不展开传递依赖。

require "json"
require "open3"
require "time"

repo_root = File.expand_path("..", __dir__)
report_root = File.join(repo_root, "report", "current")
output_path = File.join(repo_root, "docs", "architecture", "DEPENDENCY_MATRIX.md")

spm = JSON.parse(File.read(File.join(report_root, "spm_dependency_graph.json")))
version = File.read(File.join(repo_root, "VERSION")).strip
revision = Open3.capture2("git", "rev-parse", "HEAD", chdir: repo_root).first.strip

targets = spm.fetch("targets", []).reject { |target| target["type"] == "test" }
rows = targets.sort_by { |target| target.fetch("name") }.map do |target|
  internal = target.fetch("internal_dependencies", []).map { |dependency| dependency.fetch("name") }.sort.uniq
  third_party = target.fetch("third_party_dependencies", []).map { |dependency| dependency.fetch("name") }.sort.uniq
  can_remove = third_party.empty? ? "No direct third-party dependency" : "Review before removal"
  decision = third_party.empty? ? "Keep; review direct drift" : "Keep behind the declared SwiftPM boundary"
  [target.fetch("name"), internal, third_party, can_remove, decision]
end

markdown = []
markdown << "<!--"
markdown << "AUTO-GENERATED FILE."
markdown << "DO NOT EDIT MANUALLY."
markdown << ""
markdown << "Generator: Scripts/generate_dependency_matrix.rb"
markdown << "Source revision: #{revision}"
markdown << "Generated at: #{Time.now.utc.iso8601}"
markdown << "Version source: #{version}"
markdown << "-->"
markdown << ""
markdown << "# SwiftPM Direct Dependency Matrix"
markdown << ""
markdown << "This matrix records direct dependencies from the current SwiftPM target graph only. Transitive dependencies remain owned by the resolved package graph."
markdown << ""
markdown << "| Target | Direct internal dependencies | Direct third-party dependencies | Can remove | 6.0 decision |"
markdown << "| --- | --- | --- | --- | --- |"
rows.each do |name, internal, third_party, can_remove, decision|
  internal_text = internal.empty? ? "—" : internal.map { |value| "`#{value}`" }.join(", ")
  third_party_text = third_party.empty? ? "—" : third_party.map { |value| "`#{value}`" }.join(", ")
  markdown << "| `#{name}` | #{internal_text} | #{third_party_text} | #{can_remove} | #{decision} |"
end
markdown << ""
markdown << "## Review rules"
markdown << ""
markdown << "- A dependency is removable only after public API, runtime behavior and consumer evidence are verified."
markdown << "- Third-party entries must not leak through new public API types."
markdown << "- This matrix intentionally has no PTools CocoaPods column because the 6.x distribution is SwiftPM-only."

File.write(output_path, markdown.join("\n") + "\n")
puts "Generated #{output_path}"
