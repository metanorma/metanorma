# frozen_string_literal: true

require "spec_helper"
require "yaml"

# A manifest entry that declares neither an identifier nor a file used
# to keep the random-UUID attribute default (the "no id supplied"
# sentinel) as its identifier when nothing anchored a real id, making
# collection output carry a different value on every run. The sentinel
# is now replaced by a SHA-256 over the manifest's own content at the
# manifest_identifier seam (byte-determinism, isodoc#920 acceptance
# class).
RSpec.describe Metanorma::Collection::Manifest do # rubocop:disable RSpec/SpecFilePathFormat
  let(:uuid_shape) do
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
  end

  def wrap(entries_yaml)
    config = Metanorma::Collection::Config::Config
      .from_yaml("manifest:\n#{entries_yaml.gsub(/^/, '  ')}").manifest
    collection = Metanorma::Collection.allocate
    described_class.new(config, collection, ".")
  end

  def entries_yaml
    <<~YAML
      entry:
        - title: Detached note
          type: precondition
        - title: Another note
          type: precondition
    YAML
  end

  def other_entries_yaml
    <<~YAML
      entry:
        - title: Detached note
          type: precondition
        - title: Different note
          type: precondition
    YAML
  end

  def identified_entries_yaml
    <<~YAML
      entry:
        - title: Detached note
          type: precondition
          identifier: ISO 1
    YAML
  end

  it "derives the same identifier for identical content across runs",
     :aggregate_failures do
    first = wrap(entries_yaml).config.identifier
    second = wrap(entries_yaml).config.identifier

    # UUID-shaped (the sentinel contract), but stable across runs —
    # the pre-fix default minted a fresh random UUID per instance.
    expect(first).to match(uuid_shape)
    expect(first).to eq(second)
    expect(first).to eq(wrap(entries_yaml).config.identifier)
  end

  it "derives different identifiers for different content" do
    other = wrap(other_entries_yaml).config.identifier

    expect(other).not_to eq(wrap(entries_yaml).config.identifier)
  end

  it "leaves a supplied identifier untouched and deterministically ids " \
     "the parent", :aggregate_failures do
    manifest = wrap(identified_entries_yaml)

    expect(manifest.config.entry.first.identifier).to eq("ISO 1")
    # The parent declares no id: the sentinel is replaced by the
    # deterministic UUID-v5-shaped digest of the subtree content.
    expect(manifest.config.identifier)
      .to eq(wrap(identified_entries_yaml).config.identifier)
  end
end
