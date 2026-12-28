# frozen_string_literal: true

require_relative "../../../test_helper"
require "rake/cross/compiler/ruby_headers"
require "rake/cross/compiler/ruby_symbols"
require "open3"
require "tmpdir"

module Rake
  module Cross
    module Compiler
      class RubySymbolsTest < Minitest::Spec
        def links?(platform, library, function)
          Dir.mktmpdir do |dir|
            source = File.join(dir, "conftest.c")
            File.write(source, "extern void #{function}(); int main(void) { #{function}(); return 0; }")

            _output, status = Open3.capture2e(
              Zig.executable, "cc", "-target", Platform.zig_target(platform), "-o", File.join(dir, "conftest"), source, library
            )

            status.success?
          end
        end

        it "has symbols for every platform and Ruby version with vendored headers" do
          targets = Dir.children(RubyHeaders::VENDOR_DIR).flat_map do |platform|
            Dir.children(File.join(RubyHeaders::VENDOR_DIR, platform)).map { |ruby_version| [platform, ruby_version] }
          end

          refute_empty targets

          targets.each do |platform, ruby_version|
            symbols = RubySymbols.exported(platform: platform, ruby_version: ruby_version)

            assert_includes symbols, "rb_ary_entry", "#{platform}/#{ruby_version}"
            assert_equal symbols.uniq, symbols, "#{platform}/#{ruby_version}"
          end
        end

        it "knows which Ruby version introduced a function" do
          exported = ->(version) { RubySymbols.exported(platform: "x86_64-linux-gnu", ruby_version: version) }

          refute_includes exported.call("3.1.0"), "rb_hash_new_capa"
          assert_includes exported.call("3.2.0"), "rb_hash_new_capa"
        end

        it "raises for targets without vendored symbols" do
          error = assert_raises(Error) { RubySymbols.exported(platform: "x86_64-linux-gnu", ruby_version: "2.7.0") }

          assert_match "No vendored Ruby symbols for x86_64-linux-gnu/2.7.0", error.message
        end

        it "builds a library that only resolves functions Ruby has" do
          skip "Zig is not installed" unless system("which zig > /dev/null 2>&1")

          ["x86_64-linux-gnu", "arm64-darwin"].each do |platform|
            Dir.mktmpdir do |dir|
              library = RubySymbols.build_stub_library(platform: platform, ruby_version: "4.1.0", directory: dir)

              assert links?(platform, library, "rb_ary_entry"), platform
              refute links?(platform, library, "rb_does_not_exist"), platform
            end
          end
        end
      end
    end
  end
end
