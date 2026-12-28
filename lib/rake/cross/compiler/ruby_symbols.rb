# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"
require_relative "platform"
require_relative "zig"

module Rake
  module Cross
    module Compiler
      # Lets mkmf checks such as have_func find the functions of Ruby's C API
      #
      # When cross-compiling there is no libruby for the target to link against, so mkmf would report
      # every Ruby function as missing. We vendor the names of the symbols each Ruby exports and turn
      # them into a stub library. Only mkmf's link checks use it, extensions never link against it.
      #
      module RubySymbols
        VENDOR_DIR = File.expand_path("../../../../vendor/ruby-symbols", __dir__) #: String
        STUB_LIBRARY = "libruby-stub.a" #: String

        class << self
          # Names of the symbols that Ruby exports on a platform
          #
          # @rbs platform: String -- Target platform (e.g., "x86_64-linux-gnu")
          # @rbs ruby_version: String -- Ruby version (e.g., "3.4.0")
          # @rbs return: Array[String]
          def exported(platform:, ruby_version:)
            ["common", platform].flat_map do |name|
              path = File.join(VENDOR_DIR, ruby_version, "#{name}.txt")

              unless File.exist?(path)
                raise Error, "No vendored Ruby symbols for #{platform}/#{ruby_version}. " \
                             "Run 'ruby scripts/extract-ruby-headers.rb' to extract them from Docker images."
              end

              File.readlines(path, chomp: true)
            end
          end

          # Build the stub library for a platform and Ruby version
          #
          # @rbs platform: String -- Target platform
          # @rbs ruby_version: String -- Ruby version
          # @rbs directory: String -- Directory to create the library in
          # @rbs return: String -- Path to the library
          def build_stub_library(platform:, ruby_version:, directory:)
            source = stub_source(exported(platform: platform, ruby_version: ruby_version), darwin: Platform.darwin?(platform))
            library = File.join(directory, STUB_LIBRARY)

            Dir.mktmpdir do |tmpdir|
              assembly = File.join(tmpdir, "stub.s")
              object = File.join(tmpdir, "stub.o")
              archive = File.join(tmpdir, STUB_LIBRARY)

              File.write(assembly, source)

              run(Zig.executable, "cc", "-target", Platform.zig_target(platform), "-c", assembly, "-o", object)
              run(Zig.executable, "ar", "rcs", archive, object)

              FileUtils.mv(archive, library)
            end

            library
          end

          private

          # Symbols are weak on Linux, because Ruby exports a few names that libc may define too.
          #
          # @rbs symbols: Array[String]
          # @rbs darwin: bool
          # @rbs return: String
          def stub_source(symbols, darwin:)
            labels = symbols.map do |symbol|
              darwin ? ".globl _#{symbol}\n_#{symbol}:\n" : ".weak #{symbol}\n#{symbol}:\n"
            end

            ".text\n#{labels.join}.long 0\n"
          end

          # @rbs *command: String
          # @rbs return: void
          def run(*command)
            output, status = Open3.capture2e(*command)

            raise Error, "Command failed: #{command.join(" ")}\n#{output}" unless status.success?
          end
        end
      end
    end
  end
end
