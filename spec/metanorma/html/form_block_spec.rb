# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"
require "nokogiri"

RSpec.describe Metanorma::Html::StandardRenderer do
  def render(section, block)
    root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">T</title><language>en</language></bibdata>
        <sections><#{section} id="s"><title>S</title>#{block}<p>after</p></#{section}></sections>
      </metanorma>
    XML
    described_class.new.generate_full_document(root)
  end

  def form
    <<~XML
      <form id="f" name="n"><label for="a">Name</label>
        <input type="text" name="a" value="zqvalue"/><p>zqform</p></form>
    XML
  end

  %w[clause terms definitions].each do |section|
    context "when in a #{section} section" do
      before do
        # Released metanorma only reads these blocks in clauses; terms and
        # definitions need the PrefatoryBlocks models (metanorma#1788).
        if section != "clause" &&
            !Metanorma::Standoc::Document.const_defined?(:PrefatoryBlocks)
          skip "needs metanorma with metanorma#1788"
        end
      end

      it "renders a form with its label, input and paragraph" do
        html = render(section, form)

        expect(html).to include('<label for="a">', 'value="zqvalue"', "zqform")
      end

      it "renders a pre block, escaped" do
        html = render(section, '<pre id="p1">zq &lt;pre&gt;</pre>')

        expect(html).to include('<pre id="p1">zq &lt;pre&gt;</pre>')
      end
    end
  end

  it "renders a pre read as mixed content by a flavour model, escaped" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
    root = Metanorma::Iso::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">T</title><language>en</language></bibdata>
        <sections><clause id="s"><title>S</title><pre id="p1">zq &lt;a&gt; <em>zqem</em></pre></clause></sections>
      </metanorma>
    XML
    html = described_class.new.generate_full_document(root)

    expect(html[%r{<pre id="p1">.*?</pre>}m]).to include("zq &lt;a&gt; ", "<em>zqem</em>")
  end

  context "with a title, inline markup and notes" do
    let(:pre) do
      '<pre id="p1"><name>zqname</name>ab <em>zqem</em>' \
        '<note id="n1"><p>zqnote</p></note></pre>'
    end

    def rendered(body, root_class = Metanorma::Standoc::Document::Root)
      root = root_class.from_xml(<<~XML)
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
          <bibdata><title language="en" type="main">T</title><language>en</language></bibdata>
          <sections><clause id="s"><title>S</title>#{body}</clause></sections>
        </metanorma>
      XML
      Nokogiri::HTML(described_class.new.generate_full_document(root))
    end

    roots = [Metanorma::Standoc::Document::Root]
    roots << Metanorma::Iso::Document::Root if
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
    roots.each do |root_class|
      it "keeps all of them from a #{root_class} document" do
        shown = rendered(pre, root_class)

        expect(shown.at_css("pre#p1").inner_html).to eq("ab <em>zqem</em>")
        expect(shown.at_css("p.LiteralTitle").text).to eq("zqname")
        expect(shown.text.scan("zqnote").size).to eq(1)
      end
    end

    it "keeps them for a pre in a figure" do
      shown = rendered(%(<figure id="f1">#{pre}</figure>))

      expect(shown.at_css("figure pre#p1").inner_html).to eq("ab <em>zqem</em>")
      expect(shown.text).to include("zqname", "zqnote")
    end
  end
end
