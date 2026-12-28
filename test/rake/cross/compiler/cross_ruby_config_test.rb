# frozen_string_literal: true

require_relative "../../../test_helper"
require "rake/cross/compiler/cross_ruby_config"

module Rake
  module Cross
    module Compiler
      class CrossRubyConfigTest < Minitest::Spec
        def load_rbconfig(platform, ruby_version = "4.1.0")
          headers = RubyHeaders.setup(platform: platform, ruby_version: ruby_version)
          platform_config = CrossRubyConfig::PLATFORM_CONFIG.fetch(platform)

          content = CrossRubyConfig.send(
            :generate_rbconfig_content,
            platform: platform,
            ruby_version: ruby_version,
            zig_target: Platform.zig_target(platform),
            stub_library: "/cross dir/libruby-stub.a",
            **platform_config,
            **headers
          )

          sandbox = Module.new
          sandbox.module_eval(content, "/cross/rbconfig.rb")
          sandbox.const_get(:RbConfig, false)
        end

        it "points at the headers of the target Ruby version" do
          config = load_rbconfig("x86_64-linux-gnu")::CONFIG

          assert_equal File.join(RubyHeaders::COMMON_VENDOR_DIR, "4.1.0"), config["rubyhdrdir"]
          assert_equal File.join(RubyHeaders::VENDOR_DIR, "x86_64-linux-gnu", "4.1.0"), config["rubyarchhdrdir"]
        end

        it "does not pass -bundle to Zig, which can't link macOS bundles" do
          ["arm64-darwin", "x86_64-darwin"].each do |platform|
            assert_equal "-shared -undefined dynamic_lookup -O3 -fno-fast-math", load_rbconfig(platform)::CONFIG["DLDFLAGS"]
          end

          assert_equal "-shared -s -O3 -fno-fast-math", load_rbconfig("x86_64-linux-gnu")::CONFIG["DLDFLAGS"]
        end

        it "optimizes and hardens extensions like rake-compiler-dock, without Zig's sanitizer" do
          rbconfig = load_rbconfig("x86_64-linux-gnu")
          flags = "-fno-omit-frame-pointer -fstack-protector-strong -fno-sanitize=undefined -fPIC"

          ["CFLAGS", "CXXFLAGS"].each do |key|
            assert_equal "-O3 -fno-fast-math #{flags}", rbconfig::CONFIG[key]
            assert_equal "$(optflags) #{flags}", rbconfig::MAKEFILE_CONFIG[key]
          end
        end

        it "links the stub library into mkmf's checks, but never into extensions" do
          config = load_rbconfig("x86_64-linux-gnu")::MAKEFILE_CONFIG

          assert_operator config["TRY_LINK"], :end_with?, " $(LIBS) /cross\\ dir/libruby-stub.a"
          assert_equal(["TRY_LINK"], config.select { |_key, value| value.include?("libruby-stub.a") }.keys)
        end

        it "expands values in place, like Ruby's own RbConfig.expand" do
          rbconfig = load_rbconfig("x86_64-linux-gnu")
          value = +"$(srcdir)/ext/${name} $$ $(unknown)"

          result = rbconfig.expand(value, { "srcdir" => "$(root)/src", "root" => "/app", "name" => "foo" })

          assert_same value, result
          assert_equal "/app/src/ext/foo $ $(unknown)", value
        end

        it "doesn't loop forever on recursive references" do
          rbconfig = load_rbconfig("x86_64-linux-gnu")

          assert_equal "$(a)", rbconfig.expand(+"$(a)", { "a" => "$(a)" })
        end

        it "expands CONFIG but keeps references in MAKEFILE_CONFIG" do
          rbconfig = load_rbconfig("x86_64-linux-gnu")

          assert_equal "/cross/bin", rbconfig::CONFIG["bindir"]
          assert_equal "$(exec_prefix)/bin", rbconfig::MAKEFILE_CONFIG["bindir"]
        end
      end
    end
  end
end
