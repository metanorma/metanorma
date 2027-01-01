# frozen_string_literal: true

require_relative "../../spec_helper"
require "metanorma/document/reference"
require "tmpdir"

RSpec.describe Metanorma::Document::Reference do
  let(:fixtures) { File.expand_path("../../fixtures", __dir__) }
  let(:assets) { File.expand_path("../../assets", __dir__) }
  let(:attribute_svg) { File.join(fixtures, "invalid_svg_attribute.svg") }
  let(:aria_label_svg) { File.join(fixtures, "invalid_svg_aria_label.svg") }
  let(:text_svg) { File.join(fixtures, "invalid_svg_text.svg") }
  let(:malformed_svg) { File.join(fixtures, "malformed_svg_unclosed.svg") }
  let(:valid_svg) { File.join(assets, "test.svg") }

  describe Metanorma::Document::Reference::Node do
    it "starts unchecked and checks the referenced file's existence" do
      node = described_class.new(target: valid_svg)
      expect(node.status).to eq "unchecked"
      expect(node).to be_unchecked

      node.check!
      expect(node.status).to eq "checked"
      expect(node.checked?).to be true
      expect(node.resolved_path).to eq File.expand_path(valid_svg)
      expect(node.media_type).to eq "image/svg+xml"
    end

    it "records a missing-file diagnostic and missing status" do
      node = described_class.new(target: "no-such-file-#{Process.pid}.svg",
                                 base_dir: fixtures)
      result = node.validate!(repair: true)
      expect(node.status).to eq "missing"
      expect(node).to be_missing
      expect(result.valid?).to be false
      diagnostic = node.diagnostics.find { |d| d.rule_id == "REF_FILE_MISSING" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.policy).to eq "error"
      expect(diagnostic.source_span.file).to include("no-such-file")
    end

    it "validates a valid SVG through the default registry and caches metadata only" do
      cache = Metanorma::Document::Reference::Cache.new
      node = described_class.new(target: valid_svg)
      result = node.validate!(cache: cache)
      expect(node.status).to eq "validated"
      expect(node).to be_valid
      expect(node.validator).to eq "svg"
      expect(result.valid?).to be true
      expect(result.diagnostics).to be_empty
      expect(cache.size).to eq 1
      expect(cache.values.first.content).to be_nil
    end

    it "repairs an illegal XML 1.0 character in an attribute with path and position" do
      node = described_class.new(target: attribute_svg)
      result = node.validate!(repair: true, include_content: true)

      expect(node.status).to eq "validated"
      expect(result.valid?).to be true
      expect(result.content).not_to include("\u0001")
      doc = Moxml.parse(result.content)
      expect(doc.xpath("//m:g/@class", "m" => "http://www.w3.org/2000/svg").first.text)
        .to eq "shapebody"

      diagnostic = result.diagnostics.find { |d| d.rule_id == "STANDOC_77" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.policy).to eq "warning"
      expect(diagnostic.source_span.file).to eq File.expand_path(attribute_svg)
      expect(diagnostic.source_span.line).to eq 4
      line = File.binread(attribute_svg).force_encoding("UTF-8").lines[3]
      expect(diagnostic.source_span.column).to eq(line.index("\u0001") + 1)
      expect(diagnostic.remediation).to eq "svg.illegal_character_removed"
    end

    it "repairs the figure-1.svg pattern (U+0001 in aria-label)" do
      node = described_class.new(target: aria_label_svg)
      result = node.validate!(repair: true, include_content: true)

      expect(result.valid?).to be true
      expect(result.content).not_to include("\u0001")
      doc = Moxml.parse(result.content)
      expect(doc.xpath("//m:g/@aria-label",
                       "m" => "http://www.w3.org/2000/svg").first.text)
        .to include("Common")
      repair = result.diagnostics.find { |d| d.rule_id == "STANDOC_77" }
      expect(repair.source_span.file).to eq File.expand_path(aria_label_svg)
      expect(repair.source_span.line).to eq 4
    end

    it "repairs an illegal XML 1.0 character in text content" do
      node = described_class.new(target: text_svg)
      result = node.validate!(repair: true, include_content: true)
      expect(result.valid?).to be true
      expect(result.content).not_to include("\u0001")
      doc = Moxml.parse(result.content)
      expect(doc.xpath("//m:text", "m" => "http://www.w3.org/2000/svg").first.text)
        .to eq "AB"
    end

    it "reports an unrepairable malformed SVG as a structured error with path and position" do
      node = described_class.new(target: malformed_svg)
      result = node.validate!(repair: true, include_content: true)

      expect(node.status).to eq "invalid"
      expect(node).not_to be_valid
      expect(result.valid?).to be false
      expect(result.content).to be_nil
      diagnostic = result.diagnostics.find { |d| d.rule_id == "STANDOC_78" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.policy).to eq "error"
      expect(diagnostic.source_span.file).to eq File.expand_path(malformed_svg)
      expect(diagnostic.source_span.line).to be >= 4
    end

    it "reuses a cached validation result without re-reading content" do
      cache = Metanorma::Document::Reference::Cache.new
      first = described_class.new(target: attribute_svg)
      first.validate!(cache: cache, repair: true)
      expect(cache.size).to eq 1
      cached = cache.values.first

      second = described_class.new(target: attribute_svg)
      result = second.validate!(cache: cache, repair: true)
      expect(result).to equal(cached)
      expect(second.status).to eq "validated"
      expect(cache.size).to eq 1
    end
  end

  describe Metanorma::Document::Reference::ValidatorRegistry do
    it "looks validators up by media type (parameters stripped) and extension" do
      custom = Class.new do
        def name
          "custom"
        end

        def media_types
          ["application/x-custom"]
        end

        def extensions
          ["cst"]
        end

        def validate(_path, **_options)
          Metanorma::Document::Reference::ValidationResult.new(
            valid: true, diagnostics: []
          )
        end
      end.new
      registry = described_class.new.register(custom)

      expect(registry.for_media_type("application/x-custom; charset=utf-8"))
        .to equal(custom)
      expect(registry.for_extension(".CST")).to equal(custom)
      expect(registry.validator_for(path: "data/dir/file.cst")).to equal(custom)
      expect(registry.validators).to eq [custom]
    end

    it "registers the SVG and structured validators in the default registry" do
      registry = Metanorma::Document::Reference.default_registry
      expect(registry.for_media_type("image/svg+xml").name).to eq "svg"
      expect(registry.for_extension("svg").name).to eq "svg"
      expect(registry.for_media_type("application/json").name).to eq "structured"
      expect(registry.for_extension("lml").name).to eq "structured"
    end
  end

  describe Metanorma::Document::Reference::Validators::Structured do
    around do |example|
      Dir.mktmpdir("reference-structured") do |dir|
        @dir = dir
        example.run
      end
    end

    it "reports a JSON syntax error with file, line and column" do
      path = File.join(@dir, "data.json")
      File.write(path, "{\n  \"ok\": true,\n  bad\n}\n")
      node = Metanorma::Document::Reference::Node.new(target: path)
      result = node.validate!(include_content: true)

      expect(node.status).to eq "invalid"
      expect(result.valid?).to be false
      diagnostic = result.diagnostics.find { |d| d.rule_id == "REF_JSON_PARSE" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.source_span.file).to eq File.expand_path(path)
      expect(diagnostic.source_span.line).to eq 3
      expect(diagnostic.source_span.column).to be_a(Integer)
    end

    it "reports a YAML syntax error with file, line and column" do
      path = File.join(@dir, "data.yaml")
      File.write(path, "items: [1,\n  bad: 2\n")
      node = Metanorma::Document::Reference::Node.new(target: path)
      result = node.validate!

      expect(result.valid?).to be false
      diagnostic = result.diagnostics.find { |d| d.rule_id == "REF_YAML_PARSE" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.source_span.line).to be_a(Integer)
      expect(diagnostic.source_span.column).to be_a(Integer)
    end

    it "checks a Lutaml model's required attributes as schema diagnostics" do
      model = Class.new(Lutaml::Model::Serializable) do
        attribute :name, :string, required: true
        yaml do
          map "name", to: :name
        end
      end
      path = File.join(@dir, "model.lml")
      File.write(path, "other: value\n")
      node = Metanorma::Document::Reference::Node.new(target: path)
      result = node.validate!(model: model)

      expect(result.valid?).to be false
      diagnostic = result.diagnostics.find { |d| d.rule_id == "REF_SCHEMA" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.message).to include("name")
      expect(diagnostic.policy).to eq "error"
    end
  end

  describe ".validate" do
    it "returns a validated node for an existing SVG and an invalid node otherwise" do
      valid = described_class.validate(valid_svg, repair: true)
      expect(valid.status).to eq "validated"
      expect(valid.valid?).to be true

      invalid = described_class.validate(malformed_svg, repair: true)
      expect(invalid.status).to eq "invalid"
      expect(invalid.diagnostics.map(&:rule_id)).to include("STANDOC_78")
    end
  end

  describe "Ceradoc image reference edges" do
    it "builds a reference node from a Ceradoc CoreModel::Image edge" do
      image = Ceradoc::CoreModel::Image.new(
        src: "invalid_svg_text.svg", alt: "Figure"
      )
      edge = image.edges.first
      expect(edge.kind).to eq "image_ref"

      node = Metanorma::Document::Reference::Node.from_edge(
        edge, base_dir: fixtures
      )
      expect(node.target).to eq "invalid_svg_text.svg"
      expect(node.kind).to eq "image_ref"
      result = node.validate!(repair: true, include_content: true)
      expect(node.status).to eq "validated"
      expect(result.content).not_to include("\u0001")
    end
  end
end
