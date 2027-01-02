require_relative "../../spec_helper"
require "tmpdir"

# Minimal isodoc-shaped double for boilerplate_snippet_convert.
# - populate_template: returns the input verbatim, or applies the
#   substitutions hash if provided.
# - i18n.l10n: returns the input verbatim, or applies an injected transform.
class IsodocDouble
  attr_reader :i18n

  def initialize(substitutions: {}, l10n: nil)
    @substitutions = substitutions
    @i18n = I18nDouble.new(l10n)
  end

  def populate_template(text, _options)
    @substitutions.reduce(text) { |t, (k, v)| t.gsub(k, v) }
  end
end

class I18nDouble
  def initialize(transform)
    @transform = transform
  end

  def l10n(text, _lang, _script)
    @transform ? @transform.call(text) : text
  end
end

# A faux <sections> document returned by the stubbed model conversion,
# so adoc2xml's `Moxml.parse(c).at("//xmlns:sections")` resolves cleanly.
SECTIONS_XML = <<~XML.freeze
  <doc xmlns="http://example.com/x">
    <sections><p>SENTINEL</p></sections>
  </doc>
XML

# Includer class that overrides the cleanup hook, modelling standoc's pattern.
class BoilerplateIncluderWithOverride
  include Metanorma::Core::Boilerplate

  attr_accessor :cleanup_calls

  def boilerplate_snippet_cleanup(node)
    @cleanup_calls = (@cleanup_calls || 0) + 1
    node
  end
end

