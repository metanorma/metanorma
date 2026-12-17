# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe Metanorma::Document::RenderingContract do
  let(:contract) { described_class.canonical }

  def typescript_source
    described_class.to_typescript(contract)
  end

  def const_array(source, name)
    match = source.match(
      /^export const #{Regexp.escape(name)} = (\[[^\n]*\]) as const$/,
    )
    raise "missing generated constant #{name}" unless match

    JSON.parse(match[1])
  end

  def block_types_from(source)
    section = source.split("export const BLOCK_TYPES: BlockTypeSpec[] = ", 2)
      .last.split("export const INLINE_TYPES", 2).first
    section.scan(/nodeType: "([^"]+)"/).flatten
  end

  describe "canonical contract" do
    it "declares schema and contract versions" do
      expect(contract.schema_version).to eq("1.0")
      expect(contract.contract_version).to eq("1.0")
    end

    it "lists every section, block, inline, mark and slot type" do
      expect(contract.section_types).to eq(
        %w[clause annex content_section abstract foreword introduction
           acknowledgements terms definitions references bibliography
           preface sections],
      )
      expect(contract.block_types).to eq(
        %w[paragraph floating_title quote review sourcecode admonition note
           example figure image table ordered_list bullet_list dl formula
           footnotes],
      )
      expect(contract.inline_types).to eq(%w[text soft_break footnote_marker])
      expect(contract.mark_types).to eq(
        %w[emphasis strong subscript superscript code underline strike
           smallcap link xref eref footnote stem concept bcp14 span ruby],
      )
      expect(contract.slot_types).to include(
        "content", "title", "label", "caption", "summary", "notes",
        "footnotes", "attribution", "subfigures", "key", "annotations"
      )
      expect(contract.structural).to include(
        "doc", "list_item", "dt", "dd", "table_head", "table_body",
        "table_foot", "table_row", "table_cell"
      )
    end

    it "has no duplicate type or attribute names" do
      %i[section_types block_types inline_types mark_types slot_types
         attr_names].each do |list|
        names = contract.public_send(list)
        expect(names.uniq).to eq(names)
      end
    end

    it "declares every attribute referenced by a node spec" do
      referenced = contract.blocks.flat_map(&:attrs) +
        contract.sections.flat_map(&:attrs) +
        contract.marks.flat_map(&:attrs) +
        contract.inline.flat_map(&:attrs)
      expect(referenced - contract.attr_names).to be_empty
    end

    it "declares every slot referenced by a node spec" do
      referenced = contract.blocks.flat_map(&:slots) +
        contract.sections.flat_map(&:slots)
      expect(referenced - contract.slot_types).to be_empty
    end
  end

  describe "Ruby renderer conformance" do
    it "matches the mirror format registrations and handler modules" do
      report = contract.conformance_report
      expect(report).to be_conforming
      expect(report.missing_mark_registrations).to be_empty
      expect(report.missing_handlers).to be_empty
    end

    it "reports a mark whose Ruby element is not registered" do
      bogus = described_class::MarkSpec.new(
        node_type: "bogus",
        html_tag: "span",
        ruby_element: "Metanorma::Document::Components::Inline::NopeElement",
      )
      modified = described_class.new(
        schema_version: contract.schema_version,
        contract_version: contract.contract_version,
        sections: contract.sections,
        blocks: contract.blocks,
        inline: contract.inline,
        marks: contract.marks + [bogus],
        slots: contract.slots,
        attrs: contract.attrs,
        structural: contract.structural,
      )

      report = described_class::Conformance.check(modified)
      expect(report.conforming?).to be(false)
      expect(report.missing_mark_registrations).to eq(["bogus"])
      expect(report.missing_handlers).to be_empty
    end

    it "reports a handler that the Ruby mirror renderer does not implement" do
      bogus = described_class::BlockSpec.new(
        node_type: "bogus_block",
        css_class: "mn-bogus",
        ruby_handler: "list.nonexistent",
      )
      modified = described_class.new(
        schema_version: contract.schema_version,
        contract_version: contract.contract_version,
        sections: contract.sections,
        blocks: contract.blocks + [bogus],
        inline: contract.inline,
        marks: contract.marks,
        slots: contract.slots,
        attrs: contract.attrs,
        structural: contract.structural,
      )

      report = described_class::Conformance.check(modified)
      expect(report.conforming?).to be(false)
      expect(report.missing_handlers).to eq(["list.nonexistent"])
    end
  end

  describe "TypeScript generation" do
    it "is deterministic for the same contract" do
      first = described_class.to_typescript(contract)
      second = described_class.to_typescript(described_class.canonical)
      expect(first).to eq(second)
    end

    it "covers every Ruby type list in the generated TypeScript bindings" do
      source = typescript_source
      expect(const_array(source, "MARK_TYPES")).to eq(contract.mark_types)
      expect(const_array(source, "SECTION_TYPES")).to eq(contract.section_types)
      expect(const_array(source, "INLINE_TYPES")).to eq(contract.inline_types)
      expect(const_array(source, "SLOT_TYPES")).to eq(contract.slot_types)
      expect(const_array(source, "ATTR_NAMES")).to eq(contract.attr_names)
      expect(const_array(source, "STRUCTURAL_TYPES")).to eq(contract.structural)
      expect(block_types_from(source)).to eq(contract.block_types)
    end

    it "emits block CSS classes, section metadata and mark specs" do
      source = typescript_source
      contract.blocks.each do |spec|
        expect(source).to include(
          "rubyCssClass: #{JSON.generate(spec.css_class)}",
        )
      end
      contract.sections.each do |spec|
        expect(source).to include(
          "#{spec.node_type}: { tag: \"#{spec.html_tag}\", " \
          "headingTag: \"#{spec.heading_tag}\", " \
          "headingClass: \"#{spec.heading_class}\" }",
        )
      end
      contract.marks.each do |spec|
        expect(source).to include("nodeType: \"#{spec.node_type}\"")
        expect(source).to include("htmlTag: \"#{spec.html_tag}\"")
      end
    end

    it "matches the committed TypeScript file" do
      path = described_class::Artifacts.absolute(
        described_class::Artifacts::TYPESCRIPT_PATH,
      )
      expect(File.read(path)).to eq(described_class.to_typescript)
    end
  end

  describe "JSON Schema generation" do
    it "is deterministic and describes the contract attributes" do
      first = described_class.to_json_schema
      expect(first).to eq(described_class.to_json_schema)
      schema = JSON.parse(first)
      expect(schema["$schema"]).to eq(
        Metanorma::Document::JsonSchema::DRAFT,
      )
      expect(schema["properties"].keys).to eq(
        described_class.attributes.keys.map(&:to_s),
      )
      expect(schema["$defs"].keys).to include(
        "SectionSpec", "BlockSpec", "InlineSpec", "MarkSpec",
        "SlotSpec", "AttrSpec"
      )
      expect(schema["$defs"]["BlockSpec"]["properties"].keys).to include(
        "node_type", "css_class", "attrs", "children", "slots"
      )
    end

    it "matches the committed schema file" do
      path = described_class::Artifacts.absolute(
        described_class::Artifacts::RENDERING_SCHEMA_PATH,
      )
      expect(File.read(path)).to eq(described_class.to_json_schema)
    end

    it "has no stale generated artifacts" do
      expect(described_class::Artifacts.stale).to be_empty
    end
  end
end
