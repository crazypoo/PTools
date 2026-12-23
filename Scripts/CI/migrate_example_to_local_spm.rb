#!/usr/bin/env ruby

# PT6-CLOSE-011/012/017/020
# Add the repository-root Swift package to the existing Example host without
# changing the host's other third-party CocoaPods integration.

require "json"
require "pathname"
require "set"
require "xcodeproj"

root = Pathname.new(__dir__).join("../..").realpath
project_path = root.join("PooTools.xcodeproj")
project = Xcodeproj::Project.open(project_path.to_s)
target = project.targets.find { |candidate| candidate.name == "PooTools_Example" }
abort "FAIL: PooTools_Example target not found" unless target

package_reference = project.root_object.package_references.find do |reference|
  reference.isa == "XCLocalSwiftPackageReference" && reference.relative_path.to_s == "."
end
unless package_reference
  package_reference = project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
  package_reference.relative_path = "."
  project.root_object.package_references << package_reference
end

manifest = root.join("Package.swift").read
published_products = manifest.scan(/\.library\(name:\s*"([^"]+)"/).flatten.to_set
published_products << "ptools"

imports = root.join("PooTools").glob("**/*.swift").flat_map do |path|
  path.read.scan(/^import\s+([A-Za-z0-9_]+)/).flatten
end
imports.map! { |name| name == "PooTools" ? "ptools" : name }
required_products = imports.select { |name| published_products.include?(name) }.uniq.sort

existing = target.package_product_dependencies.each_with_object({}) do |dependency, result|
  result[dependency.product_name.to_s] = dependency
end

required_products.each do |product_name|
  next if existing.key?(product_name)

  dependency = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  dependency.package = package_reference
  dependency.product_name = product_name
  target.package_product_dependencies << dependency
end

project.save
puts "PASS: local package reference=."
puts "PASS: Example products=#{required_products.join(",")}" 
