# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Collection::OutputLayout do
  let(:collection) { Metanorma::Document::Collection }
  let(:graph) { collection_section_graph }
  let(:entries) do
    collection::View.new(
      name: "clauses", query: collection::NodeQuery.new(kind: "clause"),
    ).entries(graph)
  end

  def layout(**attributes)
    collection::OutputLayout.new(name: "layout", **attributes)
  end

  describe "per-entry strategies" do
    it "maps each entry to a route deterministically" do
      result = layout(strategy: "one-entry-per-route",
                      path_template: "{kind}/{slug}.html").envelopes(entries)

      expect(result).to be_valid
      expect(result.diagnostics).to be_empty
      expect(result.paths)
        .to eq(%w[clause/clause-1.html clause/clause-2.html
                  clause/clause-3.html])
      expect(result.envelopes.map { |envelope| envelope.entries.length })
        .to eq([1, 1, 1])
      expect(result.envelopes.first.entries.first.node).to equal(entries.first.node)
      expect(result.envelopes.map(&:node_ids))
        .to eq([["clause-1"], ["clause-2"], ["clause-3"]])

      repeat = layout(strategy: "one-entry-per-route",
                      path_template: "{kind}/{slug}.html").envelopes(entries)
      expect(repeat.paths).to eq(result.paths)
    end

    it "supports one-entry-per-file and ancestor path templates" do
      result = layout(strategy: "one-entry-per-file",
                      path_template: "{ancestor_path}/{id}.html").envelopes(entries)

      expect(result).to be_valid
      expect(result.paths.first)
        .to eq("pub/ed/part-a/section-1/clause-1.html")
      expect(result.paths.last)
        .to eq("pub/ed/part-a/section-2/clause-3.html")
      expect(result.envelopes.first.path)
        .to include("section-1/clause-1")
    end
  end

  describe "grouped and single-publication strategies" do
    it "groups entries by parent into one envelope per group" do
      result = layout(strategy: "grouped", group_by: "parent",
                      path_template: "sections/{group}/index.html")
        .envelopes(entries)

      expect(result).to be_valid
      expect(result.paths)
        .to eq(%w[sections/section-1/index.html
                  sections/section-2/index.html])
      expect(result.envelopes.map(&:key)).to eq(%w[section-1 section-2])
      expect(result.envelopes.map(&:node_ids))
        .to eq([%w[clause-1 clause-2], ["clause-3"]])
    end

    it "groups entries by a metadata field" do
      metadata_entries = collection::View.new(
        name: "clauses", query: collection::NodeQuery.new(kind: "clause"),
      ).entries(graph)
      result = layout(strategy: "grouped", group_by: "metadata.status",
                      path_template: "{group}/{id}.html")
        .envelopes(metadata_entries)

      expect(result.paths).to eq(%w[normative/clause-1.html
                                    informative/clause-2.html])
      expect(result.envelopes.map { |envelope| envelope.entries.first.node.id })
        .to eq(%w[clause-1 clause-2])
      expect(result.envelopes.last.node_ids).to eq(["clause-2"])
    end

    it "reports orphan entries that have no group key" do
      all_entries = collection::View.new(
        name: "all", query: collection::NodeQuery.new,
      ).entries(graph)
      result = layout(strategy: "grouped", group_by: "parent",
                      path_template: "groups/{group}.html").envelopes(all_entries)

      orphan = result.diagnostics.find { |diagnostic| diagnostic.code == "orphan_entry" }
      expect(orphan).not_to be_nil
      expect(orphan.subject).to eq("pub")
      expect(orphan.details["reason"]).to eq("missing_group_key")
      expect(result).not_to be_valid
    end

    it "places all entries in one publication envelope" do
      result = layout(strategy: "single-publication",
                      path_template: "publication.pdf").envelopes(entries)

      expect(result).to be_valid
      expect(result.paths).to eq(["publication.pdf"])
      expect(result.envelopes.length).to eq(1)
      envelope = result.envelopes.first
      expect(envelope.entries.map { |entry| entry.node.id })
        .to eq(%w[clause-1 clause-2 clause-3])
      expect(envelope.entries.first.node).to equal(entries.first.node)
    end
  end

  describe "path diagnostics" do
    it "reports path collisions and keeps the first deterministic envelope" do
      result = layout(strategy: "one-entry-per-route",
                      path_template: "{kind}.html").envelopes(entries)

      expect(result.paths).to eq(["clause.html"])
      collisions = result.diagnostics.select do |diagnostic|
        diagnostic.code == "path_collision"
      end
      expect(collisions.length).to eq(2)
      expect(collisions.first.subject).to eq("clause.html")
      expect(collisions.first.details["entry_ids"])
        .to eq(%w[clause-1 clause-2])
      expect(result).not_to be_valid
    end

    it "reports an empty selection" do
      result = layout(strategy: "one-entry-per-route").envelopes([])

      expect(result.envelopes).to be_empty
      expect(result.error_codes).to include("empty_view")
      expect(result).not_to be_valid
    end

    it "reports unknown template tokens and unplaced entries" do
      invalid_layout = layout(strategy: "one-entry-per-route",
                              path_template: "{bogus}.html")
      expect(invalid_layout.validate.error_codes)
        .to include("unknown_path_token")

      result = invalid_layout.envelopes(entries)
      expect(result.error_codes).to include("unknown_path_token")
      expect(result.error_codes).to include("orphan_entry")
      expect(result.envelopes).to be_empty
    end

    it "rejects unsafe paths" do
      relative = layout(strategy: "one-entry-per-route",
                        path_template: "../escape/{id}.html")
      escape_result = relative.envelopes(entries)
      expect(escape_result.envelopes).to be_empty
      expect(escape_result.diagnostics.map(&:code))
        .to all(eq("invalid_path"))
      expect(escape_result.diagnostics.first.details["reason"])
        .to eq("relative segment not allowed")

      absolute = layout(strategy: "one-entry-per-route",
                        path_template: "/abs/{id}.html")
      absolute_result = absolute.envelopes(entries)
      expect(absolute_result.envelopes).to be_empty
      expect(absolute_result.diagnostics.first.details["reason"])
        .to eq("absolute path")
    end

    it "validates layout strategy and grouped configuration" do
      expect(layout(strategy: "nonsense").validate.error_codes)
        .to include("unknown_layout_strategy")
      expect(layout(strategy: "grouped").validate.error_codes)
        .to include("missing_group_by")
    end
  end

  describe "serialization" do
    it "round-trips layout results through YAML" do
      result = layout(strategy: "one-entry-per-route",
                      path_template: "{kind}/{slug}.html").envelopes(entries)
      parsed = collection::LayoutResult.from_yaml(result.to_yaml)

      expect(parsed.paths).to eq(result.paths)
      expect(parsed.envelopes.first.entries.first.node.id).to eq("clause-1")
      expect(parsed.envelopes.first.entries.first.ancestors.map(&:id))
        .to eq(%w[pub ed part-a section-1])
      expect(parsed).to be_valid
    end
  end
end
