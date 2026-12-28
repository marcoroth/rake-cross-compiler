# frozen_string_literal: true

module Rake
  module Cross
    module Compiler
      module Platform
        TARGETS = {
          "x86_64-linux" => "x86_64-linux-gnu.2.17",
          "x86_64-linux-gnu" => "x86_64-linux-gnu.2.17",
          "x86-linux" => "x86-linux-gnu.2.17",
          "x86-linux-gnu" => "x86-linux-gnu.2.17",
          "aarch64-linux" => "aarch64-linux-gnu.2.17",
          "aarch64-linux-gnu" => "aarch64-linux-gnu.2.17",
          "arm-linux" => "arm-linux-gnueabihf.2.17",
          "arm-linux-gnu" => "arm-linux-gnueabihf.2.17",

          "x86_64-linux-musl" => "x86_64-linux-musl",
          "x86-linux-musl" => "x86-linux-musl",
          "aarch64-linux-musl" => "aarch64-linux-musl",
          "arm-linux-musl" => "arm-linux-musleabihf",

          "x86_64-darwin" => "x86_64-macos.10.13",
          "arm64-darwin" => "aarch64-macos.11.0",

          "x64-mingw32" => "x86_64-windows-gnu",
          "x64-mingw-ucrt" => "x86_64-windows-gnu",
          "x86-mingw32" => "x86-windows-gnu",
          "aarch64-mingw-ucrt" => "aarch64-windows-gnu"
        }.freeze #: Hash[String, String]

        SHARED_LIB_EXT = {
          "aarch64-linux-gnu" => "so",
          "aarch64-linux-musl" => "so",
          "aarch64-linux" => "so",
          "aarch64-mingw-ucrt" => "so",
          "arm-linux-gnu" => "so",
          "arm-linux-musl" => "so",
          "arm-linux" => "so",
          "arm64-darwin" => "bundle",
          "x64-mingw-ucrt" => "so",
          "x64-mingw32" => "so",
          "x86_64-darwin" => "bundle",
          "x86_64-linux-gnu" => "so",
          "x86_64-linux-musl" => "so",
          "x86_64-linux" => "so",
          "x86-linux-gnu" => "so",
          "x86-linux-musl" => "so",
          "x86-linux" => "so",
          "x86-mingw32" => "so"
        }.freeze #: Hash[String, String]

        SUPPORTED_PLATFORMS = TARGETS.keys.freeze #: Array[String]

        class << self
          # Convert a Ruby gem platform to a Zig target triple
          #
          # @rbs ruby_platform: String -- Ruby platform (e.g., "x86_64-linux")
          # @rbs return: String -- Zig target triple (e.g., "x86_64-linux-gnu.2.17")
          def zig_target(ruby_platform)
            target = TARGETS[ruby_platform]
            unless target
              raise Error,
                    "Unsupported platform: #{ruby_platform}. Supported: #{SUPPORTED_PLATFORMS.join(", ")}"
            end

            target
          end

          # Check if a platform is supported
          #
          # @rbs ruby_platform: String -- Ruby platform
          # @rbs return: bool
          def supported?(ruby_platform)
            TARGETS.key?(ruby_platform)
          end

          # Get the shared library extension for a platform
          #
          # @rbs ruby_platform: String -- Ruby platform
          # @rbs return: String -- File extension (e.g., "so", "bundle")
          def shared_lib_ext(ruby_platform)
            SHARED_LIB_EXT[ruby_platform] || "so"
          end

          # Detect if the platform is Windows-based
          #
          # @rbs ruby_platform: String -- Ruby platform
          # @rbs return: bool
          def windows?(ruby_platform)
            ruby_platform.include?("mingw")
          end

          # Detect if the platform is macOS-based
          #
          # @rbs ruby_platform: String -- Ruby platform
          # @rbs return: bool
          def darwin?(ruby_platform)
            ruby_platform.include?("darwin")
          end

          # Detect if the platform is Linux-based
          #
          # @rbs ruby_platform: String -- Ruby platform
          # @rbs return: bool
          def linux?(ruby_platform)
            ruby_platform.include?("linux")
          end
        end
      end
    end
  end
end
