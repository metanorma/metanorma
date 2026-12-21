# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/standard_renderer"

# A listing's <body> is read into typed objects. Whatever it holds, at any
# depth, its words stay in the listing, its footnotes leave the code and its
# cross-references stay links.
# One rendered page serves every case: rendering it per example is slow.
# rubocop:disable RSpec/LeakyLocalVariable, RSpec/BeforeAfterAll
# rubocop:disable RSpec/InstanceVariable
RSpec.describe "Sourcecode listing content" do
  # Inline elements the grammar or the presentation step can put around text.
  elements = %w[
    em strong tt sub sup underline strike smallcap keyword ruby span semx
    xref eref link fmt-xref fmt-eref fmt-link concept fmt-concept add del
    identifier fmt-identifier bcp14 date fmt-date
  ].freeze

  # The ones that can hold a footnote or a cross-reference.
  containers = (elements -
    %w[concept fmt-concept identifier bcp14 date fmt-date ruby]).freeze

  open_tag = lambda do |name|
    attributes = { "xref" => ' target="W"', "fmt-xref" => ' target="W"',
                   "link" => ' target="http://example.com/"',
                   "semx" => ' element="xref" source="W"' }
    "<#{name}#{attributes[name]}>"
  end

  cases = elements.each_with_index.flat_map do |name, i|
    wrap = ->(inner) { "#{open_tag.call(name)}#{inner}</#{name}>" }
    rows = [["text", name, "a#{i} #{wrap.call("in#{i}")} z#{i}"]]
    next rows unless containers.include?(name)

    footnote = "<fn reference=\"#{i + 1}\" id=\"fn#{i}\">" \
               "<p>FOOT#{i}END</p></fn>"
    link = "<xref target=\"T#{i}\">LINK#{i}END</xref>"
    rows + [
      ["footnote", name,
       "a#{i} #{wrap.call("in#{i}#{footnote} side#{i}")} z#{i}"],
      ["link", name, "a#{i} #{wrap.call(link)} z#{i}"],
      ["link", name, "a#{i} #{wrap.call(link.gsub('xref', 'fmt-xref'))} z#{i}"],
      ["callout", name,
       "a#{i} #{wrap.call("in#{i}<callout target=\"c\">#{i}</callout>")} z#{i}"],
    ]
  end

  # A footnote without a reference has no marker to print.
  cases += [["unnumbered", "fn", "a99 <fn id=\"bare\"><p>BARE99END</p></fn> z99"]]

  before(:context) do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    listings = cases.each_with_index.map do |(_, _, body), n|
      "<sourcecode id=\"case#{n}\"><body>#{body}</body></sourcecode>"
    end.join
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    listings += "<p id=\"outside\">x<sup><fmt-xref target=\"W\">SUPREFEND" \
                "</fmt-xref></sup></p>"
    head, body = File.read(fixture).split("<sections>", 2)
    xml = "#{head}<sections>" \
          "#{body.sub(%r{(<clause id="[^"]*"[^>]*>)}) { "#{$1}#{listings}" }}"
    # Nokogiri reads only the generated HTML, never the document XML.
    document = Metanorma::Iso::Document::Root.from_xml(xml)
    @page = Nokogiri::HTML(Metanorma::Html::Generator.generate(document))
    @page.css("script, style").remove
  end

  def code(number)
    @page.at_css("#case#{number} pre") || @page.at_css("pre#case#{number}")
  end

  cases.each_with_index do |(kind, name, body), n|
    it "keeps the #{kind} of a listing with <#{name}>" do
      words = body.scan(/\b(?:a|z|in|side)\d+\b|LINK\d+END/)
      expect(code(n).text).to include(*words)

      case kind
      when "footnote"
        expect(code(n).text).not_to match(/FOOT\d+END/)
        expect(@page.text).to include(body[/FOOT\d+END/])
      when "callout"
        expect(code(n).text).to include("<#{body[/">(\d+)</, 1]}>")
      when "unnumbered"
        expect(code(n).text).to include("BARE99END")
      when "link"
        expect(code(n).at_css("a[href='##{body[/target="(T\d+)"/, 1]}']"))
          .not_to be_nil
      end
    end
  end

  it "keeps a superscript cross-reference outside a listing" do
    expect(@page.at_css("#outside").text).to include("SUPREFEND")
  end

  it "keeps footnote text in the plain listing text unless told not to" do
    body = Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
      .from_xml("<sourcecode><body>a <em>b<fn reference=\"1\"><p>n</p></fn>" \
                "</em> c</body></sourcecode>").body

    expect([body.decoded_content, body.decoded_content(footnotes: false)])
      .to eq(["a bn c", "a b c"])
  end

  it "warns when a rendered listing holds an element no model reads" do
    document = Metanorma::Iso::Document::Root.from_xml(
      "<metanorma xmlns=\"https://www.metanorma.org/ns/standoc\" " \
      "type=\"presentation\"><bibdata type=\"standard\">" \
      "<title language=\"en\" type=\"main\">T</title></bibdata><sections>" \
      "<clause id=\"c\"><sourcecode id=\"s\"><body>a <unheard>x</unheard>" \
      "</body></sourcecode></clause></sections></metanorma>",
    )

    expect { Metanorma::Html::Generator.generate(document) }
      .to output(/<unheard> in <body> of a source listing is not read/)
      .to_stderr
  end

  it "warns about an element no model reads instead of dropping it silently" do
    body = Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
      .from_xml("<sourcecode><body>a <bcp14>MUST<fn reference=\"1\"><p>n</p>" \
                "</fn></bcp14> <unheard>x</unheard></body></sourcecode>").body

    expect(body.unread_elements)
      .to contain_exactly(%w[body unheard], %w[Bcp14Element fn])
  end
end
# rubocop:enable RSpec/LeakyLocalVariable, RSpec/BeforeAfterAll
# rubocop:enable RSpec/InstanceVariable
