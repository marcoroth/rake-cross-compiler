#!/usr/bin/env ruby
# frozen_string_literal: true

# Extract Ruby headers from rake-compiler-dock Docker images
# Usage: ruby scripts/extract-ruby-headers.rb
#
# This script pulls rake-compiler-dock images and extracts the
# platform-specific Ruby headers (config.h) for vendoring.

require "English"
require "fileutils"
require "json"

VENDOR_DIR = File.expand_path("../vendor/ruby-headers", __dir__)

# rake-compiler-dock image configurations
# See: https://github.com/rake-compiler/rake-compiler-dock
#
# Each platform has:
#   - image: the Docker image suffix (e.g., "x86_64-linux-gnu" -> ghcr.io/.../1.11.0.rc1-mri-x86_64-linux-gnu)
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

RUBY_VERSIONS = ["3.0.0", "3.1.0", "3.2.0", "3.3.0", "3.4.0", "4.0.0"].freeze

VERSION_ALTERNATIVES = {
  "3.0.0" => ["3.0.7", "3.0.6", "3.0.5", "3.0.4", "3.0.3", "3.0.2", "3.0.1"],
  "3.1.0" => ["3.1.7", "3.1.6", "3.1.5", "3.1.4", "3.1.3", "3.1.2", "3.1.1"],
  "3.2.0" => ["3.2.9", "3.2.8", "3.2.7", "3.2.6", "3.2.5", "3.2.4", "3.2.3", "3.2.2", "3.2.1"],
  "3.3.0" => ["3.3.10", "3.3.9", "3.3.8", "3.3.7", "3.3.6", "3.3.5", "3.3.4", "3.3.3", "3.3.2", "3.3.1", "3.3.0"],
  "3.4.0" => ["3.4.8", "3.4.7", "3.4.6", "3.4.5", "3.4.4", "3.4.3", "3.4.2", "3.4.1", "3.4.0"],
  "4.0.0" => ["4.0.0", "4.0.0-rc1", "4.0.0-preview3", "4.0.0-preview2", "4.0.0-preview1"]
}.freeze

DOCKER_REGISTRY = "ghcr.io/rake-compiler/rake-compiler-dock-image"
DOCKER_TAG = "1.11.0.rc1"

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
      else
        puts "  ✗ Could not find config.h for #{ruby_version}"

        FileUtils.rm_rf(local_dir)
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
