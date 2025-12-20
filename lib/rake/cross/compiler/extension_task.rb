# frozen_string_literal: true

begin
  require "rake/extensiontask"
rescue LoadError
  # rake-compiler not available
end

module Rake
  module Cross
    module Compiler
      # Extension task that integrates with rake-compiler using Zig for cross-compilation
      #
      # @example Basic usage in Rakefile
      #   require "rake/cross/compiler/extension_task"
      #
      #   Rake::Cross::Compiler::ExtensionTask.new("my_extension") do |ext|
      #     ext.cross_compile = true
      #     ext.cross_platform = %w[x86_64-linux aarch64-linux arm64-darwin]
      #   end
      #
      # @example With gem specification
      #   spec = Gem::Specification.load("my_gem.gemspec")
      #
      #   Rake::Cross::Compiler::ExtensionTask.new("my_extension", spec) do |ext|
      #     ext.cross_compile = true
      #     ext.cross_platform = Rake::Cross::Compiler::Platform::SUPPORTED_PLATFORMS
      #   end
      #
      class ExtensionTask
        # @rbs @name: String?
        # @rbs @gem_spec: Gem::Specification?
        # @rbs @cross_platforms: Array[String]
        # @rbs @rake_compiler_task: Rake::ExtensionTask

        attr_reader :rake_compiler_task #: Rake::ExtensionTask

        # Create a new ExtensionTask that wraps rake-compiler's ExtensionTask
        #
        # @rbs name: String? -- Extension name
        # @rbs gem_spec: Gem::Specification? -- Gem specification
        # @rbs block: ^(Rake::ExtensionTask) -> void -- Block for configuration
        # @rbs return: void
        def initialize(name = nil, gem_spec = nil, &block)
          raise Error, "rake-compiler is required. Add it to your Gemfile: gem 'rake-compiler'" unless defined?(Rake::ExtensionTask)

          @name = name
          @gem_spec = gem_spec
          @cross_platforms = []

          @rake_compiler_task = Rake::ExtensionTask.new(name, gem_spec) do |ext|
            block&.call(ext)

            @cross_platforms = Array(ext.cross_platform) if ext.cross_compile
          end

          define_zig_tasks if @cross_platforms.any?
        end

        private

        # @rbs return: void
        def define_zig_tasks
          define_zig_compile_tasks
          define_zig_native_tasks
          define_zig_cross_task
        end

        # @rbs return: void
        def define_zig_compile_tasks
          unless ::Rake::Task.task_defined?("zig:compile")
            desc "Cross-compile using Zig for all platforms"
            task "zig:compile"
          end

          @cross_platforms.each do |platform|
            next unless Platform.supported?(platform)

            task_name = "zig:compile:#{platform}"

            unless ::Rake::Task.task_defined?(task_name)
              desc "Cross-compile using Zig for #{platform}"
              task task_name do
                with_zig_env(platform) do
                  ::Rake::Task["compile:#{platform}"].invoke
                end
              end
            end

            task "zig:compile" => task_name
          end
        end

        # @rbs return: void
        def define_zig_native_tasks
          return unless @gem_spec

          unless ::Rake::Task.task_defined?("zig:native")
            desc "Build native gems using Zig for all platforms"
            task "zig:native"
          end

          @cross_platforms.each do |platform|
            next unless Platform.supported?(platform)

            task_name = "zig:native:#{platform}"

            unless ::Rake::Task.task_defined?(task_name)
              desc "Build native gem using Zig for #{platform}"
              task task_name do
                with_zig_env(platform) do
                  ::Rake::Task["native:#{platform}"].invoke
                end
              end
            end

            task "zig:native" => task_name
          end
        end

        # @rbs return: void
        def define_zig_cross_task
          return if ::Rake::Task.task_defined?("zig:cross")

          desc "Set up Zig cross-compilation environment"
          task "zig:cross" do
            puts "[rake-cross-compiler] Zig cross-compilation enabled"
            puts "[rake-cross-compiler] Supported platforms: #{@cross_platforms.select do |p|
              Platform.supported?(p)
            end.join(", ")}"
          end
        end

        # @rbs platform: String
        # @rbs &block: ^() -> void
        # @rbs return: void
        def with_zig_env(platform)
          Zig.verify!

          env = Zig.env_for(platform)
          original_env = {}

          env.each do |key, value|
            original_env[key] = ENV.fetch(key, nil)
            ENV[key] = value
          end

          puts "[rake-cross-compiler] Building for #{platform}"
          puts "[rake-cross-compiler] CC=#{env["CC"]}"

          yield
        ensure
          original_env.each do |key, value|
            if value.nil?
              ENV.delete(key)
            else
              ENV[key] = value
            end
          end
        end
      end

      # Helper module to add Zig cross-compilation to an existing ExtensionTask
      module ExtensionTaskHelper
        # Enable Zig cross-compilation for the given platforms
        #
        # @example
        #   Rake::ExtensionTask.new("my_ext", spec) do |ext|
        #     ext.cross_compile = true
        #     ext.cross_platform = %w[x86_64-linux arm64-darwin]
        #   end
        #
        #   # Add Zig tasks for those platforms
        #   Rake::Cross::Compiler.enable_zig_tasks(%w[x86_64-linux arm64-darwin])
        #
        # @rbs platforms: Array[String] -- Target platforms
        # @rbs extension_name: String? -- Optional extension name
        # @rbs return: void
        def self.enable_zig_tasks(platforms, extension_name: nil)
          Zig.verify!

          platforms = Array(platforms).select { |p| Platform.supported?(p) }

          unless ::Rake::Task.task_defined?("zig")
            desc "Cross-compile with Zig"
            task "zig"
          end

          platforms.each do |platform|
            task_name = "zig:#{platform}"

            unless ::Rake::Task.task_defined?(task_name)
              desc "Cross-compile for #{platform} using Zig"
              task task_name do
                env = Zig.env_for(platform)

                puts "[rake-cross-compiler] Platform: #{platform}"
                puts "[rake-cross-compiler] CC=#{env["CC"]}"

                # Set environment and run cross compile
                env.each { |k, v| ENV[k] = v }

                compile_task = extension_name ? "compile:#{extension_name}:#{platform}" : "compile:#{platform}"

                if ::Rake::Task.task_defined?(compile_task)
                  ::Rake::Task[compile_task].invoke
                else
                  ::Rake::Task["cross"].invoke
                  ::Rake::Task["compile"].invoke
                end
              end
            end

            task "zig" => task_name
          end

          puts "[rake-cross-compiler] Zig tasks defined for: #{platforms.join(", ")}"
        end
      end
    end
  end
end
