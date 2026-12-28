# frozen_string_literal: true

module Rake
  module Cross
    module Compiler
      # Manages Ruby headers for cross-compilation
      #
      # Uses vendored common headers (ruby.h and friends) for each Ruby version and
      # vendored config.h files for each platform. The host Ruby's headers are never used,
      # since they only match the host's own Ruby version.
      #
      module RubyHeaders
        VENDOR_DIR = File.expand_path("../../../../vendor/ruby-headers", __dir__) #: String
        COMMON_VENDOR_DIR = File.expand_path("../../../../vendor/ruby-common-headers", __dir__) #: String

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
          # Find the headers for a target platform and Ruby version
          #
          # @rbs platform: String -- Target platform (e.g., "x86_64-linux-gnu")
          # @rbs ruby_version: String -- Ruby version (e.g., "3.4.0")
          # @rbs return: Hash[Symbol, String] -- Paths to header directories { rubyhdrdir:, rubyarchhdrdir: }
          def setup(platform:, ruby_version:)
            common_dir = File.join(COMMON_VENDOR_DIR, ruby_version)
            platform_dir = File.join(VENDOR_DIR, platform, ruby_version)

            ensure_vendored!(File.join(common_dir, "ruby.h"), "Ruby #{ruby_version}")
            ensure_vendored!(File.join(platform_dir, "ruby", "config.h"), "#{platform}/#{ruby_version}")

            {
              rubyhdrdir: common_dir,
              rubyarchhdrdir: platform_dir
            }
          end

          private

          # @rbs path: String
          # @rbs target: String
          # @rbs return: void
          def ensure_vendored!(path, target)
            return if File.exist?(path)

            raise Error, "No vendored #{File.basename(path)} for #{target}. " \
                         "Run 'ruby scripts/extract-ruby-headers.rb' to extract headers from Docker images."
          end
        end
      end
    end
  end
end
