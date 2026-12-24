#!/usr/bin/env ruby

require "json"
require "fileutils"
require "time"

repo_root = File.expand_path("..", __dir__)
source_root = File.join(repo_root, "PooToolsSource")
report_dir = ENV.fetch("PTOOLS_REPORT_DIR", File.join(repo_root, "report", "current"))
FileUtils.mkdir_p(report_dir)

pattern = /^\s*(?:(?:@[A-Za-z_][A-Za-z0-9_]*(?:\([^)]*\))?)\s*)*(public|open)\s+(?:(?:final|nonisolated)\s+)*(class|struct|enum|protocol|actor|func|init|var|let|typealias|subscript)\b/
declarations = []

# English: Keep API identity attached to the source module and enclosing type.
# File paths remain in the report for provenance, but moving a declaration between
# files must not make it look like a different public symbol.
# Español: Mantiene la identidad de API vinculada al módulo y al tipo envolvente.
# 中文：公开 API 身份绑定到源模块和外层类型，移动源文件不应伪造符号删除。
def brace_delta(line)
  sanitized = line.gsub(/"(?:\\.|[^"\\])*"/, "").sub(%r{//.*}, "")
  sanitized.count("{") - sanitized.count("}")
end

def enclosing_type_paths(lines)
  depth = 0
  stack = []
  pending = nil
  paths = []

  lines.each do |line|
    while stack.any? && depth <= stack.last[:depth]
      stack.pop
    end
    if pending && line.include?("{")
      stack << { name: pending, depth: depth }
      pending = nil
    end
    paths << stack.map { |entry| entry[:name] }.join(".")

    type_match = line.match(/\b(?:class|struct|enum|protocol|actor)\s+([A-Za-z_][A-Za-z0-9_]*)/) ||
                 line.match(/\bextension\s+([A-Za-z_][A-Za-z0-9_.]*)/)
    if type_match
      name = type_match[1]
      if line.include?("{")
        stack << { name: name, depth: depth }
      else
        pending = name
      end
    end
    depth = [depth + brace_delta(line), 0].max
  end
  paths
end

# English: Join multiline function signatures before comparison so formatting cannot look like an API removal.
# Español: Une las firmas de funciones multilínea antes de compararlas para que el formato no parezca una eliminación.
# 中文：比较前合并多行函数签名，避免仅因换行格式被误判为 API 删除。
Dir.glob(File.join(source_root, "**", "*.swift")).sort.each do |file|
  relative = file.delete_prefix("#{repo_root}/")
  lines = File.readlines(file)
  type_paths = enclosing_type_paths(lines)
  module_name = relative.split("/")[1] || "PooToolsSource"
  index = 0
  while index < lines.length
    line = lines[index]
    match = line.match(pattern)
    unless match
      index += 1
      next
    end

    declaration_lines = [line.strip]
    if %w[func init subscript].include?(match[2])
      parenthesis_depth = line.count("(") - line.count(")")
      while parenthesis_depth.positive? && index + 1 < lines.length
        index += 1
        continuation = lines[index].strip
        declaration_lines << continuation
        parenthesis_depth += continuation.count("(") - continuation.count(")")
      end
    end

    declaration = declaration_lines.join(" ").gsub(/\s+/, " ")
    signature = declaration.sub(/[\{;].*$/, "").strip
    type_path = type_paths[index] || ""
    declarations << {
      "key" => [relative, match[1], match[2], signature].join("|"),
      "module" => module_name,
      "type_path" => type_path,
      "api_identity" => [module_name, type_path, match[1], match[2], signature].join("|"),
      "path" => relative,
      "line" => index + 1,
      "access" => match[1],
      "kind" => match[2],
      "declaration" => declaration
    }

    index += 1
  end
end

payload = {
  "schema_version" => 2,
  "baseline" => "current source inventory",
  "abi_claim" => false,
  "generated_from" => "PooToolsSource/**/*.swift",
  "generator" => "Scripts/report_public_api.rb",
  "source_revision" => `git -C "#{repo_root}" rev-parse HEAD`.strip,
  "generated_at" => Time.now.utc.iso8601,
  "declarations" => declarations
}

json = JSON.pretty_generate(payload) + "\n"
FileUtils.mkdir_p(report_dir)
File.write(File.join(report_dir, "public_api.json"), json)

markdown = []
markdown << "<!--"
markdown << "AUTO-GENERATED FILE."
markdown << "DO NOT EDIT MANUALLY."
markdown << ""
markdown << "Generator: #{payload["generator"]}"
markdown << "Source revision: #{payload["source_revision"]}"
markdown << "Generated at: #{payload["generated_at"]}"
markdown << "-->"
markdown << ""
markdown << "# PTools 当前公开 API 清单"
markdown << ""
markdown << "本报告由 Scripts/report_public_api.rb 生成，记录源码级声明，不宣称 ABI 稳定。"
markdown << ""
markdown << "| 模块 | 类型路径 | 位置 | 声明 |"
markdown << "| --- | --- | --- | --- |"
declarations.each do |entry|
  declaration = entry["declaration"].gsub("|", "\\|")
  owner = entry["type_path"].empty? ? "(module)" : entry["type_path"]
  markdown << "| #{entry["module"]} | #{owner} | #{entry["path"]}:#{entry["line"]} | #{declaration} |"
end
markdown << "| 无 | - | - | 无公开声明 |" if declarations.empty?
markdown << ""
markdown << "## 兼容规则"
markdown << ""
markdown << "- 5.x 只新增正确命名的 canonical API，不删除既有公开符号。"
markdown << "- 旧拼写入口只能作为薄包装器存在，并在迁移文档中登记。"
markdown << "- 6.0.0 删除前必须先通过 API 差异检查和宿主项目迁移验证。"
File.write(File.join(report_dir, "public_api.md"), markdown.join("\n") + "\n")
puts "Public API current report: declarations=#{declarations.length}"
