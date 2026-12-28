# frozen_string_literal: true

require_relative "lib/rake/cross/compiler/version"

Gem::Specification.new do |spec|
  spec.name = "rake-cross-compiler"
  spec.version = Rake::Cross::Compiler::VERSION
  spec.authors = ["Marco Roth"]
  spec.email = ["marco.roth@intergga.ch"]

  spec.summary = "Cross-compile Ruby native extensions using Zig"
  spec.description = "A lightweight alternative to rake-compiler-dock that uses Zig's cross-compilation capabilities instead of Docker containers. Cross-compile your Ruby gems for Linux, macOS, and Windows from any platform."
  spec.homepage = "https://github.com/marcoroth/rake-cross-compiler"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/marcoroth/rake-cross-compiler"
  spec.metadata["changelog_uri"] = "https://github.com/marcoroth/rake-cross-compiler/releases"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir[
    "rake-cross-compiler.gemspec",
    "Rakefile",
    "README.md",
    "LICENSE.txt",
    "lib/**/*.rb",
    "sig/**/*.rbs",
    "vendor/**/*"
  ]
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |file| File.basename(file) }
  spec.require_paths = ["lib"]

  spec.add_dependency "rake", ">= 13.0"
end
