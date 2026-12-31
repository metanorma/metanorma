# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"
require "fileutils"

# Under plain RubyGems (no Bundler), activating a gem whose runtime
# dependency matches more than one installed version leaves the choice in
# Gem::Specification.unresolved_deps. While that hash is non-empty, every
# require whose file is not in an active gem searches the unresolved
# dependency tree; with several installed versions of each gem that search
# takes minutes. lib/metanorma/activation.rb resolves the deferred
# dependencies as metanorma loads.
RSpec.describe Metanorma::Activation do
  let(:repo_root) { File.expand_path("../..", __dir__) }
  let(:activation_source) do
    File.read(File.join(repo_root, "lib/metanorma/activation.rb"))
  end

  def write_gem(home, name, version, dependencies: [], files: {})
    spec = Gem::Specification.new do |s|
      s.name = name
      s.version = version
      s.summary = name
      s.authors = ["Test"]
      s.files = files.keys
      s.require_paths = ["lib"]
      dependencies.each { |dep_name, req| s.add_dependency(dep_name, req) }
    end
    FileUtils.mkdir_p(File.join(home, "specifications"))
    File.write(File.join(home, "specifications", "#{name}-#{version}.gemspec"),
               spec.to_ruby)
    files.each do |relative_path, content|
      path = File.join(home, "gems", "#{name}-#{version}", relative_path)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
  end

  def write_gem_home(home)
    write_gem(home, "metanorma", "3.0.0",
              dependencies: [["alpha", ">= 0"], ["plugin", ">= 0"],
                             ["shared", "~> 2.0"]],
              files: {
                "lib/metanorma.rb" => <<~RUBY,
                  require_relative "metanorma/activation"
                  require "set"
                  require "alpha"
                RUBY
                "lib/metanorma/activation.rb" => activation_source,
              })
    write_gem(home, "alpha", "1.0.0",
              files: { "lib/alpha.rb" => "Alpha = \"1.0.0\"\n" })
    write_gem(home, "alpha", "2.0.0", dependencies: [["beta", ">= 0"]],
              files: { "lib/alpha.rb" => "Alpha = \"2.0.0\"\n" })
    write_gem(home, "beta", "1.0.0",
              files: { "lib/beta.rb" => "Beta = true\n" })
    write_gem(home, "beta", "2.0.0",
              files: { "lib/beta.rb" => "Beta = true\n" })
    write_gem(home, "shared", "2.0.0",
              files: { "lib/shared.rb" => "Shared = true\n" })
    write_gem(home, "plugin", "1.0.0", dependencies: [["blocked", ">= 0"]],
              files: { "lib/plugin.rb" => "Plugin = true\n" })
    %w[1.0.0 2.0.0].each do |version|
      write_gem(home, "blocked", version,
                dependencies: [["shared", "~> 1.0"]],
                files: { "lib/blocked.rb" => "Blocked = true\n" })
    end
  end

  let(:script) do
    <<~RUBY
      gem "metanorma", "3.0.0"
      if Gem::Specification.unresolved_deps.empty?
        raise "expected deferred dependencies"
      end
      module Gem
        class Specification
          class << self
            def find_in_unresolved_tree(path)
              raise "crawled unresolved tree for \#{path}"
            end
          end
        end
      end
      require "metanorma"
      unless Gem::Specification.unresolved_deps.empty?
        remaining = Gem::Specification.unresolved_deps.keys.inspect
        raise "unresolved dependencies remain: \#{remaining}"
      end
      require "set"
      require "json"
      raise "alpha was not activated" unless Alpha == "2.0.0"
      raise "blocked was activated" if Gem.loaded_specs.key?("blocked")
      begin
        require "blocked"
        raise "require of blocked succeeded"
      rescue Gem::LoadError
        puts "ok"
      end
    RUBY
  end

  it "activates the deferred dependency set when metanorma loads" do
    Dir.mktmpdir do |dir|
      home = File.join(dir, "gemhome")
      write_gem_home(home)
      env = {
        "RUBYOPT" => nil, "RUBYLIB" => nil,
        "BUNDLE_GEMFILE" => nil, "BUNDLE_PATH" => nil, "BUNDLER_SETUP" => nil,
        "GEM_HOME" => home, "GEM_PATH" => home,
      }
      output, error, status = Open3.capture3(env, RbConfig.ruby, "-e", script,
                                              unsetenv_others: true)
      expect(status).to be_success, error
      expect(output).to eq("ok\n")
    end
  end

  let(:activation_require) do
    %r{^require_relative "(?:metanorma/|(?:\.\./)?)activation"$}
  end

  %w[
    lib/metanorma.rb
    lib/metanorma/core.rb
    lib/metanorma/standoc.rb
    lib/metanorma/html.rb
    lib/metanorma/document.rb
    lib/metanorma/mirror.rb
    lib/metanorma/mko.rb
    lib/metanorma/generic.rb
    lib/metanorma/docx.rb
    lib/metanorma/compile/compile.rb
  ].each do |entry|
    it "loads the activation hook from #{entry}" do
      source = File.read(File.join(repo_root, entry))
      expect(source).to match(activation_require)
    end
  end
end
