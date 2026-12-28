# frozen_string_literal: true

require "fileutils"
require "shellwords"
require "yaml"
require_relative "ruby_headers"
require_relative "ruby_symbols"

module Rake
  module Cross
    module Compiler
      # Generates cross-ruby configurations for rake-compiler
      #
      # Creates minimal rbconfig.rb stubs that allow rake-compiler's
      # cross-compilation to work with Zig as the compiler.
      #
      class CrossRubyConfig
        RAKE_COMPILER_CONFIG_PATH = File.expand_path("~/.rake-compiler/config.yml") #: String
        RAKE_COMPILER_DIR = File.expand_path("~/.rake-compiler") #: String

        PLATFORM_CONFIG = {
          "aarch64-linux-gnu" => { dlext: "so", target_os: "linux", gnu_platform: "aarch64-linux-gnu" },
          "aarch64-linux" => { dlext: "so", target_os: "linux", gnu_platform: "aarch64-linux-gnu" },
          "arm-linux-gnu" => { dlext: "so", target_os: "linux", gnu_platform: "arm-linux-gnueabihf" },
          "arm-linux" => { dlext: "so", target_os: "linux", gnu_platform: "arm-linux-gnueabihf" },
          "x86_64-linux-gnu" => { dlext: "so", target_os: "linux", gnu_platform: "x86_64-linux-gnu" },
          "x86_64-linux" => { dlext: "so", target_os: "linux", gnu_platform: "x86_64-linux-gnu" },
          "x86-linux-gnu" => { dlext: "so", target_os: "linux", gnu_platform: "i686-linux-gnu" },
          "x86-linux" => { dlext: "so", target_os: "linux", gnu_platform: "i686-linux-gnu" },

          "aarch64-linux-musl" => { dlext: "so", target_os: "linux", gnu_platform: "aarch64-linux-musl" },
          "arm-linux-musl" => { dlext: "so", target_os: "linux", gnu_platform: "arm-linux-musleabihf" },
          "x86_64-linux-musl" => { dlext: "so", target_os: "linux", gnu_platform: "x86_64-linux-musl" },
          "x86-linux-musl" => { dlext: "so", target_os: "linux", gnu_platform: "i686-linux-musl" },

          "arm64-darwin" => { dlext: "bundle", target_os: "darwin", gnu_platform: "aarch64-apple-darwin" },
          "x86_64-darwin" => { dlext: "bundle", target_os: "darwin", gnu_platform: "x86_64-apple-darwin" },

          "x64-mingw-ucrt" => { dlext: "so", target_os: "mingw32", gnu_platform: "x86_64-w64-mingw32" },
          "x64-mingw32" => { dlext: "so", target_os: "mingw32", gnu_platform: "x86_64-w64-mingw32" },
          "x86-mingw32" => { dlext: "so", target_os: "mingw32", gnu_platform: "i686-w64-mingw32" }
        }.freeze #: Hash[String, { dlext: String, target_os: String, gnu_platform: String }]

        class << self
          # Set up cross-ruby configurations for the given platforms and Ruby versions
          #
          # Skips platform/version combinations where headers are not available.
          #
          # @rbs platforms: Array[String] -- Target platforms
          # @rbs ruby_versions: Array[String]? -- Ruby versions (e.g., ["3.3.0", "3.2.0"])
          # @rbs return: void
          def setup(platforms:, ruby_versions: nil)
            ruby_versions ||= [RUBY_VERSION]

            FileUtils.mkdir_p(RAKE_COMPILER_DIR)

            config = load_config

            platforms.each do |platform|
              ruby_versions.each do |ruby_version|
                unless headers_available?(platform, ruby_version)
                  puts "[rake-cross-compiler] Skipping #{platform}/#{ruby_version} (headers not available)"

                  next
                end

                rbconfig_path = generate_rbconfig(platform, ruby_version)
                config_key = "rbconfig-#{platform}-#{ruby_version}"
                config[config_key] = rbconfig_path
                puts "[rake-cross-compiler] Created #{config_key}"
              end
            end

            save_config(config)
            puts "[rake-cross-compiler] Updated #{RAKE_COMPILER_CONFIG_PATH}"
          end

          # Check if headers are available for a platform/version combination
          #
          # @rbs platform: String -- Target platform
          # @rbs ruby_version: String -- Ruby version
          # @rbs return: bool
          def headers_available?(platform, ruby_version)
            vendor_path = File.join(RubyHeaders::VENDOR_DIR, platform, ruby_version)
            Dir.exist?(vendor_path)
          end

          # Generate an rbconfig.rb stub for a platform/version
          #
          # @rbs platform: String -- Target platform
          # @rbs ruby_version: String -- Ruby version
          # @rbs return: String -- Path to generated rbconfig.rb
          def generate_rbconfig(platform, ruby_version)
            platform_config = PLATFORM_CONFIG[platform]
            raise Error, "Unsupported platform: #{platform}" unless platform_config

            zig_target = Platform.zig_target(platform)
            header_paths = RubyHeaders.setup(platform: platform, ruby_version: ruby_version)

            # rake-compiler expects: ~/.rake-compiler/ruby/{platform}/{version}/rbconfig.rb
            # and mkmf.rb at: ~/.rake-compiler/ruby/{platform}/mkmf.rb (one dir up)
            platform_dir = File.join(RAKE_COMPILER_DIR, "ruby", platform)
            rbconfig_dir = File.join(platform_dir, ruby_version)
            FileUtils.mkdir_p(rbconfig_dir)

            rbconfig_path = File.join(rbconfig_dir, "rbconfig.rb")

            stub_library = RubySymbols.build_stub_library(
              platform: platform,
              ruby_version: ruby_version,
              directory: rbconfig_dir
            )

            content = generate_rbconfig_content(
              platform: platform,
              ruby_version: ruby_version,
              zig_target: zig_target,
              dlext: platform_config[:dlext],
              target_os: platform_config[:target_os],
              gnu_platform: platform_config[:gnu_platform],
              rubyhdrdir: header_paths[:rubyhdrdir],
              rubyarchhdrdir: header_paths[:rubyarchhdrdir],
              stub_library: stub_library
            )

            File.write(rbconfig_path, content)

            mkmf_path = File.join(platform_dir, "mkmf.rb")

            unless File.exist?(mkmf_path)
              FileUtils.cp(
                File.join(RbConfig::CONFIG["rubylibdir"], "mkmf.rb"),
                mkmf_path
              )
            end

            rbconfig_path
          end

          private

          # @rbs return: Hash[String, String]
          def load_config
            if File.exist?(RAKE_COMPILER_CONFIG_PATH)
              YAML.load_file(RAKE_COMPILER_CONFIG_PATH) || {}
            else
              {}
            end
          end

          # @rbs config: Hash[String, String]
          # @rbs return: void
          def save_config(config)
            File.write(RAKE_COMPILER_CONFIG_PATH, YAML.dump(config))
          end

          # @rbs platform: String
          # @rbs ruby_version: String
          # @rbs zig_target: String
          # @rbs dlext: String
          # @rbs target_os: String
          # @rbs gnu_platform: String
          # @rbs rubyhdrdir: String
          # @rbs rubyarchhdrdir: String
          # @rbs stub_library: String
          # @rbs return: String
          def generate_rbconfig_content(platform:, ruby_version:, zig_target:, dlext:, target_os:, gnu_platform:,
                                        rubyhdrdir:, rubyarchhdrdir:, stub_library:)
            cc = "zig cc -target #{zig_target}"
            cxx = "zig c++ -target #{zig_target}"
            ar = "zig ar"
            ranlib = "zig ranlib"

            ruby_api_version = ruby_version.split(".")[0, 2].join(".")

            <<~RBCONFIG
              # frozen_string_literal: false
              #
              # Auto-generated by rake-cross-compiler for cross-compilation with Zig
              # Platform: #{platform}
              # Ruby version: #{ruby_version}
              # Zig target: #{zig_target}
              #

              module RbConfig
                TOPDIR = File.dirname(__FILE__)
                DESTDIR = '' unless defined? DESTDIR

                CONFIG = {}
                CONFIG["DESTDIR"] = DESTDIR
                CONFIG["MAJOR"] = "#{ruby_version.split(".")[0]}"
                CONFIG["MINOR"] = "#{ruby_version.split(".")[1]}"
                CONFIG["TEENY"] = "#{ruby_version.split(".")[2]}"
                CONFIG["ruby_version"] = "#{ruby_api_version}.0"
                CONFIG["RUBY_API_VERSION"] = "#{ruby_api_version}"
                CONFIG["RUBY_PROGRAM_VERSION"] = "#{ruby_version}"

                CONFIG["arch"] = "#{platform}"
                CONFIG["target_os"] = "#{target_os}"
                CONFIG["target_cpu"] = "#{platform.split("-").first}"
                CONFIG["host_os"] = "#{target_os}"
                CONFIG["host_cpu"] = "#{platform.split("-").first}"
                CONFIG["target"] = "#{gnu_platform}"
                CONFIG["host"] = "#{gnu_platform}"

                CONFIG["prefix"] = TOPDIR
                CONFIG["topdir"] = TOPDIR
                CONFIG["exec_prefix"] = "$(prefix)"
                CONFIG["bindir"] = "$(exec_prefix)/bin"
                CONFIG["libdir"] = "$(exec_prefix)/lib"
                CONFIG["rubylibdir"] = "$(libdir)/ruby/$(ruby_version)"
                CONFIG["archdir"] = "$(rubylibdir)/$(arch)"
                CONFIG["sitearchdir"] = "$(sitelibdir)/$(sitearch)"
                CONFIG["includedir"] = "$(prefix)/include"

                CONFIG["rubyhdrdir"] = "#{rubyhdrdir}"
                CONFIG["rubyarchhdrdir"] = "#{rubyarchhdrdir}"

                CONFIG["CC"] = "#{cc}"
                CONFIG["CXX"] = "#{cxx}"
                CONFIG["LD"] = "#{cc}"
                CONFIG["AR"] = "#{ar}"
                CONFIG["RANLIB"] = "#{ranlib}"
                CONFIG["NM"] = "nm"
                CONFIG["STRIP"] = "strip"

                CONFIG["CFLAGS"] = "-fPIC"
                CONFIG["CXXFLAGS"] = "-fPIC"
                CONFIG["LDFLAGS"] = ""
                CONFIG["DLDFLAGS"] = "#{target_os == "darwin" ? "-shared -undefined dynamic_lookup" : "-shared"}"
                CONFIG["CPPFLAGS"] = ""

                CONFIG["DLEXT"] = "#{dlext}"
                CONFIG["SOEXT"] = "#{dlext}"
                CONFIG["EXEEXT"] = "#{".exe" if target_os == "mingw32"}"
                CONFIG["OBJEXT"] = "o"

                CONFIG["RUBY_SO_NAME"] = "ruby"
                CONFIG["ruby_install_name"] = "ruby"
                CONFIG["RUBY_INSTALL_NAME"] = "ruby"
                CONFIG["RUBY_BASE_NAME"] = "ruby"
                CONFIG["LIBRUBY"] = "lib$(RUBY_SO_NAME).a"
                CONFIG["LIBRUBY_A"] = "lib$(RUBY_SO_NAME)-static.a"
                CONFIG["LIBRUBYARG"] = ""
                CONFIG["LIBRUBYARG_SHARED"] = ""
                CONFIG["LIBRUBYARG_STATIC"] = ""

                CONFIG["ENABLE_SHARED"] = "no"
                CONFIG["DLDLIBS"] = ""
                CONFIG["LIBS"] = ""

                CONFIG["configure_args"] = ""
                CONFIG["ALLOCA"] = ""
                CONFIG["LIBPATHENV"] = "#{target_os == "darwin" ? "DYLD_LIBRARY_PATH" : "LD_LIBRARY_PATH"}"
                CONFIG["PATH_SEPARATOR"] = ":"
                CONFIG["OUTFLAG"] = "-o "
                CONFIG["COUTFLAG"] = "-o "
                CONFIG["CSRCFLAG"] = ""

                CONFIG["COMPILE_C"] = "$(CC) $(INCFLAGS) $(CPPFLAGS) $(CFLAGS) $(COUTFLAG)$@ -c $<"
                CONFIG["COMPILE_CXX"] = "$(CXX) $(INCFLAGS) $(CPPFLAGS) $(CXXFLAGS) $(COUTFLAG)$@ -c $<"
                CONFIG["LINK_SO"] = "$(CC) $(DLDFLAGS) $(LDFLAGS) -o $@ $(OBJS) $(LIBS) $(DLDLIBS)"

                # Only used by mkmf's checks, so have_func can find Ruby's own functions.
                CONFIG["TRY_LINK"] = "$(CC) -o conftest$(EXEEXT) $(INCFLAGS) $(CPPFLAGS) $(CFLAGS) $(src) " \\
                                     "$(LIBPATH) $(LDFLAGS) $(ARCH_FLAG) $(LOCAL_LIBS) $(LIBS) " \\
                                     #{Shellwords.escape(stub_library).inspect}

                CONFIG["warnflags"] = ""
                CONFIG["debugflags"] = ""
                CONFIG["optflags"] = ""

                MAKEFILE_CONFIG = CONFIG.transform_values(&:dup)

                # Like Ruby's own RbConfig.expand, this modifies val in place, which mkmf relies on.
                def RbConfig.expand(val, config = CONFIG)
                  newval = val.gsub(/\\$\\$|\\$\\(([^()]+)\\)|\\$\\{([^{}]+)\\}/) do |match|
                    key = $1 || $2

                    if key.nil?
                      "$"
                    elsif (value = config[key])
                      config[key] = false # guards against recursive references
                      expanded = RbConfig.expand(value.dup, config)
                      config[key] = value
                      expanded
                    else
                      match
                    end
                  end

                  val.replace(newval) unless newval == val
                  val
                end

                CONFIG.each_value { |val| RbConfig.expand(val) }
              end

              CROSS_COMPILING = true
            RBCONFIG
          end
        end
      end
    end
  end
end
