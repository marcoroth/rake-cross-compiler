# frozen_string_literal: true

require "fileutils"
require "rbconfig"

module Rake
  module Cross
    module Compiler
      # Manages Ruby headers for cross-compilation
      #
      # Uses the host Ruby's common headers and vendored platform-specific config.h files.
      #
      module RubyHeaders
        CACHE_DIR = File.expand_path("~/.rake-cross-compiler/ruby-headers") #: String
        VENDOR_DIR = File.expand_path("../../../../vendor/ruby-headers", __dir__) #: String

        PLATFORM_ARCH_DIRS = {
          "aarch64-linux-gnu" => "aarch64-linux",
          "aarch64-linux" => "aarch64-linux",
          "arm-linux-gnu" => "arm-linux-gnueabihf",
          "arm-linux" => "arm-linux-gnueabihf",
          "x86_64-linux-gnu" => "x86_64-linux",
          "x86_64-linux" => "x86_64-linux",
          "x86-linux-gnu" => "i686-linux",
          "x86-linux" => "i686-linux",

          "aarch64-linux-musl" => "aarch64-linux-musl",
          "arm-linux-musl" => "arm-linux-musleabihf",
          "x86_64-linux-musl" => "x86_64-linux-musl",
          "x86-linux-musl" => "i686-linux-musl",

          "arm64-darwin" => "arm64-darwin",
          "x86_64-darwin" => "x86_64-darwin",

          "x64-mingw-ucrt" => "x64-mingw-ucrt",
          "x64-mingw32" => "x64-mingw32",
          "x86-mingw32" => "i386-mingw32"
        }.freeze #: Hash[String, String]

        class << self
          # Set up headers for a target platform and Ruby version
          #
          # Uses host Ruby's common headers + vendored platform-specific config.h
          #
          # @rbs platform: String -- Target platform (e.g., "x86_64-linux-gnu")
          # @rbs ruby_version: String -- Ruby version (e.g., "3.4.0")
          # @rbs return: Hash[Symbol, String] -- Paths to header directories { rubyhdrdir:, rubyarchhdrdir: }
          def setup(platform:, ruby_version:)
            host_hdrdir = RbConfig::CONFIG["rubyhdrdir"]
            platform_arch_dir = File.join(CACHE_DIR, ruby_version, platform)

            ensure_platform_config_h(platform, ruby_version, platform_arch_dir)

            {
              rubyhdrdir: host_hdrdir,
              rubyarchhdrdir: platform_arch_dir
            }
          end

          private

          # @rbs platform: String
          # @rbs ruby_version: String
          # @rbs arch_dir: String
          # @rbs return: void
          def ensure_platform_config_h(platform, ruby_version, arch_dir)
            config_h_destination = File.join(arch_dir, "ruby", "config.h")

            return if File.exist?(config_h_destination)

            FileUtils.mkdir_p(File.dirname(config_h_destination))

            vendored_path = File.join(VENDOR_DIR, platform, ruby_version, "ruby", "config.h")

            if File.exist?(vendored_path)
              FileUtils.cp(vendored_path, config_h_destination)

              puts "[rake-cross-compiler] Using vendored config.h for #{platform}/#{ruby_version}"
            else
              raise "No vendored config.h for #{platform}/#{ruby_version}. " \
                    "Run 'ruby scripts/extract-ruby-headers.rb' to extract headers from Docker images."
            end
          end
        end
      end
    end
  end
end
