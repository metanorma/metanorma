# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe Metanorma::Html::BaseRenderer do
  let(:renderer) { described_class.new }

  describe "dispatch fallback" do
    let(:node_type) { Class.new }
    let(:subtype) { Class.new(node_type) }
    let(:renderer_type) { Class.new(described_class) }

    it "uses a registration for the node's superclass" do
      renderer_type.register_render(node_type, :render_parent)
      expect(renderer_type.new.lookup_dispatch(subtype, :render_registry))
        .to eq(:render_parent)
    end

    it "uses a registration for an included module" do
      attributes = Module.new
      node_type.include(attributes)
      renderer_type.register_render(attributes, :render_shared)
      expect(renderer_type.new.lookup_dispatch(node_type, :render_registry))
        .to eq(:render_shared)
    end

    it "prefers an exact node registration to a renderer's generic fallback" do
      renderer_type.register_render(subtype, :render_specific)
      child_renderer = Class.new(renderer_type)
      child_renderer.register_render(node_type, :render_parent)
      expect(child_renderer.new.lookup_dispatch(subtype, :render_registry))
        .to eq(:render_specific)
    end
  end

  it "suppresses boilerplate TOC entries even for an overridden renderer" do
    node_type = Class.new
    node = node_type.new
    renderer_type = Class.new(described_class) do
      def render_boilerplate_heading(_node)
        register_toc_entry(id: "catalogue", level: 1, text: "IEC Catalogue")
        "Catalogue content"
      end
    end
    renderer_type.register_render(node_type, :render_boilerplate_heading)
    instance = renderer_type.new
    instance.document = Struct.new(:boilerplate).new(node)
    expect(instance.render(node)).to eq("Catalogue content")
    instance.register_toc_entry(id: "scope", level: 1, text: "Scope")
    expect(instance.toc_entries.map { |entry| entry[:text] }).to eq(["Scope"])
  end

  describe "#escape_html" do
    it "escapes ampersands" do
      expect(renderer.escape_html("a&b")).to eq("a&amp;b")
    end

    it "escapes angle brackets" do
      expect(renderer.escape_html("<em>")).to eq("&lt;em&gt;")
    end

    it "escapes double quotes" do
      expect(renderer.escape_html('a "b" c')).to eq("a &quot;b&quot; c")
    end

    it "handles nil" do
      expect(renderer.escape_html(nil)).to eq("")
    end
  end

  describe "#element_attrs" do
    it "builds attribute string" do
      result = renderer.element_attrs(id: "foo", class: "bar")
      expect(result).to include('id="foo"')
      expect(result).to include('class="bar"')
    end

    it "skips nil values" do
      result = renderer.element_attrs(id: "foo", class: nil)
      expect(result).to include('id="foo"')
      expect(result).not_to include("class")
    end

    it "skips empty strings" do
      result = renderer.element_attrs(id: "", class: "bar")
      expect(result).not_to include("id=")
      expect(result).to include('class="bar"')
    end

    it "skips false values" do
      result = renderer.element_attrs(disabled: false)
      expect(result).to be_empty
    end
  end

  describe "#html_class_for_span" do
    it "maps known XML roles to HTML class names" do
      expect(renderer.html_class_for_span("boldtitle")).to eq("title-text")
      expect(renderer.html_class_for_span("citesec")).to eq("xref-section")
      expect(renderer.html_class_for_span("fmt-obligation")).to eq("obligation-text")
    end

    it "generates prefixed class for unknown roles" do
      expect(renderer.html_class_for_span("custom-thing")).to eq("span-custom-thing")
    end
  end

  describe "SPAN_ROLE_CLASSES" do
    it "is frozen" do
      expect(described_class::SPAN_ROLE_CLASSES).to be_frozen
    end

    it "maps all expected XML roles" do
      expected_keys = %w[boldtitle citesec citefig citetbl citeapp
                         fmt-element-name fmt-obligation fmt-autonum-delim
                         std_publisher stdpublisher stddocNumber stddocTitle
                         stddocPartNumber stdyear smallcap date]
      expected_keys.each do |key|
        expect(described_class::SPAN_ROLE_CLASSES).to have_key(key),
                                                      "Expected SPAN_ROLE_CLASSES to have key #{key}"
      end
    end
  end

  describe "BLOCK_TYPES" do
    it "is a frozen Hash" do
      expect(described_class::BLOCK_TYPES).to be_frozen
      expect(described_class::BLOCK_TYPES).to be_a(Hash)
    end

    it "includes all block element types" do
      expect(described_class::BLOCK_TYPES).to have_key(Metanorma::Document::Components::Paragraphs::ParagraphBlock)
      expect(described_class::BLOCK_TYPES).to have_key(Metanorma::Document::Components::Tables::TableBlock)
      expect(described_class::BLOCK_TYPES).to have_key(Metanorma::Document::Components::Blocks::NoteBlock)
    end
  end

  describe "semantic block children methods" do
    let(:renderer) { described_class.new }

    it "delegates render_note_children" do
      model = Struct.new(:paragraphs, :ul, :ol).new(nil, nil, nil)
      result = renderer.render_note_children(model)
      expect(result).to eq("")
    end

    it "delegates render_simple_children" do
      model = Struct.new(:paragraphs, :ul, :ol).new(nil, nil, nil)
      result = renderer.render_simple_children(model)
      expect(result).to eq("")
    end

    it "delegates render_full_block_children" do
      model = Struct.new(:paragraphs, :ul, :ol).new(nil, nil, nil)
      result = renderer.render_full_block_children(model)
      expect(result).to eq("")
    end
  end

  describe "#render_block_children" do
    let(:renderer) { described_class.new }
    let(:list_item) do
      Metanorma::Document::Components::Lists::ListItem.new(text: "item")
    end
    let(:ul_model) do
      Metanorma::Document::Components::Lists::UnorderedList.new(
        listitem: [list_item],
      )
    end

    it "renders present child collections via the mapped method" do
      model = Struct.new(:paragraphs, :ul, :ol).new(nil, [ul_model], nil)
      output = renderer.render_block_children(model,
                                              children: { ul: :render_unordered_list })
      expect(output).to include("<ul>")
      expect(output).to include("<li>")
    end

    it "skips nil child collections" do
      model = Struct.new(:paragraphs, :ul).new(nil, nil)
      output = renderer.render_block_children(model,
                                              children: { paragraphs: :render_paragraph })
      expect(output).to be_empty
    end
  end

  describe "#safe_attr" do
    it "returns nil for a method the object does not respond to" do
      obj = Struct.new(:name).new("x")
      expect(renderer.safe_attr(obj, :missing_method)).to be_nil
    end

    it "re-raises a NoMethodError raised inside the getter" do
      obj = Object.new
      def obj.broken
        nil.no_such_method
      end
      expect { renderer.safe_attr(obj, :broken) }.to raise_error(NoMethodError)
    end
  end

  describe "#render with an unregistered node class" do
    it "warns about the unregistered class" do
      node = Struct.new(:x).new(1)
      expect { renderer.render(node) }
        .to output(/no renderer registered/).to_stderr
    end

    it "returns an empty string" do
      node = Struct.new(:x).new(1)
      expect(renderer.render(node)).to eq("")
    end

    it "does not repeat the same warning" do
      node = Struct.new(:x).new(1)
      renderer.render(node)
      expect { renderer.render(node) }.not_to output.to_stderr
    end
  end

  describe "block-dispatch registrations for inline-ish fmt classes" do
    # fmt-xref-label is skipped: the label is already printed by the
    # heading/caption number, so rendering it again leaked the label (#114).
    it "skips fmt-xref-label at block dispatch" do
      method = renderer.lookup_dispatch(
        Metanorma::Document::Components::Inline::FmtXrefLabelElement,
        :render_registry,
      )
      expect(method).to eq(:render_noop)
    end

    it "skips fmt-title (the semantic title attribute renders instead)" do
      method = renderer.lookup_dispatch(
        Metanorma::Document::Components::Inline::FmtTitleElement,
        :render_registry,
      )
      expect(method).to eq(:render_noop)
    end

    it "skips variant-title (toc variant, not body content)" do
      method = renderer.lookup_dispatch(
        Metanorma::Document::Components::Inline::VariantTitleElement,
        :render_registry,
      )
      expect(method).to eq(:render_noop)
    end

    it "no-ops the annotation boundary markers at block dispatch" do
      aggregate_failures do
        %i[FmtAnnotationStartElement FmtAnnotationEndElement].each do |short|
          klass = Metanorma::Document::Components::Inline.const_get(short)
          method = renderer.lookup_dispatch(klass, :render_registry)
          expect(method).to eq(:render_noop), "#{short} must render as a no-op"
        end
      end
    end

    it "renders a section whose children include annotation markers without warnings" do
      model = Metanorma::StandardDocument::Sections::ClauseSection.from_xml(<<~XML)
        <clause id="_c1"><title>Annotated</title>
          <fmt-annotation-start id="_a1"/>
          <p>Annotated region</p>
          <fmt-annotation-end target="_a1"/>
        </clause>
      XML
      expect { renderer.render_ordered_content(model) }
        .not_to output(/no renderer registered/).to_stderr
    end
  end

  describe "labeled lists (fmt-name markers)" do
    it "uses the presentation-XML bullet as the marker, without duplicating it", :aggregate_failures do
      model = Metanorma::Document::Components::Lists::UnorderedList.from_xml(<<~XML)
        <ul id="x1"><li><fmt-name><semx element="autonum">&#8212;</semx></fmt-name><p>item text</p></li></ul>
      XML
      output = renderer.render_unordered_list(model)
      expect(output).to include('class="mn-labeled-list"')
      expect(output).to include('<span class="li-label">—</span>')
      expect(output).to include("item text")
      expect(output.scan("—").size).to eq(1)
    end

    it "uses the presentation-XML number as the marker in ordered lists", :aggregate_failures do
      model = Metanorma::Document::Components::Lists::OrderedList.from_xml(<<~XML)
        <ol><li><fmt-name><semx element="autonum">1.</semx></fmt-name><p>first</p></li></ol>
      XML
      output = renderer.render_ordered_list(model)
      expect(output).to include('class="mn-labeled-list"')
      expect(output).to include('<span class="li-label">1.</span>')
      expect(output).to include("first")
    end

    it "renders the o bullet label as a typographic bullet", :aggregate_failures do
      model = Metanorma::Document::Components::Lists::UnorderedList.from_xml(<<~XML)
        <ul id="x2"><li><fmt-name><semx element="autonum">o</semx></fmt-name><p>item text</p></li></ul>
      XML
      output = renderer.render_unordered_list(model)
      expect(output).to include('<span class="li-label">•</span>')
      expect(output).not_to include('<span class="li-label">o</span>')
    end

    it "leaves lists without fmt-name to default browser markers", :aggregate_failures do
      model = Metanorma::Document::Components::Lists::UnorderedList.from_xml(<<~XML)
        <ul><li><p>plain</p></li></ul>
      XML
      output = renderer.render_unordered_list(model)
      expect(output).not_to include("mn-labeled-list")
      expect(output).not_to include("li-label")
      expect(output).to include("plain")
    end
  end

  describe "#generated_at_stamp" do
    let(:renderer) { described_class.new }

    around do |suite|
      previous = ENV.fetch("SOURCE_DATE_EPOCH", nil)
      suite.run
      if previous.nil?
        ENV.delete("SOURCE_DATE_EPOCH")
      else
        ENV["SOURCE_DATE_EPOCH"] = previous
      end
    end

    it "honors SOURCE_DATE_EPOCH in UTC when set (metanorma-document#358)" do
      ENV["SOURCE_DATE_EPOCH"] = "1765000000"
      stamp = Time.at(1_765_000_000).utc.strftime("%Y-%m-%d %H:%M")
      expect(renderer.generated_at_stamp).to eq(stamp)
      expect(renderer.generated_at_stamp).to eq(stamp)
    end

    it "keeps the live render time when SOURCE_DATE_EPOCH is unset" do
      ENV.delete("SOURCE_DATE_EPOCH")
      expect(renderer.generated_at_stamp)
        .to match(/\A\d{4}-\d{2}-\d{2} \d{2}:\d{2}\z/)
    end

    it "falls back to the live render time on a malformed epoch" do
      ENV["SOURCE_DATE_EPOCH"] = "not-a-number"
      expect(renderer.generated_at_stamp)
        .to match(/\A\d{4}-\d{2}-\d{2} \d{2}:\d{2}\z/)
    end
  end
end
