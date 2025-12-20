# frozen_string_literal: true

require "fileutils"
require "net/http"
require "json"
require "digest"

module Rake
  module Cross
    module Compiler
      module ZigInstaller
        DEFAULT_VERSION = "0.15.2" #: String
        DOWNLOAD_BASE_URL = "https://ziglang.org/download" #: String
        INDEX_URL = "https://ziglang.org/download/index.json" #: String
        CACHE_DIR = File.expand_path("~/.rake-cross-compiler/zig") #: String

        PLATFORM_MAP = {
          ["aarch64", "darwin"] => "aarch64-macos",
          ["arm64", "darwin"] => "aarch64-macos",
          ["x86_64", "darwin"] => "x86_64-macos",

          ["x86_64", "linux"] => "x86_64-linux",
          ["aarch64", "linux"] => "aarch64-linux",
          ["arm", "linux"] => "armv7a-linux",

          ["x86_64", "mingw"] => "x86_64-windows",
          ["x64", "mingw"] => "x86_64-windows"
        }.freeze #: Hash[[String, String], String]

        class << self
          # Ensure Zig is available, downloading if necessary
          #
          # @rbs version: String -- Zig version to install
          # @rbs return: String -- Path to zig executable
          def ensure_installed(version: DEFAULT_VERSION)
            if system_zig_available? && system_zig_version_ok?(version)
              puts "[rake-cross-compiler] Using system Zig: #{system_zig_version}"
              return "zig"
            end

            cached_path = cached_executable(version)

            if File.executable?(cached_path)
              puts "[rake-cross-compiler] Using cached Zig #{version}"
              return cached_path
            end

            install(version)
          end

          # Install a specific Zig version
          #
          # @rbs version: String -- Zig version to install
          # @rbs return: String -- Path to zig executable
          def install(version = DEFAULT_VERSION)
            puts "[rake-cross-compiler] Installing Zig #{version}..."

            archive_url, expected_hash = fetch_download_info(version)
            archive_path = download(archive_url, expected_hash)
            extract(archive_path, version)

            cached_executable(version)
          end

          # Get the path to cached Zig executable
          #
          # @rbs version: String -- Zig version
          # @rbs return: String -- Path to executable
          def cached_executable(version = DEFAULT_VERSION)
            install_dir = File.join(CACHE_DIR, version)
            zig_dirs = Dir.glob(File.join(install_dir, "zig-*"))

            return "" if zig_dirs.empty?

            File.join(zig_dirs.first, "zig")
          end

          # Check if system Zig is available
          #
          # @rbs return: bool
          def system_zig_available?
            system("zig version > /dev/null 2>&1") == true
          end

          # Get system Zig version
          #
          # @rbs return: String?
          def system_zig_version
            `zig version 2>/dev/null`.strip
          rescue StandardError
            nil
          end

          # Check if system Zig meets version requirement
          #
          # @rbs required_version: String
          # @rbs return: bool
          def system_zig_version_ok?(required_version)
            current = system_zig_version

            return false unless current

            Gem::Version.new(current.split("+").first) >= Gem::Version.new(required_version)
          rescue StandardError
            false
          end

          # Get current host platform identifier
          #
          # @rbs return: String -- Platform string like "aarch64-macos"
          def host_platform
            cpu = RbConfig::CONFIG["host_cpu"]
            os = RbConfig::CONFIG["host_os"]

            cpu_key = case cpu
                      when /arm64|aarch64/ then "aarch64"
                      when /x86_64|x64|amd64/ then "x86_64"
                      when /arm/ then "arm"
                      when /i[3-6]86/ then "x86"
                      else cpu
                      end

            os_key = case os
                     when /darwin|mac/ then "darwin"
                     when /linux/ then "linux"
                     when /mingw|mswin|windows/ then "mingw"
                     else os
                     end

            PLATFORM_MAP[[cpu_key, os_key]] || raise(Error, "Unsupported host platform: #{cpu_key}-#{os_key}")
          end

          private

          # Fetch content from a URL using Net::HTTP
          #
          # @rbs url: String
          # @rbs return: String -- Response body
          def http_get(url)
            uri = URI.parse(url)
            response = Net::HTTP.get_response(uri)

            case response
            when Net::HTTPSuccess
              response.body
            when Net::HTTPRedirection
              http_get(response["location"])
            else
              raise "HTTP request failed: #{response.code} #{response.message}"
            end
          end

          # Fetch download URL and hash for a version
          #
          # @rbs version: String
          # @rbs return: [String, String?] -- [url, sha256]
          def fetch_download_info(version)
            platform = host_platform

            begin
              index = JSON.parse(http_get(INDEX_URL))
              version_info = index[version] || index["master"]

              if version_info && version_info[platform]
                tarball = version_info[platform]["tarball"]
                shasum = version_info[platform]["shasum"]

                return [tarball, shasum]
              end
            rescue StandardError => e
              puts "[rake-cross-compiler] Warning: Could not fetch Zig index: #{e.message}"
            end

            ext = platform.include?("windows") ? "zip" : "tar.xz"
            url = "#{DOWNLOAD_BASE_URL}/#{version}/zig-#{platform}-#{version}.#{ext}"

            [url, nil]
          end

          # Download a file with optional hash verification
          #
          # @rbs url: String
          # @rbs expected_hash: String?
          # @rbs return: String -- Path to downloaded file
          def download(url, expected_hash = nil)
            FileUtils.mkdir_p(CACHE_DIR)
            filename = File.basename(url)
            archive_path = File.join(CACHE_DIR, filename)

            if File.exist?(archive_path) && expected_hash
              actual_hash = Digest::SHA256.file(archive_path).hexdigest

              if actual_hash == expected_hash
                puts "[rake-cross-compiler] Using cached archive"

                return archive_path
              end
            end

            puts "[rake-cross-compiler] Downloading #{url}..."

            File.binwrite(archive_path, http_get(url))

            if expected_hash
              actual_hash = Digest::SHA256.file(archive_path).hexdigest

              unless actual_hash == expected_hash
                File.delete(archive_path)

                raise Error, "Hash mismatch for #{filename}: expected #{expected_hash}, got #{actual_hash}"
              end
            end

            archive_path
          end

          # Extract archive to install directory
          #
          # @rbs archive_path: String
          # @rbs version: String
          # @rbs return: void
          def extract(archive_path, version)
            install_dir = File.join(CACHE_DIR, version)
            FileUtils.rm_rf(install_dir)
            FileUtils.mkdir_p(install_dir)

            puts "[rake-cross-compiler] Extracting to #{install_dir}..."

            command = if archive_path.end_with?(".zip")
                        ["unzip", "-q", archive_path, "-d", install_dir]
                      else
                        ["tar", "-xf", archive_path, "-C", install_dir]
                      end

            system(*command) || raise(Error, "Failed to extract #{archive_path}")

            exe = cached_executable(version)

            raise Error, "Zig executable not found after extraction: #{exe}" unless File.executable?(exe)

            puts "[rake-cross-compiler] Zig #{version} installed to #{exe}"
          end
        end
      end
    end
  end
end
