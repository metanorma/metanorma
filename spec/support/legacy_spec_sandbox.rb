# frozen_string_literal: true

require "fileutils"
require "pathname"
require "tmpdir"

# The compile and collection specs restored from metanorma-legacy rewrite their
# inputs: they delete and regenerate spec/assets, spec/examples and
# spec/fixtures under the working directory (spec/compile/compile_spec.rb's
# clean_outputs removes spec/assets/*.xml outright) and they reach those
# directories through cwd-relative paths. They run against a throwaway copy of
# the three directories, chdir'd in per example, as metanorma-legacy's
# spec_helper ran them; every other spec in this gem keeps running in the
# repository root.
module LegacySpecSandbox
  ROOT = File.expand_path("../..", __dir__)

  SANDBOXED_FILES = %w[
    spec/a_run_first_spec.rb
    spec/iala_parity_spec.rb
    spec/metanorma/collection_image_relocation_spec.rb
    spec/support/bench/table_heavy_doc_spec.rb
  ].freeze

  SANDBOXED_PREFIXES = %w[
    spec/collection/
    spec/compile/
    spec/metanorma/collection/
    spec/metanorma/compile/
  ].freeze

  COPIES = %w[spec/assets spec/examples spec/fixtures].freeze

  # The flavour gems these specs compile through are consumer-declared, not
  # this gem's dependencies: a flavour registers itself with the compile and
  # collection layer. An example whose only failure is a missing one skips in
  # this gem's own bundle, on the same terms the lutaml plugin's specs skip.
  CONSUMER_FLAVOURS = %w[
    metanorma-iec
    metanorma-iho
    metanorma-iso
    metanorma-oiml
    metanorma-ribose
  ].freeze

  # An example's own exception never reaches an around hook - RSpec records it
  # inside example.run - so this gate sees the two shapes a NESTED hook raises:
  # spec_helper's RuntimeError for a SystemExit, and a restored spec's own
  # around hook re-raising an expectation. Both name the gem that is missing.
  def self.missing_flavour(exception)
    text = [exception&.message, exception&.cause&.message].join("\n")
    CONSUMER_FLAVOURS.find do |gem|
      text.include?("no `#{gem}` gem is installed") ||
        text.include?("cannot load such file -- #{gem}")
    end
  end

  # +require+ is the probe: this gem ships the generic flavour's entry file
  # itself, so a probe on the gem name - which is what the flavour loader
  # resolves - would report that flavour missing too.
  def self.flavour_in_bundle?(gem)
    flavours_in_bundle[gem] ||= begin
      require gem
      true
    rescue LoadError
      false
    end
  end

  def self.flavours_in_bundle
    @flavours_in_bundle ||= {}
  end
  private_class_method :flavours_in_bundle

  def self.sandboxed?(file_path)
    path = Pathname.new(File.expand_path(file_path))
      .relative_path_from(Pathname.new(ROOT)).to_s
    SANDBOXED_FILES.include?(path) ||
      SANDBOXED_PREFIXES.any? { |prefix| path.start_with?(prefix) }
  end

  def self.run(example)
    Dir.mktmpdir("rspec-") do |dir|
      COPIES.each do |assets|
        target = File.join(dir, assets)
        FileUtils.rm_rf(target)
        FileUtils.mkdir_p(target)
        FileUtils.cp_r(Dir.glob("#{assets}/*"), target)
      end
      Dir.chdir(dir) { example.run }
    end
  end
end

RSpec.configure do |config|
  config.around(:each) do |example|
    sandboxed = LegacySpecSandbox.sandboxed?(example.metadata[:file_path])
    sandboxed ? LegacySpecSandbox.run(example) : example.run
  rescue LoadError, RuntimeError, RSpec::Expectations::ExpectationNotMetError => e
    gem = sandboxed && LegacySpecSandbox.missing_flavour(e)
    raise unless gem

    skip "#{gem} is not in this bundle: the flavour is consumer-declared"
  end

  # Fontist's install/location work dominates the examples that exercise
  # Compile or the Collection renderer, and is irrelevant to all but the
  # examples that assert Fontist behaviour. Stub it out for the sandboxed
  # specs; those that exercise Fontist opt back in via the :fontist tag.
  config.before(:each) do |example|
    next unless LegacySpecSandbox.sandboxed?(example.metadata[:file_path])
    next if example.metadata[:fontist]

    allow(Metanorma::Util::FontistHelper)
      .to receive(:install_fonts).and_return(nil)
    allow(Metanorma::Util::FontistHelper)
      .to receive(:location_manifest).and_return(nil)
  end
end
