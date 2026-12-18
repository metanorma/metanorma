# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"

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
    root = Metanorma::Iso::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">T</title><language>en</language></bibdata>
        <sections><clause id="s"><title>S</title><pre id="p1">zq &lt;a&gt; <em>zqem</em></pre></clause></sections>
      </metanorma>
    XML
    html = described_class.new.generate_full_document(root)

    expect(html[%r{<pre id="p1">.*?</pre>}m]).to include("zq &lt;a&gt; ", "<em>zqem</em>")
  end
end
