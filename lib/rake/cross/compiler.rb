# frozen_string_literal: true

require_relative "compiler/version"

module Rake
  module Cross
    # Cross-compile Ruby native extensions using Zig
    #
    # @example Basic usage
    #   Rake::Cross::Compiler.sh("rake compile", platform: "x86_64-linux")
    #
    # @example Multiple platforms
    #   Rake::Cross::Compiler.sh("rake native gem", platform: "x86_64-linux aarch64-linux")
    #
    # @example With block for error handling
    #   Rake::Cross::Compiler.sh("rake compile", platform: "arm64-darwin") do |ok, status|
    #     puts "Build failed!" unless ok
    #   end
    #
    module Compiler
      class Error < StandardError; end

      class << self
        # Run a command in a shell with Zig cross-compilation environment
        #
        # @example
        #   Rake::Cross::Compiler.sh("bundle && rake native gem", platform: "x86_64-linux")
        #
        # @rbs cmd: String -- Shell command to execute
        # @rbs platform: String? -- Target platform(s), space-separated
        # @rbs verbose: bool? -- Print command info before execution
        # @rbs cflags: Array[String] -- Additional CFLAGS
        # @rbs ldflags: Array[String] -- Additional LDFLAGS
        # @rbs env: Hash[String, String]? -- Additional environment variables
        # @rbs ruby_cc_version: String? -- RUBY_CC_VERSION value
        # @rbs check_zig: bool -- Whether to verify Zig installation
        # @rbs &block: ^(bool, Process::Status) -> void -- Called with success flag and Process::Status
        # @rbs return: bool -- Success status
        def sh(cmd, platform: nil, verbose: nil, cflags: [], ldflags: [], env: nil, ruby_cc_version: nil, check_zig: true, &block)
          Starter.sh(
            cmd,
            platform: platform,
            verbose: verbose,
            cflags: cflags,
            ldflags: ldflags,
            env: env,
            ruby_cc_version: ruby_cc_version,
            check_zig: check_zig,
            &block
          )
        end

        # Run a command directly with Zig cross-compilation environment
        #
        # @example
        #   Rake::Cross::Compiler.exec("make", "-j4", platform: "aarch64-linux")
        #
        # @rbs *args: String -- Command and arguments
        # @rbs platform: String? -- Target platform(s), space-separated
        # @rbs verbose: bool? -- Print command info before execution
        # @rbs cflags: Array[String] -- Additional CFLAGS
        # @rbs ldflags: Array[String] -- Additional LDFLAGS
        # @rbs env: Hash[String, String]? -- Additional environment variables
        # @rbs ruby_cc_version: String? -- RUBY_CC_VERSION value
        # @rbs check_zig: bool -- Whether to verify Zig installation
        # @rbs &block: ^(bool, Process::Status) -> void -- Called with success flag and Process::Status
        # @rbs return: bool -- Success status
        def exec(*args, platform: nil, verbose: nil, cflags: [], ldflags: [], env: nil, ruby_cc_version: nil, check_zig: true, &block)
          Starter.exec(
            *args,
            platform: platform,
            verbose: verbose,
            cflags: cflags,
            ldflags: ldflags,
            env: env,
            ruby_cc_version: ruby_cc_version,
            check_zig: check_zig,
            &block
          )
        end

        # Get environment variables for a target platform
        #
        # Useful for manual integration or debugging.
        #
        # @example
        #   env = Rake::Cross::Compiler.env_for("x86_64-linux")
        #   # => {"CC"=>"zig cc -target x86_64-linux-gnu.2.17", "CXX"=>"zig c++ -target x86_64-linux-gnu.2.17", ...}
        #
        # @rbs platform: String -- Target platform
        # @rbs cflags: Array[String] -- Additional CFLAGS
        # @rbs ldflags: Array[String] -- Additional LDFLAGS
        # @rbs return: Hash[String, String] -- Environment variables
        def env_for(platform, cflags: [], ldflags: [])
          Zig.env_for(
            platform,
            extra_cflags: cflags,
            extra_ldflags: ldflags
          )
        end

        # Check if Zig is available
        #
        # @rbs return: bool
        def zig_available?
          Zig.available?
        end

        # Get Zig version
        #
        # @raise [Zig::NotFoundError] if Zig is not installed
        # @rbs return: String -- Version string
        def zig_version
          Zig.version
        end

        # Verify Zig installation meets requirements
        #
        # @raise [Zig::NotFoundError] if Zig is not installed
        # @raise [Zig::VersionError] if version is too old
        # @rbs return: true
        def verify_zig!
          Zig.verify!
        end

        # List supported platforms
        #
        # @rbs return: Array[String]
        def supported_platforms
          Platform::SUPPORTED_PLATFORMS
        end

        # Check if a platform is supported
        #
        # @rbs platform: String -- Platform name
        # @rbs return: bool
        def platform_supported?(platform)
          Platform.supported?(platform)
        end

        # Set up cross-Ruby configurations for rake-compiler
        #
        # Creates rbconfig.rb stubs in ~/.rake-compiler for cross-compilation.
        # Call this before using rake-compiler's native:* tasks.
        #
        # Uses versions from RUBY_CC_VERSION env var if set, otherwise
        # auto-detects versions common to all platforms.
        #
        # @example
        #   Rake::Cross::Compiler.setup_cross_ruby(
        #     platforms: %w[x86_64-linux-gnu aarch64-linux-gnu],
        #     ruby_versions: %w[3.3.0 3.4.0]
        #   )
        #
        # @rbs platforms: Array[String] -- Target platforms
        # @rbs ruby_versions: Array[String]? -- Ruby versions (defaults to RUBY_CC_VERSION or available versions)
        # @rbs return: void
        def setup_cross_ruby(platforms:, ruby_versions: nil)
          require_relative "compiler/cross_ruby_config"

          ruby_versions ||= ENV["RUBY_CC_VERSION"]&.split(":") || available_ruby_versions(platforms: platforms)
          CrossRubyConfig.setup(platforms: platforms, ruby_versions: ruby_versions)
        end

        # Get available Ruby versions from vendored headers
        #
        # Returns versions available for any of the specified platforms (union).
        # Use common_only: true to get only versions available on ALL platforms.
        #
        # @rbs platforms: Array[String]? -- Platforms to check (nil = all)
        # @rbs common_only: bool -- If true, only return versions common to all platforms
        # @rbs return: Array[String] -- Available Ruby versions
        def available_ruby_versions(platforms: nil, common_only: false)
          require_relative "compiler/ruby_headers"

          vendor_dir = RubyHeaders::VENDOR_DIR
          return [] unless Dir.exist?(vendor_dir)

          platform_dirs = Dir.children(vendor_dir).reject { |file| file.start_with?(".") }
          return [] if platform_dirs.empty?

          if platforms
            platform_dirs &= platforms

            return [] if platform_dirs.empty?
          end

          versions_per_platform = platform_dirs.map do |platform|
            platform_path = File.join(vendor_dir, platform)
            Dir.children(platform_path).grep(/^\d+\.\d+\.\d+$/)
          end

          versions = if common_only
                       versions_per_platform.reduce(:&) || []
                     else
                       versions_per_platform.flatten.uniq
                     end

          versions.sort_by { |version| Gem::Version.new(version) }
        end

        # Check if a Ruby version is available for a specific platform
        #
        # @rbs platform: String -- Platform to check
        # @rbs ruby_version: String -- Ruby version to check
        # @rbs return: bool
        def ruby_version_available?(platform:, ruby_version:)
          require_relative "compiler/ruby_headers"

          vendor_path = File.join(RubyHeaders::VENDOR_DIR, platform, ruby_version)
          Dir.exist?(vendor_path)
        end

        # Get Ruby versions matching the given requirements
        #
        # Filters available vendored Ruby versions by Gem::Requirement.
        # Only returns versions available for all specified platforms.
        #
        # @example
        #   Rake::Cross::Compiler.ruby_cc_version(">= 3.1.0", "< 4.0")
        #   # => "3.4.0:3.3.0:3.2.0:3.1.0"
        #
        # @example With gemspec requirement and platforms
        #   spec = Gem::Specification.load("my.gemspec")
        #   Rake::Cross::Compiler.ruby_cc_version(spec.required_ruby_version, platforms: PLATFORMS)
        #   # => "3.4.0:3.3.0:3.2.0:3.1.0"
        #
        # @rbs *requirements: String | Gem::Requirement -- Version requirements
        # @rbs platforms: Array[String]? -- Platforms to check (nil = all)
        # @rbs return: String -- Colon-separated version string for RUBY_CC_VERSION
        def ruby_cc_version(*requirements, platforms: nil)
          versions = available_ruby_versions(platforms: platforms)

          if requirements.empty?
            versions.reverse.join(":")
          else
            matching = versions.select do |version|
              gem_version = Gem::Version.new(version)

              requirements.all? do |req|
                requirement = req.is_a?(Gem::Requirement) ? req : Gem::Requirement.new(req)
                requirement.satisfied_by?(gem_version)
              end
            end

            raise Error, "No matching Ruby version for requirements: #{requirements.inspect}" if matching.empty?

            matching.reverse.join(":")
          end
        end

        # Set RUBY_CC_VERSION environment variable based on requirements
        #
        # @example
        #   Rake::Cross::Compiler.set_ruby_cc_version(">= 3.1.0")
        #
        # @example With platforms
        #   Rake::Cross::Compiler.set_ruby_cc_version(">= 3.1.0", platforms: PLATFORMS)
        #
        # @rbs *requirements: String | Gem::Requirement -- Version requirements
        # @rbs platforms: Array[String]? -- Platforms to check (nil = all)
        # @rbs return: String -- The RUBY_CC_VERSION value that was set
        def set_ruby_cc_version(*requirements, platforms: nil)
          ENV["RUBY_CC_VERSION"] = ruby_cc_version(*requirements, platforms: platforms)
        end

        # Get the Zig target triple for a Ruby platform
        #
        # @rbs ruby_platform: String -- Ruby platform name
        # @rbs return: String -- Zig target triple
        def zig_target_for(ruby_platform)
          Platform.zig_target(ruby_platform)
        end

        # Install Rake tasks for Zig cross-compilation
        #
        # Call this in your Rakefile to add zig:compile:* and zig:native:* tasks.
        #
        # @example In Rakefile
        #   require "rake/cross/compiler"
        #   Rake::Cross::Compiler.install_tasks
        #
        # @example With specific platforms
        #   Rake::Cross::Compiler.install_tasks(
        #     platforms: %w[x86_64-linux aarch64-linux arm64-darwin]
        #   )
        #
        # @rbs platforms: Array[String]? -- Platforms to create tasks for (nil = all)
        # @rbs return: void
        def install_tasks(platforms: nil)
          require_relative "compiler/rake_tasks"

          RakeTasks.install(platforms: platforms)
        end
      end
    end
  end
end

require_relative "compiler/platform"
require_relative "compiler/zig"
require_relative "compiler/starter"
require_relative "compiler/platform_filter"

Rake::Cross::Compiler::PlatformFilter.install

RakeCrossCompiler = Rake::Cross::Compiler
