#!/usr/bin/env ruby
# frozen_string_literal: true

# Extract Ruby headers from rake-compiler-dock Docker images
# Usage: ruby scripts/extract-ruby-headers.rb
#
# This script pulls rake-compiler-dock images and extracts the
# platform-specific Ruby headers (config.h) for vendoring, together with
# the common headers (ruby.h and friends) and the names of the symbols
# exported by each Ruby version.
#
# Reading the symbols needs LLVM's objdump, which is the default on macOS.
# Set OBJDUMP=llvm-objdump elsewhere.

require "English"
require "fileutils"
require "json"
require "tmpdir"

VENDOR_DIR = File.expand_path("../vendor/ruby-headers", __dir__)
COMMON_VENDOR_DIR = File.expand_path("../vendor/ruby-common-headers", __dir__)
SYMBOLS_VENDOR_DIR = File.expand_path("../vendor/ruby-symbols", __dir__)
OBJDUMP = ENV.fetch("OBJDUMP", "objdump")

# rake-compiler-dock image configurations
# See: https://github.com/rake-compiler/rake-compiler-dock
#
# Each platform has:
#   - image: the Docker image suffix (e.g., "x86_64-linux-gnu" -> ghcr.io/.../1.13.0-mri-x86_64-linux-gnu)
#   - install_dirs: possible directory names under /usr/local/rake-compiler/ruby/ (varies by Docker version)
#   - header_arch_dir: the arch-specific subdirectory name in include/ruby-X.Y.0/ containing config.h
#
PLATFORMS = {
  "x86_64-linux-gnu" => {
    image: "x86_64-linux-gnu",
    install_dirs: ["x86_64-linux-gnu", "x86_64-redhat-linux-gnu"],
    header_arch_dir: "x86_64-linux-gnu"
  },
  "aarch64-linux-gnu" => {
    image: "aarch64-linux-gnu",
    install_dirs: ["aarch64-linux-gnu"],
    header_arch_dir: "aarch64-linux-gnu"
  },
  "x86-linux-gnu" => {
    image: "x86-linux-gnu",
    install_dirs: ["i686-linux-gnu", "i686-redhat-linux-gnu"],
    header_arch_dir: "i686-linux-gnu"
  },
  "arm-linux-gnu" => {
    image: "arm-linux-gnu",
    install_dirs: ["arm-linux-gnueabihf"],
    header_arch_dir: "arm-linux-gnueabihf"
  },

  "x86_64-linux-musl" => {
    image: "x86_64-linux-musl",
    install_dirs: ["x86_64-linux-musl", "x86_64-unknown-linux-musl"],
    header_arch_dir: "x86_64-linux-musl"
  },
  "aarch64-linux-musl" => {
    image: "aarch64-linux-musl",
    install_dirs: ["aarch64-linux-musl"],
    header_arch_dir: "aarch64-linux-musl"
  },
  "x86-linux-musl" => {
    image: "x86-linux-musl",
    install_dirs: ["i686-linux-musl", "i686-unknown-linux-musl"],
    header_arch_dir: "i686-linux-musl"
  },
  "arm-linux-musl" => {
    image: "arm-linux-musl",
    install_dirs: ["arm-linux-musleabihf"],
    header_arch_dir: "arm-linux-musleabihf"
  },

  "x86_64-darwin" => {
    image: "x86_64-darwin",
    install_dirs: ["x86_64-darwin", "x86_64-apple-darwin"],
    header_arch_dir: "x86_64-darwin"
  },
  "arm64-darwin" => {
    image: "arm64-darwin",
    install_dirs: ["arm64-darwin", "aarch64-apple-darwin"],
    header_arch_dir: "arm64-darwin"
  }
}.freeze

RUBY_VERSIONS = ["3.0.0", "3.1.0", "3.2.0", "3.3.0", "3.4.0", "4.0.0", "4.1.0"].freeze

