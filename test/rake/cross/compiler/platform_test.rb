# frozen_string_literal: true

require_relative "../../../test_helper"

module Rake
  module Cross
    module Compiler
      class TestPlatform < Minitest::Spec
        it "returns zig target for linux platforms" do
          assert_equal "x86_64-linux-gnu.2.17", Platform.zig_target("x86_64-linux")
          assert_equal "x86_64-linux-gnu.2.17", Platform.zig_target("x86_64-linux-gnu")
          assert_equal "aarch64-linux-gnu.2.17", Platform.zig_target("aarch64-linux")
          assert_equal "x86-linux-gnu.2.17", Platform.zig_target("x86-linux")
        end

        it "returns zig target for musl platforms" do
          assert_equal "x86_64-linux-musl", Platform.zig_target("x86_64-linux-musl")
          assert_equal "aarch64-linux-musl", Platform.zig_target("aarch64-linux-musl")
        end

        it "returns zig target for darwin platforms" do
          assert_equal "x86_64-macos.10.13", Platform.zig_target("x86_64-darwin")
          assert_equal "aarch64-macos.11.0", Platform.zig_target("arm64-darwin")
        end

        it "targets glibc 2.17 on all gnu platforms" do
          Platform::TARGETS.each do |platform, target|
            assert target.end_with?(".2.17"), platform if target.include?("linux-gnu")
          end
        end

        it "returns zig target for windows platforms" do
          assert_equal "x86_64-windows-gnu", Platform.zig_target("x64-mingw32")
          assert_equal "x86_64-windows-gnu", Platform.zig_target("x64-mingw-ucrt")
          assert_equal "x86-windows-gnu", Platform.zig_target("x86-mingw32")
        end

        it "checks if platform is supported" do
          assert Platform.supported?("x86_64-linux")
          assert Platform.supported?("arm64-darwin")
          refute Platform.supported?("powerpc-aix")
        end

        it "returns shared lib extension for platforms" do
          assert_equal "so", Platform.shared_lib_ext("x86_64-linux")
          assert_equal "bundle", Platform.shared_lib_ext("arm64-darwin")
          assert_equal "so", Platform.shared_lib_ext("x64-mingw32")
        end

        it "detects windows platforms" do
          assert Platform.windows?("x64-mingw32")
          assert Platform.windows?("x64-mingw-ucrt")
          refute Platform.windows?("x86_64-linux")
          refute Platform.windows?("arm64-darwin")
        end

        it "detects darwin platforms" do
          assert Platform.darwin?("arm64-darwin")
          assert Platform.darwin?("x86_64-darwin")
          refute Platform.darwin?("x86_64-linux")
          refute Platform.darwin?("x64-mingw32")
        end

        it "detects linux platforms" do
          assert Platform.linux?("x86_64-linux")
          assert Platform.linux?("aarch64-linux-musl")
          refute Platform.linux?("arm64-darwin")
          refute Platform.linux?("x64-mingw32")
        end
      end
    end
  end
end
