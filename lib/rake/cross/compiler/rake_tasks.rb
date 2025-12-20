# frozen_string_literal: true

require "rake"
require_relative "cross_ruby_config"

module Rake
  module Cross
    module Compiler
      # Rake task definitions for Zig cross-compilation
      #
      # @example Load in Rakefile
      #   require "rake/cross/compiler/rake_tasks"
      #
      #   # This defines tasks like:
      #   #   rake zig:setup[platforms]   - Set up cross-ruby configs for platforms
      #   #   rake zig:env[platform]      - Show environment for a platform
      #   #   rake zig:compile[platform]  - Compile for a platform with Zig
      #   #   rake zig:platforms          - List supported platforms
      #
      module RakeTasks
        class << self
          @platforms = nil #: Array[String]?
          @ruby_versions = nil #: Array[String]?

          # Install Rake tasks
          #
          # @rbs platforms: Array[String]? -- Platforms to create tasks for (nil = all)
          # @rbs ruby_versions: Array[String]? -- Ruby versions to set up (nil = current)
          # @rbs return: void
          def install(platforms: nil, ruby_versions: nil)
            @platforms = platforms || Platform::SUPPORTED_PLATFORMS
            @ruby_versions = ruby_versions

            define_setup_task
            define_info_tasks
            define_env_task
            define_compile_tasks(@platforms)
            define_native_tasks(@platforms)
          end

          private

          # @rbs return: void
          def define_setup_task
            namespace :zig do
              desc "Set up cross-ruby configurations for Zig cross-compilation"
              task :setup, [:platforms] do |_t, args|
                Zig.verify!

                platforms = if args[:platforms]
                              args[:platforms].split(",").map(&:strip)
                            else
                              @platforms
                            end

                ruby_versions = @ruby_versions || [RUBY_VERSION]

                puts "[rake-cross-compiler] Setting up cross-ruby configs..."
                puts "[rake-cross-compiler] Platforms: #{platforms.join(", ")}"
                puts "[rake-cross-compiler] Ruby versions: #{ruby_versions.join(", ")}"
                puts

                CrossRubyConfig.setup(
                  platforms: platforms,
                  ruby_versions: ruby_versions
                )

                puts
                puts "[rake-cross-compiler] Setup complete!"
                puts "[rake-cross-compiler] You can now run: rake cross compile"
              end
            end
          end

          # @rbs return: void
          def define_info_tasks
            namespace :zig do
              desc "Check Zig installation"
              task :check do
                if Zig.available?
                  puts "Zig is available: #{Zig.version}"

                  if Zig.version_ok?
                    puts "Version OK (minimum: #{Zig::MINIMUM_VERSION})"
                  else
                    puts "WARNING: Version too old (minimum: #{Zig::MINIMUM_VERSION})"
                  end
                else
                  puts "Zig is not installed"
                  puts "Install from: https://ziglang.org/download/"
                end
              end

              desc "List supported platforms"
              task :platforms do
                puts "Supported platforms:"
                puts

                Platform::TARGETS.each do |ruby_platform, zig_target|
                  puts "  #{ruby_platform.ljust(20)} => #{zig_target}"
                end
              end
            end
          end

          # @rbs return: void
          def define_env_task
            namespace :zig do
              desc "Show Zig environment for a platform"
              task :env, [:platform] do |_t, args|
                platform = args[:platform] || "x86_64-linux"

                unless Platform.supported?(platform)
                  puts "Unsupported platform: #{platform}"
                  puts "Run 'rake zig:platforms' for a list of supported platforms"
                  next
                end

                env = Zig.env_for(platform)
                puts "Environment for #{platform}:"
                puts
                env.each do |key, value|
                  puts "  export #{key}=\"#{value}\""
                end
              end
            end
          end

          # @rbs platforms: Array[String]
          # @rbs return: void
          def define_compile_tasks(platforms)
            namespace :zig do
              namespace :compile do
                platforms.each do |platform|
                  next unless Platform.supported?(platform)

                  desc "Compile for #{platform} using Zig"
                  task platform.to_sym do
                    Zig.verify!

                    run_with_zig_env(platform) do
                      ::Rake::Task["cross"].invoke if ::Rake::Task.task_defined?("cross")
                      ::Rake::Task["compile"].invoke
                    end
                  end
                end
              end

              desc "Compile for all configured platforms"
              task compile: platforms.select { |p| Platform.supported?(p) }.map { |p| "zig:compile:#{p}" }
            end
          end

          # @rbs platforms: Array[String]
          # @rbs return: void
          def define_native_tasks(platforms)
            namespace :zig do
              namespace :native do
                platforms.each do |platform|
                  next unless Platform.supported?(platform)

                  desc "Build native gem for #{platform} using Zig"
                  task platform.to_sym do
                    Zig.verify!

                    run_with_zig_env(platform) do
                      ::Rake::Task["cross"].invoke if ::Rake::Task.task_defined?("cross")
                      ::Rake::Task["native"].invoke
                    end
                  end
                end
              end

              desc "Build native gems for all configured platforms"
              task native: platforms.select { |platform| Platform.supported?(platform) }.map { |_p| "zig:native:#{platform}" }
            end
          end

          # @rbs platform: String
          # @rbs &block: ^() -> void
          # @rbs return: void
          def run_with_zig_env(platform)
            env = Zig.env_for(platform)
            original_env = {}

            puts "[rake-cross-compiler] Building for #{platform}"
            puts "[rake-cross-compiler] CC=#{env["CC"]}"
            puts "[rake-cross-compiler] CXX=#{env["CXX"]}"
            puts

            env.each do |key, value|
              original_env[key] = ENV.fetch(key, nil)
              ENV[key] = value
            end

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
      end
    end
  end
end

Rake::Cross::Compiler::RakeTasks.install if $PROGRAM_NAME == __FILE__ || caller.any? { |c| c.include?("Rakefile") }