# Only list final releases here, not previews or release candidates.
VERSION_ALTERNATIVES = {
  "3.0.0" => ["3.0.7", "3.0.6", "3.0.5", "3.0.4", "3.0.3", "3.0.2", "3.0.1"],
  "3.1.0" => ["3.1.7", "3.1.6", "3.1.5", "3.1.4", "3.1.3", "3.1.2", "3.1.1"],
  "3.2.0" => ["3.2.11", "3.2.10", "3.2.9", "3.2.8", "3.2.7", "3.2.6", "3.2.5", "3.2.4", "3.2.3", "3.2.2", "3.2.1"],
  "3.3.0" => ["3.3.12", "3.3.11", "3.3.10", "3.3.9", "3.3.8", "3.3.7", "3.3.6", "3.3.5", "3.3.4", "3.3.3", "3.3.2", "3.3.1", "3.3.0"],
  "3.4.0" => ["3.4.11", "3.4.10", "3.4.9", "3.4.8", "3.4.7", "3.4.6", "3.4.5", "3.4.4", "3.4.3", "3.4.2", "3.4.1", "3.4.0"],
  "4.0.0" => ["4.0.10", "4.0.9", "4.0.8", "4.0.7", "4.0.6", "4.0.5", "4.0.4", "4.0.3", "4.0.2", "4.0.1", "4.0.0"],
  "4.1.0" => ["4.1.0"]
}.freeze

DOCKER_REGISTRY = "ghcr.io/rake-compiler/rake-compiler-dock-image"
DOCKER_TAG = "1.13.0"

def run(cmd, silent: false)
  puts "  $ #{cmd}" unless silent
  result = `#{cmd} 2>&1`
  raise "Command failed: #{cmd}\n#{result}" unless $CHILD_STATUS.success?

  result
end

def try_extract_config_h(container_name, config, ruby_version, ruby_api, local_config_dir)
  install_dirs = config[:install_dirs]
  header_arch_dir = config[:header_arch_dir]

  versions_to_try = [ruby_version]
  versions_to_try += VERSION_ALTERNATIVES.fetch(ruby_version, [])

  include_dir_suffixes = [".0", ".0+0", ".0.0", ""]

  install_dirs.each do |install_dir|
    versions_to_try.each do |try_version|
      include_dir_suffixes.each do |suffix|
        config_path = "/usr/local/rake-compiler/ruby/#{install_dir}/ruby-#{try_version}/include/ruby-#{ruby_api}#{suffix}/#{header_arch_dir}/ruby/config.h"

        begin
          run("docker cp #{container_name}:#{config_path} #{local_config_dir}/config.h", silent: true)

          return { success: true, version: try_version, path: config_path, install_dir: install_dir }
        rescue StandardError
          next
        end
      end
    end
  end

  { success: false }
end

# The common headers are the same on every platform, so they only need to be extracted once per Ruby version.
def extract_common_headers(container_name, config_h_path, ruby_version)
  @extracted_common_headers ||= []
  return if @extracted_common_headers.include?(ruby_version)

  # <include_dir>/<arch>/ruby/config.h
  include_dir = File.dirname(config_h_path, 3)
  local_dir = File.join(COMMON_VENDOR_DIR, ruby_version)
  staging_dir = "#{local_dir}.tmp"

  FileUtils.rm_rf(staging_dir)
  FileUtils.mkdir_p(staging_dir)

  ["ruby.h", "ruby"].each do |entry|
    run("docker cp #{container_name}:#{include_dir}/#{entry} #{staging_dir}/#{entry}", silent: true)
  end

  FileUtils.rm_rf(local_dir)
  FileUtils.mv(staging_dir, local_dir)

  @extracted_common_headers << ruby_version

  puts "  ✓ Extracted common headers for #{ruby_version}"
end

# Names of the symbols a libruby-static.a exports, given the output of `llvm-objdump --syms`.
def parse_exported_symbols(output, darwin:)
  symbols = output.each_line.filter_map do |line|
    flags = line[/\A\h{8,16} (.{7}) /, 1]

    next if flags.nil? || flags.start_with?("l")
    next if line.include?("*UND*") || line.include?(" .hidden ")

    symbol = line.split.last
    darwin ? symbol.delete_prefix("_") : symbol
  end

  symbols.grep(/\A[A-Za-z_]\w*\z/).uniq.sort
end

def extract_symbols(container_name, platform, result, ruby_version)
  lib_dir = "/usr/local/rake-compiler/ruby/#{result[:install_dir]}/ruby-#{result[:version]}/lib"
  api = ruby_version.split(".")[0, 2].join(".")

  Dir.mktmpdir do |tmpdir|
    archive = File.join(tmpdir, "libruby-static.a")

    # Ruby puts its version into the name on macOS
    copied = ["libruby-static.a", "libruby.#{api}-static.a"].any? do |name|
      system("docker cp #{container_name}:#{lib_dir}/#{name} #{archive} > /dev/null 2>&1")
    end

    raise "Could not find libruby-static.a for #{platform}/#{ruby_version} in #{lib_dir}" unless copied

    symbols = parse_exported_symbols(run("#{OBJDUMP} --syms #{archive}", silent: true), darwin: platform.include?("darwin"))
    raise "Could not read any symbols for #{platform}/#{ruby_version}, is #{OBJDUMP} LLVM's?" unless symbols.include?("rb_ary_entry")

    write_symbols(ruby_version, platform => symbols)
  end

  puts "  ✓ Extracted symbols for #{platform}/#{ruby_version}"
