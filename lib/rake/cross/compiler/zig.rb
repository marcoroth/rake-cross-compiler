# frozen_string_literal: true

require "English"
require_relative "zig_installer"

module Rake
  module Cross
    module Compiler
      module Zig
        class NotFoundError < Error; end
        class VersionError < Error; end

        MINIMUM_VERSION = "0.11.0"
        DEFAULT_VERSION = ZigInstaller::DEFAULT_VERSION #: String

        class << self
          @executable_path = nil

          # Check if Zig is available and meets minimum version requirements
          #
          # @rbs return: bool
          def available?
            version
            true
          rescue NotFoundError
            false
          end

          # Get the Zig version
          #
          # @raise [NotFoundError] if Zig is not found
          # @rbs return: String -- Version string (e.g., "0.11.0")
          def version
            output = `#{executable} version 2>&1`.strip
            raise NotFoundError, "Zig not found" unless $CHILD_STATUS.success?

            output
          end

          # Get the path to the Zig executable
          # Will auto-install Zig if not found and auto_install is enabled
          #
          # @rbs return: String
          def executable
            return @executable_path if @executable_path

            if ENV["ZIG"] && File.executable?(ENV["ZIG"])
              @executable_path = ENV["ZIG"]

              return @executable_path
            end

            if system("which zig > /dev/null 2>&1") || system("where zig > /dev/null 2>&1")
              @executable_path = "zig"

              return @executable_path
            end

            if auto_install?
              @executable_path = ZigInstaller.ensure_installed(version: DEFAULT_VERSION)

              return @executable_path
            end

            "zig"
          end

          # @rbs return: void
          def reset_executable!
            @executable_path = nil
          end

          # Check if auto-install is enabled
          #
          # @rbs return: bool
          def auto_install?
            ENV["RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG"] != "false"
          end

          # Check if Zig version meets minimum requirements
          #
          # @rbs return: bool
          def version_ok?
            current = Gem::Version.new(version.split("+").first)
            minimum = Gem::Version.new(MINIMUM_VERSION)

            current >= minimum
          rescue NotFoundError
            false
          end

          # Verify Zig is available and meets requirements
          #
          # @raise [NotFoundError] if Zig is not found
          # @raise [VersionError] if Zig version is too old
          # @rbs return: true
          def verify!
            unless version_ok?
              raise VersionError,
                    "Zig version #{version} is too old. Minimum required: #{MINIMUM_VERSION}"
            end

            true
          end

          # Build the CC command for a target platform
          #
          # @rbs target: String -- Zig target triple
          # @rbs extra_flags: Array[String] -- Additional flags
          # @rbs return: String
          def cc(target, extra_flags: [])
            [executable, "cc", "-target", target, *extra_flags].join(" ")
          end

          # Build the CXX command for a target platform
          #
          # @rbs target: String -- Zig target triple
          # @rbs extra_flags: Array[String] -- Additional flags
          # @rbs return: String
          def cxx(target, extra_flags: [])
            [executable, "c++", "-target", target, *extra_flags].join(" ")
          end

          # Build the AR command
          #
          # @rbs return: String
          def ar
            "#{executable} ar"
          end

          # Build the RANLIB command (zig ar handles this)
          #
          # @rbs return: String
          def ranlib
            "#{executable} ranlib"
          end

          # Get environment variables for cross-compilation
          #
          # @rbs ruby_platform: String -- Ruby platform (e.g., "x86_64-linux")
          # @rbs extra_cflags: Array[String] -- Additional CFLAGS
          # @rbs extra_ldflags: Array[String] -- Additional LDFLAGS
          # @rbs return: Hash[String, String]
          def env_for(ruby_platform, extra_cflags: [], extra_ldflags: [])
            target = Platform.zig_target(ruby_platform)

            env = {
              "CC" => cc(target),
              "CXX" => cxx(target),
              "AR" => ar,
              "RANLIB" => ranlib,
              "RAKE_CROSS_COMPILER_TARGET" => ruby_platform,
              "RAKE_CROSS_COMPILER_ZIG_TARGET" => target
            }

            # Workaround for Zig's libcompiler_rt not being built with -fPIC on 32-bit x86.
            # https://github.com/ziglang/zig/issues/19342
            extra_ldflags += ["-Wl,-z,notext"] if ruby_platform.start_with?("x86-linux")

            env["CFLAGS"] = extra_cflags.join(" ") if extra_cflags.any?
            env["LDFLAGS"] = extra_ldflags.join(" ") if extra_ldflags.any?

            env["MACOSX_DEPLOYMENT_TARGET"] = target.partition(".").last if Platform.darwin?(ruby_platform)

            zig_path = executable

            if zig_path != "zig" && File.executable?(zig_path)
              zig_dir = File.dirname(zig_path)
              current_path = ENV.fetch("PATH", "")
              env["PATH"] = "#{zig_dir}:#{current_path}"
              env["ZIG"] = zig_path
            end

            env
          end

          # List available Zig targets
          #
          # @rbs return: Array[String]
          def available_targets
            `#{executable} targets 2>&1`

            return [] unless $CHILD_STATUS.success?

            Platform::TARGETS.values.uniq
          end
        end
      end
    end
  end
end
