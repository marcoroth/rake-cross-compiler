# frozen_string_literal: true

require_relative "../../../test_helper"
require "open3"
require "tmpdir"

module Rake
  module Cross
    module Compiler
      class PlatformFilterTest < Minitest::Spec
        PLATFORMS = ["aarch64-linux-gnu", "x86_64-linux-gnu", "x86_64-linux-musl", "arm64-darwin", "x86_64-darwin"].freeze

        RAKEFILE = <<~RUBY.freeze
          require "rake/extensiontask"
          require "rake/cross/compiler"

          Rake::ExtensionTask.new("sample") do |ext|
            ext.cross_compile = true
            ext.cross_platform = #{PLATFORMS.inspect}
          end
        RUBY

        def compiled_platforms(env)
          Dir.mktmpdir do |home|
            FileUtils.mkdir_p(File.join(home, ".rake-compiler"))
            FileUtils.mkdir_p(File.join(home, "ext", "sample"))
            File.write(File.join(home, "Rakefile"), RAKEFILE)
            File.write(File.join(home, "ext", "sample", "extconf.rb"), "")
            File.write(File.join(home, "rbconfig.rb"), "")

            config = PLATFORMS.to_h { |platform| ["rbconfig-#{platform}-3.4.0", File.join(home, "rbconfig.rb")] }
            File.write(File.join(home, ".rake-compiler", "config.yml"), config.to_yaml)

            env = { "HOME" => home, "RUBY_CC_VERSION" => "3.4.0", "RAKE_CROSS_COMPILER_TARGET" => nil }.merge(env)
            output, status = Open3.capture2e(env, RbConfig.ruby, "-I", File.expand_path("lib"), "-S", "rake", "-P", chdir: home)
            assert status.success?, output
            refute_includes output, "no configuration section"

            output.scan(/^rake compile:sample:(\S+)$/).flatten & PLATFORMS
          end
        end

        it "defines the tasks of all platforms outside of a build" do
          assert_equal PLATFORMS.sort, compiled_platforms({}).sort
        end

        it "only defines the tasks of the platform that is being built" do
          PLATFORMS.each do |platform|
            assert_equal [platform], compiled_platforms("RAKE_CROSS_COMPILER_TARGET" => platform)
          end
        end

        it "matches platforms with the same zig target" do
          assert_equal ["x86_64-linux-gnu"], compiled_platforms("RAKE_CROSS_COMPILER_TARGET" => "x86_64-linux")
        end

        it "defines the tasks of all platforms when the target isn't one of them" do
          assert_equal PLATFORMS.sort, compiled_platforms("RAKE_CROSS_COMPILER_TARGET" => "arm-linux-gnu").sort
        end
      end
    end
  end
end
