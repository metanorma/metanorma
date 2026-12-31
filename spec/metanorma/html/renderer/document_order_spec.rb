# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Content comes out in the order the document has it. The page used to
# group the children of these blocks by kind: all paragraphs, then all
# lists; all data cells, then all header cells.
RSpec.describe "HTML renderer document order" do
  let(:fixture) do
    File.expand_path("../../../fixtures/label_parity/invented.presentation.xml", __dir__)
  end

  def page(content, **)
    xml = File.read(fixture).sub(%r{(<clause id="[^"]*"[^>]*>)}, "\\1#{content}")
    document = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
    Nokogiri::HTML(Metanorma::Html::Generator.generate(document, **))
  end

  def words(node)
    node.text.scan(/\b(?:one|two|three|four)\b/)
  end

  let(:mixed) do
    "<p id='p1'>one</p><ul id='u1'><li id='l1'><p id='p2'>two</p></li></ul>" \
      "<p id='p3'>three</p>"
  end

  it "keeps a header cell where its row has it" do
    table = "<table id='t1'><tbody><tr><th>one</th><td>two</td><td>three</td></tr>" \
            "<tr><td>one</td><td>two</td><th>three</th></tr></tbody></table>"
    rows = page(table).css("#t1 tr").map { |tr| tr.element_children.map(&:name) }
    expect(rows).to eq([%w[th td td], %w[td td th]])
  end

  it "keeps a list between the paragraphs of an example, a note, an " \
     "admonition and a quote" do
    %w[example note admonition quote].each do |block|
      html = page("<#{block} id='b1'>#{mixed}</#{block}>")
      expect(words(html.at_css("#b1"))).to eq(%w[one two three]), block
    end
  end

  %w[admonition quote].each do |block|
    it "renders a listing between paragraphs inside <#{block}>" do
      code = '<sourcecode id="code"><body>two</body></sourcecode>'
      html = page("<#{block} id='b1'><p>one</p>#{code}<p>three</p></#{block}>")
      expect(words(html.at_css("#b1"))).to eq(%w[one two three])
    end
  end

  it "renders a quoted figure between its surrounding paragraphs" do
    figure = '<figure id="quoted"><pre>two</pre></figure>'
    html = page(%(<quote id="q"><p>one</p>#{figure}<p>three</p></quote>))
    expect(words(html.at_css("#q"))).to eq(%w[one two three])
  end

  it "puts the label first when a note starts with a list" do
    html = page("<note id='n1'><name>NOTE</name><fmt-name>NOTE</fmt-name>" \
                "<ul id='u1'><li id='l1'><p>one</p></li></ul><p id='p1'>two</p></note>")
    expect(html.at_css("#n1").text.scan(/\w+/)).to eq(%w[NOTE one two])
  end

  %w[ul ol].each do |list|
    it "keeps a note of <#{list}> with the item it follows" do
      html = page("<#{list} id='x1'><li id='l1'><p>one</p></li>" \
                  "<note id='n1'><p>two</p></note><li id='l2'><p>three</p></li>" \
                  "<note id='n2'><p>four</p></note></#{list}>")
      expect(words(html.at_css("#l1"))).to eq(%w[one two])
      expect(words(html.at_css("#x1"))).to eq(%w[one two three])
      expect(html.css("#n2").size).to eq(1)
      expect(html.at_css("#x1 ~ .list-attached-notes").text).to include("four")
    end
  end

  it "keeps the preface sections in the order the document gives them" do
    xml = File.read(fixture).sub(%r{<preface>.*?</preface>}m, "")
      .sub("<sections", <<~XML)
        <preface><abstract id="a1" displayorder="1"><title>One</title><p id="p1">one</p></abstract>
        <foreword id="f1" displayorder="3"><title>Three</title><p id="p2">three</p></foreword>
        <clause id="c1" displayorder="2"><title>Two</title><p id="p3">two</p></clause></preface>
        <sections
      XML
    document = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
    html = Nokogiri::HTML(Metanorma::Html::Generator.generate(document))
    expect(html.css("#a1, #c1, #f1").map { |s| s["id"] }).to eq(%w[a1 c1 f1])
  end

  it "keeps the annexes in the order the document gives them" do
    annexes = { "x1" => 91, "x2" => 93, "x3" => 92 }.map do |id, order|
      "<annex id='#{id}' displayorder='#{order}'><title>#{id}</title></annex>"
    end
    xml = File.read(fixture).sub("</sections>", "</sections>#{annexes.join}")
    document = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
    html = Nokogiri::HTML(Metanorma::Html::Generator.generate(document))
    expect(html.css("#x1, #x2, #x3").map { |s| s["id"] }).to eq(%w[x1 x3 x2])
  end

  it "keeps text written straight into an admonition" do
    expect(page("<admonition id='a1'>one</admonition>").at_css("#a1").text)
      .to include("one")
  end

  it "does not count the table a requirement is laid out in" do
    table = "<table id='%s' anchor='%s'><name id='nm%s'>Caption</name><fmt-name id='f%s'>" \
            "<span class='fmt-caption-label'><span class='fmt-element-name'>Table</span> " \
            "<semx element='autonum' source='%s'>9</semx></span></fmt-name>" \
            "<tbody><tr><td>cell</td></tr></tbody></table>"
    named = ->(id) { table.gsub("%s", id) }
    box = "<requirement id='r1'><fmt-provision><table id='box'><tbody><tr>" \
          "<td>one</td></tr></tbody></table></fmt-provision></requirement>"
    profile = File.expand_path("../../../../data/label_profiles/iso_label_style.lml", __dir__)
    html = page(named.("t1") + box + named.("t2"), labeller_profile: profile)
    captions = html.css("main .caption-label").map { |c| c.text.strip }
    expect(captions.grep(/Table/)).to include("Table 1", "Table 2")
    expect(captions.grep(/Table 4/)).to be_empty
  end
end
