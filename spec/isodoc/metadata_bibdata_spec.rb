# frozen_string_literal: true

require "spec_helper"

RSpec.describe IsoDoc::Metadata do
  def info(input)
    c = IsoDoc::Convert.new({})
    c.convert_init(input, "test", false)
    c.info(Nokogiri::XML(input), nil)
  end

  let(:keyword_version_input) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <docnumber>1</docnumber>
          <version>
            <revision-date>2016-05-01</revision-date>
            <draft>0.4</draft>
          </version>
          <language>en</language>
          <keyword>kw2</keyword>
          <keyword>kw1</keyword>
          <status><stage>published</stage></status>
        </bibdata>
      </metanorma>
    XML
  end

  it "populates meta[:bibdata] preserving embedded MathML in a title" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <title language="en" format="text/plain" type="title-main">Internal Standard Reference Data for qNMR: 4,4-Dimethyl-4-silapentane-1-sulfonic acid-<stem block="false" type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mstyle displaystyle="false"><msub><mi>d</mi><mn>6</mn></msub></mstyle></math><asciimath>d_6</asciimath></stem> [ISRD-07]</title>
          <docidentifier primary="true" type="BIPM">BIPM-2019/04</docidentifier>
          <language>en</language>
          <script>Latn</script>
          <status><stage>published</stage></status>
        </bibdata>
      </metanorma>
    XML
    m = info(input)
    expect(m[:bibdata]).not_to be_nil
    # schema_version tracks Relaton model versions and would force this
    # fixture to be re-blessed on every Relaton release, so strip it.
    actual = m[:bibdata].dup
    actual.delete(:schema_version)
    expected = YAML.safe_load(
      File.read("spec/assets/bibdata_mathml_title.yml"),
      permitted_classes: [Date, Symbol], symbolize_names: true,
    )
    # The pretty-printer's whitespace between embedded MathML tags depends
    # on the XML serialiser version (leptris 1.9.442 changed it), so compare
    # the title markup without inter-tag whitespace.
    [actual, expected].each do |h|
      h[:title].each { |t| t[:content] = t[:content].gsub(/>\s+</, "><") }
    end
    expect(actual).to eq expected
  end

  it "excludes boilerplate docidentifiers from meta[:bibdata]" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <docidentifier primary="true" type="OGC">24-041</docidentifier>
          <docidentifier type="DOI">10.62973/24-041</docidentifier>
          <docidentifier boilerplate="true">{{ seriesabbr }} {{ docnumeric }}</docidentifier>
          <docnumber>24041</docnumber>
          <status><stage>published</stage></status>
        </bibdata>
      </metanorma>
    XML
    m = info(input)
    expect(m[:bibdata][:docidentifier])
      .to eq [{ content: "24-041", type: "OGC", primary: true },
              { content: "10.62973/24-041", type: "DOI" }]
  end

  it "returns nil meta[:bibdata] without raising on unparseable bibdata" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <date type="published"><on>not-a-date</on></date>
          <status><stage>published</stage></status>
        </bibdata>
      </metanorma>
    XML
    m = nil
    expect { m = info(input) }.not_to raise_error
    expect(m).to have_key(:bibdata)
  end

  it "collapses language-variant edition/stage/doctype for Liquid bibdata" do
    # Presentation i18n (tag_translate / JIS edition_integer?) emits these
    # siblings; Relaton models the fields as singular.
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <docnumber>1</docnumber>
          <edition language="">1</edition>
          <edition language="ja">第1版</edition>
          <edition language="ja" numberonly="true">1</edition>
          <edition language="en">first edition</edition>
          <edition language="en" numberonly="true">1</edition>
          <status>
            <stage language="">60</stage>
            <stage language="ja">国際規格</stage>
            <stage language="en">International Standard</stage>
          </status>
          <ext>
            <doctype language="">handbook</doctype>
            <doctype language="ja">ガイドブック</doctype>
            <doctype language="en">Handbook</doctype>
          </ext>
        </bibdata>
      </metanorma>
    XML
    m = nil
    expect { m = info(input) }.not_to raise_error
    expect(m[:bibdata]).not_to be_nil
    expect(m[:bibdata][:edition]).to eq({ content: "1" })
    expect(m[:bibdata][:status][:stage]).to eq({ content: "60" })
    expect(m[:bibdata][:ext][:doctype]).to eq({ content: "handbook" })
  end

  it "leaves meta[:bibdata] nil when there is no bibdata" do
    m = info("<metanorma xmlns='https://www.metanorma.org/ns/standoc'>" \
             "<sections/></metanorma>")
    expect(m[:bibdata]).to be_nil
  end

  it "re-parses when the bibdata changes on the same Metadata instance" do
    input1 = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard"><docnumber>1111</docnumber>
        <status><stage>draft</stage></status></bibdata>
      </metanorma>
    XML
    input2 = input1.sub("1111", "2222")
    c = IsoDoc::Convert.new({})
    c.convert_init(input1, "test", false)
    expect(c.info(Nokogiri::XML(input1), nil)[:bibdata][:docnumber])
      .to eq "1111"
    expect(c.info(Nokogiri::XML(input2), nil)[:bibdata][:docnumber])
      .to eq "2222"
  end

  it "folds the raw bibdata/ext subtree into meta[:bibdata][:ext] for Liquid" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <docnumber>24041</docnumber>
          <status><stage>published</stage></status>
          <ext>
            <doctype>standard</doctype>
            <coverpage-image><image src="cover.png"/></coverpage-image>
            <innercoverpage-image><image src="a.png"/><image src="b.png"/></innercoverpage-image>
          </ext>
        </bibdata>
      </metanorma>
    XML
    ext = info(input)[:bibdata][:ext]
    # Relaton-modelled field preserved, not clobbered by the raw fold-in
    expect(ext[:doctype]).to eq({ content: "standard" })
    # Un-modelled ext elements now reachable; hyphens folded to underscores
    expect(ext[:coverpage_image]).to eq({ image: { src: "cover.png" } })
    # Repeated child elements become arrays
    expect(ext[:innercoverpage_image])
      .to eq({ image: [{ src: "a.png" }, { src: "b.png" }] })
  end

  it "does not add meta[:bibdata][:ext] when the document has no ext" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard"><docnumber>1</docnumber>
        <status><stage>published</stage></status></bibdata>
      </metanorma>
    XML
    expect(info(input)[:bibdata][:ext]).to be_nil
  end

  it "keeps plain-text keywords in meta[:bibdata][:keyword], in order" do
    expect(info(keyword_version_input)[:bibdata][:keyword])
      .to eq [{ vocab: [{ content: "kw2" }] }, { vocab: [{ content: "kw1" }] }]
  end

  it "keeps structured and plain keywords together, in document order" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <docnumber>1</docnumber>
          <keyword language="en">plain</keyword>
          <keyword>
            <vocab language="en">vocab</vocab>
            <taxon>t1</taxon>
            <taxon>t2</taxon>
          </keyword>
          <status><stage>published</stage></status>
        </bibdata>
      </metanorma>
    XML
    expect(info(input)[:bibdata][:keyword])
      .to eq [{ vocab: [{ content: "plain", language: "en" }] },
              { vocab: [{ content: "vocab", language: "en" }],
                taxon: [{ content: "t1" }, { content: "t2" }] }]
  end

  it "keeps a keyword with inline markup as text and drops an empty one" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard"><docnumber>1</docnumber>
        <keyword>foo <em>bar</em></keyword><keyword> </keyword>
        <status><stage>published</stage></status></bibdata>
      </metanorma>
    XML
    expect(info(input)[:bibdata][:keyword])
      .to eq [{ vocab: [{ content: "foo bar" }] }]
  end

  it "keeps revision-date and draft in meta[:bibdata][:version]" do
    expect(info(keyword_version_input)[:bibdata][:version])
      .to eq [{ revision_date: "2016-05-01", draft: "0.4" }]
  end

  it "keeps a text-only version as content in meta[:bibdata][:version]" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard"><docnumber>1</docnumber>
        <version type="draft">0.4</version>
        <status><stage>published</stage></status></bibdata>
      </metanorma>
    XML
    expect(info(input)[:bibdata][:version])
      .to eq [{ type: "draft", content: "0.4" }]
  end

  it "keeps the Relaton default when there is no keyword or version" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard"><docnumber>1</docnumber>
        <status><stage>published</stage></status></bibdata>
      </metanorma>
    XML
    expect(info(input)[:bibdata].values_at(:keyword, :version))
      .to all(be_nil.or(eq([])))
  end

  it "renders bibdata keyword and version paths through Liquid" do
    c = IsoDoc::Convert.new({})
    c.convert_init(keyword_version_input, "test", false)
    c.info(Nokogiri::XML(keyword_version_input), nil)
    template = <<~LIQUID.strip
      {{ bibdata.keyword | map: "vocab" | map: "content" | join: ", " }}|{{ bibdata.keyword[1].vocab[0].content }}|{{ bibdata.version[0].revision_date }}|{{ bibdata.version[0].draft }}
    LIQUID
    expect(c.populate_template(template))
      .to eq "kw2, kw1|kw1|2016-05-01|0.4"
  end

  word_input = <<~INPUT
    <iso-standard xmlns="http://riboseinc.com/isoxml">
    <bibdata type="standard">
      <docidentifier primary="true" type="OGC">24-041</docidentifier>
      <docidentifier type="DOI">10.62973/24-041</docidentifier>
      <docnumber>24041</docnumber>
      <status><stage>published</stage></status>
      <ext><doctype>standard</doctype><coverpage-image><image src="cover.png"/></coverpage-image></ext>
    </bibdata>
    <sections/>
    </iso-standard>
  INPUT

  it "renders bibdata fields in the Word cover page through Liquid" do
    FileUtils.rm_f "test.doc"
    IsoDoc::WordConvert.new(
      { wordstylesheet: "spec/isodoc/assets/word.css",
        htmlstylesheet: "spec/isodoc/assets/html.scss",
        wordcoverpage: "spec/assets/htmlcover_bibdata.html" },
    ).convert("test", word_input, false)
    expect(File.read("test.doc"))
      .to include "BIBDATA:10.62973/24-041|published|24041|standard|cover.png"
    FileUtils.rm_f "test.doc"
  end

  it "renders nested bibdata fields in the Word header through Liquid" do
    FileUtils.rm_f "test.doc"
    IsoDoc::WordConvert.new(
      { wordstylesheet: "spec/isodoc/assets/word.css",
        htmlstylesheet: "spec/isodoc/assets/html.scss",
        header: "spec/assets/header_bibdata.html" },
    ).convert("test", word_input, false)
    header = File.read("test.doc")
      .sub(%r{\A.*?Content-ID: <header.html>.*?\r?\n\r?\n}m, "")
      .sub(/------=_NextPart.*\z/m, "")
    expect(Base64.decode64(header).force_encoding("UTF-8"))
      .to include "HEADER BIBDATA:10.62973/24-041|published|24041|standard|test"
    FileUtils.rm_f "test.doc"
  end
end
