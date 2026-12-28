# frozen_string_literal: true

require_relative "../../test_helper"
require "rake/cross/compiler/ruby_headers"

module Rake
  module Cross
    class TestCompiler < Minitest::Spec
      before do
        Compiler::Zig.reset_executable!
        @original_auto_install = ENV.fetch("RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG", nil)

        ENV["RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG"] = "false"
      end

      after do
        Compiler::Zig.reset_executable!

        if @original_auto_install
          ENV["RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG"] = @original_auto_install
        else
          ENV.delete("RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG")
        end
      end

      it "has a version number" do
        refute_nil ::Rake::Cross::Compiler::VERSION
      end

      it "has convenience alias" do
        assert_equal Rake::Cross::Compiler, RakeCrossCompiler
      end

      it "lists supported platforms" do
        platforms = Rake::Cross::Compiler.supported_platforms

        assert_includes platforms, "x86_64-linux"
        assert_includes platforms, "aarch64-linux"
        assert_includes platforms, "arm64-darwin"
        assert_includes platforms, "x86_64-darwin"
        assert_includes platforms, "x64-mingw32"
      end

      it "checks if platform is supported" do
        assert Rake::Cross::Compiler.platform_supported?("x86_64-linux")
        assert Rake::Cross::Compiler.platform_supported?("arm64-darwin")
        refute Rake::Cross::Compiler.platform_supported?("unknown-platform")
      end

      it "has Ruby 4.0.0 and 4.1.0 headers for all vendored platforms" do
        versions = Rake::Cross::Compiler.available_ruby_versions(common_only: true)

        assert_includes versions, "4.0.0"
        assert_includes versions, "4.1.0"
      end

      it "resolves Ruby 4.1.0 through ruby_cc_version" do
        assert_equal "4.1.0", Rake::Cross::Compiler.ruby_cc_version("~> 4.1.0")
        assert_equal "4.1.0:4.0.0", Rake::Cross::Compiler.ruby_cc_version(">= 4.0.0")
      end

      it "vendors config.h files without the dev-only RUBY_ABI_VERSION" do
        headers = Dir.glob(File.join(Rake::Cross::Compiler::RubyHeaders::VENDOR_DIR, "*", "*", "ruby", "config.h"))

        refute_empty headers
        assert_empty(headers.select { |path| File.read(path).include?("#define RUBY_ABI_VERSION") })
      end

      it "returns zig target for platform" do
        assert_equal "x86_64-linux-gnu.2.17", Rake::Cross::Compiler.zig_target_for("x86_64-linux")
        assert_equal "aarch64-macos.11.0", Rake::Cross::Compiler.zig_target_for("arm64-darwin")
        assert_equal "x86_64-windows-gnu", Rake::Cross::Compiler.zig_target_for("x64-mingw32")
      end

      it "raises for unsupported platform in zig_target_for" do
        assert_raises(Rake::Cross::Compiler::Error) do
          Rake::Cross::Compiler.zig_target_for("unknown-platform")
        end
      end

      it "builds env_for with compiler settings" do
        env = Rake::Cross::Compiler.env_for("x86_64-linux")

        assert_equal "zig cc -target x86_64-linux-gnu.2.17", env["CC"]
        assert_equal "zig c++ -target x86_64-linux-gnu.2.17", env["CXX"]
        assert_equal "zig ar", env["AR"]
        assert_equal "zig ranlib", env["RANLIB"]
        assert_equal "x86_64-linux", env["RAKE_CROSS_COMPILER_TARGET"]
        assert_equal "x86_64-linux-gnu.2.17", env["RAKE_CROSS_COMPILER_ZIG_TARGET"]
      end

      it "sets deployment target for darwin in env_for" do
        env = Rake::Cross::Compiler.env_for("arm64-darwin")

        assert_equal "11.0", env["MACOSX_DEPLOYMENT_TARGET"]

        env = Rake::Cross::Compiler.env_for("x86_64-darwin")

        assert_equal "10.13", env["MACOSX_DEPLOYMENT_TARGET"]
      end

      it "includes extra cflags in env_for" do
        env = Rake::Cross::Compiler.env_for("x86_64-linux", cflags: ["-O2", "-Wall"])

        assert_equal "-O2 -Wall", env["CFLAGS"]
      end

      it "includes extra ldflags in env_for" do
        env = Rake::Cross::Compiler.env_for("x86_64-linux", ldflags: ["-lm", "-lpthread"])

        assert_equal "-lm -lpthread", env["LDFLAGS"]
      end
    end
  end
end
