# frozen_string_literal: true

module Rake
  module Cross
    module Compiler
      # Limits rake-compiler to the platform that is currently being built
      #
      # rake-compiler shares tasks like `lib/my_extension/3.4/my_extension.so` between all platforms
      # with the same file extension. When the tasks for every platform are defined, building one
      # platform also compiles the first platform that shares its file extension.
      #
      module PlatformFilter
        # @rbs platform: String -- Platform rake-compiler is about to define tasks for
        # @rbs return: void
        def define_cross_platform_tasks(platform)
          super if PlatformFilter.build?(platform, Array(cross_platform))
        end

        class << self
          # Install the filter in processes started by Rake::Cross::Compiler.sh and .exec
          #
          # @rbs return: void
          def install
            return unless ENV.key?("RAKE_CROSS_COMPILER_TARGET")

            require "rake/extensiontask"
            ::Rake::ExtensionTask.prepend(self)
          rescue LoadError
            nil
          end

          # Check if a platform should be built in this process
          #
          # Every platform is built when the current target isn't one of the given platforms.
          #
          # @rbs platform: String -- Platform to check
          # @rbs platforms: Array[String] -- All platforms of the extension
          # @rbs return: bool
          def build?(platform, platforms)
            zig_target = Platform::TARGETS[ENV.fetch("RAKE_CROSS_COMPILER_TARGET", nil)]
            matching = platforms.select { |candidate| Platform::TARGETS[candidate] == zig_target }

            zig_target.nil? || matching.empty? || matching.include?(platform)
          end
        end
      end
    end
  end
end