RSpec.describe Metanorma::Core::Boilerplate do
  let(:isodoc) { IsodocDouble.new }

  before do
    allow(described_class).to receive(:isolated_model_convert)
      .and_return(SECTIONS_XML)
  end

  describe ".boilerplate_snippet_convert" do
    it "Liquid-substitutes via isodoc.populate_template before conversion" do
      iso = IsodocDouble.new(
        substitutions: { "{{x}}" => "S", "{{n}}" => "97" },
      )
      seen = nil
      allow(described_class).to receive(:isolated_model_convert) do |content, _opts|
        seen = content
        SECTIONS_XML
      end
      described_class.boilerplate_snippet_convert(
        "IHO {{x}}-{{n}}", iso,
        lang: "en", script: "Latn", backend: :html5,
      )
      expect(seen).to include("IHO S-97")
    end

    it "passes the backend kwarg through to isolated_model_convert" do
      seen = nil
      allow(described_class).to receive(:isolated_model_convert) do |_content, opts|
        seen = opts
        SECTIONS_XML
      end
      described_class.boilerplate_snippet_convert(
        "X", isodoc, lang: "en", script: "Latn", backend: :standoc,
      )
      expect(seen[:backend]).to eq(:standoc)
    end

    it "applies isodoc.i18n.l10n to the cleaned output and returns the string" do
      iso = IsodocDouble.new(l10n: ->(text) { "[L10N]#{text}" })
      out = described_class.boilerplate_snippet_convert(
        "X", iso, lang: "en", script: "Latn", backend: :html5,
      )
      expect(out).to start_with("[L10N]")
      expect(out).to include("SENTINEL")
    end
  end

  describe "#boilerplate_snippet_cleanup hook" do
    it "is identity by default" do
      includer = Class.new { include Metanorma::Core::Boilerplate }.new
      node = moxml_tree("<root/>").root
      expect(includer.boilerplate_snippet_cleanup(node)).to equal(node)
    end

    it "is invoked exactly once by boilerplate_snippet_convert (override path)" do
      includer = BoilerplateIncluderWithOverride.new
      allow_any_instance_of(BoilerplateIncluderWithOverride)
        .to receive(:isolated_model_convert).and_return(SECTIONS_XML)
      includer.boilerplate_snippet_convert(
        "X", isodoc, lang: "en", script: "Latn", backend: :html5,
      )
      expect(includer.cleanup_calls).to eq(1)
    end
  end

  describe ".docidentifier_boilerplate_isodoc" do
    let(:doc) do
      moxml_tree(<<~XML)
        <bibdata>
          <docidentifier boilerplate="true">{{x}}-97</docidentifier>
          <docidentifier boilerplate="false">RAW-VALUE</docidentifier>
          <docidentifier>NO-ATTR</docidentifier>
        </bibdata>
      XML
    end

    it "substitutes only docidentifiers with boilerplate='true' " \
       "and removes the attribute from all matched elements" do
      # Echo the post-Liquid input back through the conversion stub so we
      # can assert on substituted text rather than the SECTIONS_XML sentinel.
      allow(described_class).to receive(:isolated_model_convert) do |content, _opts|
        body = content.split("\n\n").last.to_s.strip
        %(<doc xmlns="http://x"><sections><p>#{body}</p></sections></doc>)
      end
      iso = IsodocDouble.new(substitutions: { "{{x}}" => "S" })
      described_class.docidentifier_boilerplate_isodoc(
        doc, iso, lang: "en", script: "Latn", backend: :html5,
      )
      ids = doc.xpath("//docidentifier")
      expect(ids[0].text).to include("S-97")
      expect(ids[0].attributes).not_to include("boilerplate")
      expect(ids[1].text).to eq("RAW-VALUE")
      expect(ids[1].attributes).not_to include("boilerplate")
      expect(ids[2].text).to eq("NO-ATTR")
    end

    describe ".docidentifier_templates?" do
      it "returns true when at least one boilerplate=true element is present" do
        d = moxml_tree(
          "<bibdata><docidentifier boilerplate='true'>X</docidentifier></bibdata>",
        )
        expect(described_class.docidentifier_templates?(d)).to be true
      end

      it "returns false for boilerplate=false (just a marker, not a template)" do
        d = moxml_tree(
          "<bibdata><docidentifier boilerplate='false'>X</docidentifier></bibdata>",
        )
        expect(described_class.docidentifier_templates?(d)).to be false
      end

      it "returns false when there is no @boilerplate attribute" do
        d = moxml_tree("<bibdata><docidentifier>X</docidentifier></bibdata>")
        expect(described_class.docidentifier_templates?(d)).to be false
      end
    end

    it "removes <docidentifier> when the rendered template is blank" do
      doc3 = moxml_tree(<<~XML)
        <bibdata>
          <docidentifier boilerplate="true">{{x}}</docidentifier>
          <docidentifier boilerplate="true">{{x}}-97</docidentifier>
        </bibdata>
      XML
      allow(described_class).to receive(:isolated_model_convert) do |content, _opts|
        body = content.split("\n\n").last.to_s.strip
        %(<doc xmlns="http://x"><sections><p>#{body}</p></sections></doc>)
      end
      iso = IsodocDouble.new(substitutions: { "{{x}}" => "" })
      described_class.docidentifier_boilerplate_isodoc(
        doc3, iso, lang: "en", script: "Latn", backend: :html5,
      )
      ids = doc3.xpath("//docidentifier")
      expect(ids.size).to eq(1)
      expect(ids[0].text).to include("-97")
    end

    it "is a no-op when there are no @boilerplate docidentifiers" do
      doc2 = moxml_tree(
        "<bibdata><docidentifier>NO-ATTR</docidentifier></bibdata>",
      )
      expect(described_class).not_to receive(:isolated_model_convert)
      described_class.docidentifier_boilerplate_isodoc(
        doc2, IsodocDouble.new,
        lang: "en", script: "Latn", backend: :html5,
      )
    end
  end

  describe ".adoc2xml" do
    it "returns input verbatim when input is already valid XML" do
      xml = "<root xmlns='http://example.com'><p>hi</p></root>"
      expect(described_class.adoc2xml(xml, :html5)).to eq(xml)
    end

    it "wraps plain text in dummy headless document and extracts //sections" do
      seen = nil
      allow(described_class).to receive(:isolated_model_convert) do |content, _opts|
        seen = content
        SECTIONS_XML
      end
      node = described_class.adoc2xml("Hello", :html5)
      expect(node).to be_a(Moxml::Node)
      expect(node.name).to eq("sections")
      expect(seen).to include("= X")
      expect(seen).to include(":semantic-metadata-headless: true")
      expect(seen).to include("Hello")
    end

    it "adds :flush-caches: only when flush_caches: true" do
      seen = []
      allow(described_class).to receive(:isolated_model_convert) do |content, _opts|
        seen << content
        SECTIONS_XML
      end
      described_class.adoc2xml("X", :html5, flush_caches: true)
      described_class.adoc2xml("X", :html5, flush_caches: false)
      expect(seen[0]).to include(":flush-caches:")
      expect(seen[1]).not_to include(":flush-caches:")
    end
  end

  describe ".isolated_model_convert" do
    before do
      allow(described_class).to receive(:isolated_model_convert)
        .and_call_original
    end

    it "converts a snippet through the model front end" do
      Dir.mktmpdir do |dir|
        xml = described_class.isolated_model_convert(
          "Hello", backend: :standoc, localdir: dir,
        )
        expect(xml).to include("Hello")
      end
    end

    it "returns an inline fragment for doctype: :inline" do
      Dir.mktmpdir do |dir|
        xml = described_class.isolated_model_convert(
          "*Hello*", backend: :standoc, localdir: dir, doctype: :inline,
        )
        expect(xml).to include("Hello")
        expect(xml).not_to include("<sections")
      end
    end

    it "returns a wrapped Moxml document for as_document: true" do
      Dir.mktmpdir do |dir|
        doc = described_class.isolated_model_convert(
          "= X\n\nHello *world*\n",
          backend: :standoc, localdir: dir, as_document: true,
        )
        expect(doc).to respond_to(:at)
        expect(doc.at("//xmlns:sections")).not_to be_nil
        expect(doc.to_xml).to include("Hello <strong>world</strong>")
      end
    end
  end
end
