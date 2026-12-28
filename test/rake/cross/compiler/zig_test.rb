# frozen_string_literal: true

require_relative "../../../test_helper"

module Rake
  module Cross
    module Compiler
      class TestZig < Minitest::Spec
        before do
          Zig.reset_executable!
          @original_auto_install = ENV.fetch("RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG", nil)

          ENV["RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG"] = "false"
        end

        after do
          Zig.reset_executable!

          if @original_auto_install
            ENV["RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG"] = @original_auto_install
          else
            ENV.delete("RAKE_CROSS_COMPILER_AUTO_INSTALL_ZIG")
          end
        end

        it "defaults executable to zig when not in PATH and auto-install disabled" do
          original = ENV.fetch("ZIG", nil)
          ENV.delete("ZIG")

          assert_equal "zig", Zig.executable

          ENV["ZIG"] = original if original
        end

        it "respects ZIG env var for executable" do
          original = ENV.fetch("ZIG", nil)
          ENV["ZIG"] = "/bin/sh"

          assert_equal "/bin/sh", Zig.executable

          if original
            ENV["ZIG"] = original
          else
            ENV.delete("ZIG")
          end
        end

        it "builds correct cc command" do
          assert_equal "zig cc -target x86_64-linux-gnu", Zig.cc("x86_64-linux-gnu")
          assert_equal "zig cc -target aarch64-macos", Zig.cc("aarch64-macos")
        end

        it "builds cc command with extra flags" do
          result = Zig.cc("x86_64-linux-gnu", extra_flags: ["-O2", "-Wall"])
          assert_equal "zig cc -target x86_64-linux-gnu -O2 -Wall", result
        end

        it "builds correct cxx command" do
          assert_equal "zig c++ -target x86_64-linux-gnu", Zig.cxx("x86_64-linux-gnu")
          assert_equal "zig c++ -target aarch64-macos", Zig.cxx("aarch64-macos")
        end

        it "returns ar command" do
          assert_equal "zig ar", Zig.ar
        end

        it "returns ranlib command" do
          assert_equal "zig ranlib", Zig.ranlib
        end

        it "builds env_for with basic settings" do
          env = Zig.env_for("x86_64-linux")

          assert_equal "zig cc -target x86_64-linux-gnu.2.17", env["CC"]
          assert_equal "zig c++ -target x86_64-linux-gnu.2.17", env["CXX"]
          assert_equal "zig ar", env["AR"]
          assert_equal "zig ranlib", env["RANLIB"]
        end

        it "sets target vars in env_for" do
          env = Zig.env_for("x86_64-linux")

          assert_equal "x86_64-linux", env["RAKE_CROSS_COMPILER_TARGET"]
          assert_equal "x86_64-linux-gnu.2.17", env["RAKE_CROSS_COMPILER_ZIG_TARGET"]
        end

        it "sets deployment target for darwin in env_for" do
          env = Zig.env_for("arm64-darwin")

          assert_equal "11.0", env["MACOSX_DEPLOYMENT_TARGET"]

          env = Zig.env_for("x86_64-darwin")

          assert_equal "10.13", env["MACOSX_DEPLOYMENT_TARGET"]
        end

        it "adds notext linker flag for 32-bit x86 targets" do
          env = Zig.env_for("x86-linux-musl")

          assert_equal "-Wl,-z,notext", env["LDFLAGS"]
        end

        it "does not add notext linker flag for 64-bit x86 targets" do
          env = Zig.env_for("x86_64-linux-musl")

          assert_nil env["LDFLAGS"]
        end

        it "has minimum version constant" do
          assert_equal "0.11.0", Zig::MINIMUM_VERSION
        end
      end
    end
  end
end
