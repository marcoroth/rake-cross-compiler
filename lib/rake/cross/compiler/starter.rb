# frozen_string_literal: true

require "shellwords"
require "open3"

module Rake
  module Cross
    module Compiler
      class Starter
        class << self
          # Run a command with shell wrapper for a target platform
          #
          # @rbs cmd: String -- Command to execute
          # @rbs platform: String? -- Target platform(s), space-separated
          # @rbs verbose: bool? -- Print command info before execution
          # @rbs cflags: Array[String] -- Additional CFLAGS
          # @rbs ldflags: Array[String] -- Additional LDFLAGS
          # @rbs env: Hash[String, String]? -- Additional environment variables
          # @rbs ruby_cc_version: String? -- RUBY_CC_VERSION value
          # @rbs check_zig: bool -- Whether to verify Zig installation
          # @rbs &block: ^(bool, Process::Status) -> void -- Block called with success flag and Process::Status
          # @rbs return: bool -- Success status
          def sh(
            cmd,
            platform: nil,
            verbose: nil,
            cflags: [],
            ldflags: [],
            env: nil,
            ruby_cc_version: nil,
            check_zig: true,
            &block
          )
            Zig.verify! if check_zig

            result = true

            resolve_platforms(platform).split.each do |plat|
              result &&= run_for_platform(
                ["bash", "-c", cmd],
                plat,
                verbose: verbose,
                cflags: cflags,
                ldflags: ldflags,
                env: env,
                ruby_cc_version: ruby_cc_version,
                &block
              )
            end

            result
          end

          # Run a command directly for a target platform
          #
          # @rbs *args: String -- Command and arguments
          # @rbs platform: String? -- Target platform(s), space-separated
          # @rbs verbose: bool? -- Print command info before execution
          # @rbs cflags: Array[String] -- Additional CFLAGS
          # @rbs ldflags: Array[String] -- Additional LDFLAGS
          # @rbs env: Hash[String, String]? -- Additional environment variables
          # @rbs ruby_cc_version: String? -- RUBY_CC_VERSION value
          # @rbs check_zig: bool -- Whether to verify Zig installation
          # @rbs &block: ^(bool, Process::Status) -> void -- Block called with success flag and Process::Status
          # @rbs return: bool -- Success status
          def exec(
            *args,
            platform: nil,
            verbose: nil,
            cflags: [],
            ldflags: [],
            env: nil,
            ruby_cc_version: nil,
            check_zig: true,
            &block
          )
            Zig.verify! if check_zig

            result = true

            resolve_platforms(platform).split.each do |plat|
              result &&= run_for_platform(
                args,
                plat,
                verbose: verbose,
                cflags: cflags,
                ldflags: ldflags,
                env: env,
                ruby_cc_version: ruby_cc_version,
                &block
              )
            end

            result
          end

          private

          # @rbs args: Array[String]
          # @rbs platform: String
          # @rbs verbose: bool?
          # @rbs cflags: Array[String]
          # @rbs ldflags: Array[String]
          # @rbs env: Hash[String, String]?
          # @rbs ruby_cc_version: String?
          # @rbs &block: ^(bool, Process::Status) -> void
          # @rbs return: bool
          def run_for_platform(args, platform, verbose:, cflags:, ldflags:, env:, ruby_cc_version:)
            build_env = Zig.env_for(platform, extra_cflags: cflags, extra_ldflags: ldflags)
            build_env.merge!(env) if env
            build_env["RUBY_CC_VERSION"] = ruby_cc_version if ruby_cc_version

            if verbose?(verbose)
              warn "[rake-cross-compiler] Platform: #{platform}"
              warn "[rake-cross-compiler] CC=#{build_env["CC"]}"
              warn "[rake-cross-compiler] Running: #{args[2]}" if args.size == 3 && args[0] == "bash" && args[1] == "-c"
            end

            full_env = ENV.to_h.merge(build_env)

            pid = Process.spawn(full_env, *args)
            _, status = Process.wait2(pid)

            ok = status.success?

            if block_given?
              yield(ok, status)
            elsif !ok
              raise Error, "Command failed with status (#{status.exitstatus}): #{args.inspect}"
            end

            ok
          end

          # @rbs platform: String?
          # @rbs return: String
          def resolve_platforms(platform)
            platform || ENV.fetch("RAKE_CROSS_COMPILER_PLATFORM", nil) || "x86_64-linux"
          end

          # @rbs verbose: bool?
          # @rbs return: bool
          def verbose?(verbose)
            return verbose unless verbose.nil?

            if Object.const_defined?(:Rake) && Rake.const_defined?(:FileUtilsExt)
              Rake::FileUtilsExt.verbose_flag == true
            else
              false
            end
          end
        end
      end
    end
  end
end