end

# Stores the symbols shared by all platforms in common.txt, and the remaining ones in <platform>.txt.
# Platforms that were vendored earlier are kept.
def write_symbols(ruby_version, new_symbols)
  directory = File.join(SYMBOLS_VENDOR_DIR, ruby_version)
  files = Dir.glob(File.join(directory, "*.txt")).to_h { |path| [File.basename(path, ".txt"), File.readlines(path, chomp: true)] }
  common = files.delete("common") || []

  symbols = files.transform_values { |extra| common + extra }.merge(new_symbols)
  common = symbols.values.reduce(:&).sort

  FileUtils.mkdir_p(directory)
  File.write(File.join(directory, "common.txt"), common.map { |symbol| "#{symbol}\n" }.join)

  symbols.each do |platform, names|
    File.write(File.join(directory, "#{platform}.txt"), (names - common).sort.map { |symbol| "#{symbol}\n" }.join)
  end
end

def extract_headers_for_platform(platform, config)
  image_name = "#{DOCKER_REGISTRY}:#{DOCKER_TAG}-mri-#{config[:image]}"
  container_name = "rake-cross-compiler-extract-#{platform.gsub(/[^a-z0-9]/, "-")}"

  puts "\n=== Extracting headers for #{platform} ==="
  puts "Image: #{image_name}"
  puts "Install dirs: #{config[:install_dirs].join(", ")}"
  puts "Header arch dir: #{config[:header_arch_dir]}"

  puts "Pulling image..."
  run("docker pull #{image_name}")

  puts "Creating temporary container..."
  run("docker create --name #{container_name} #{image_name} /bin/true")

  begin
    RUBY_VERSIONS.each do |ruby_version|
      ruby_api = ruby_version.split(".")[0, 2].join(".")

      local_dir = File.join(VENDOR_DIR, platform, ruby_version)
      local_config_dir = File.join(local_dir, "ruby")
      FileUtils.mkdir_p(local_config_dir)

      puts "Extracting Ruby #{ruby_version} headers..."

      result = try_extract_config_h(container_name, config, ruby_version, ruby_api, local_config_dir)

      if result[:success]
        if result[:version] == ruby_version
          puts "  ✓ Extracted config.h for #{platform}/#{ruby_version}"
        else
          puts "  ✓ Extracted config.h for #{platform}/#{ruby_version} (from #{result[:version]})"
        end

        extract_common_headers(container_name, result[:path], ruby_version)
        extract_symbols(container_name, platform, result, ruby_version)
      else
        puts "  ✗ Could not find config.h for #{ruby_version}"

        # Keep headers that were vendored earlier, only clean up the empty directory we just created
        FileUtils.rm_rf(local_dir) unless File.exist?(File.join(local_config_dir, "config.h"))
      end
    end
  ensure
    puts "Cleaning up..."

    system("docker rm #{container_name} > /dev/null 2>&1")
  end
end

if __FILE__ == $PROGRAM_NAME
  puts "Extracting Ruby headers from rake-compiler-dock images"
  puts "=" * 60
  puts "Docker tag: #{DOCKER_TAG}"
  puts "Vendor directory: #{VENDOR_DIR}"
  puts "Ruby versions: #{RUBY_VERSIONS.join(", ")}"
  puts "Platforms: #{PLATFORMS.keys.join(", ")}"

  unless system("docker --version > /dev/null 2>&1")
    puts "\nError: Docker is not available. Please install Docker first."

    exit 1
  end

  FileUtils.mkdir_p(VENDOR_DIR)

  PLATFORMS.each do |platform, config|
    extract_headers_for_platform(platform, config)
  end

  puts "\n#{"=" * 60}"
  puts "Done! Headers extracted to: #{VENDOR_DIR}"

  extracted = Dir.glob(File.join(VENDOR_DIR, "*", "*", "ruby", "config.h"))
  puts "\nExtracted #{extracted.size} config.h files:"

  RUBY_VERSIONS.each do |version|
    count = extracted.count { |p| p.include?("/#{version}/") }
    puts "  Ruby #{version}: #{count} platforms"
  end
end
