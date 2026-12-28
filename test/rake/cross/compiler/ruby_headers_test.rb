# frozen_string_literal: true

require_relative "../../../test_helper"
require "rake/cross/compiler/ruby_headers"

module Rake
  module Cross
    module Compiler
      class RubyHeadersTest < Minitest::Spec
        it "uses the common headers of the target Ruby version instead of the host's" do
          Compiler.available_ruby_versions(platforms: ["x86_64-linux-gnu"]).each do |ruby_version|
            paths = RubyHeaders.setup(platform: "x86_64-linux-gnu", ruby_version: ruby_version)

            assert_path_exists File.join(paths[:rubyhdrdir], "ruby.h")
            assert_path_exists File.join(paths[:rubyarchhdrdir], "ruby", "config.h")

            version_h = File.read(File.join(paths[:rubyhdrdir], "ruby", "version.h"))
            major, minor = ruby_version.split(".")

            assert_match(/^#define RUBY_API_VERSION_MAJOR #{major}$/, version_h)
            assert_match(/^#define RUBY_API_VERSION_MINOR #{minor}$/, version_h)
          end
        end

        it "has common headers for every vendored Ruby version" do
          Compiler.available_ruby_versions.each do |ruby_version|
            assert_path_exists File.join(RubyHeaders::COMMON_VENDOR_DIR, ruby_version, "ruby.h")
          end
        end

        it "raises when headers are not vendored" do
          assert_raises(Compiler::Error) do
            RubyHeaders.setup(platform: "x86_64-linux-gnu", ruby_version: "2.0.0")
          end
        end
      end
    end
  end
end
