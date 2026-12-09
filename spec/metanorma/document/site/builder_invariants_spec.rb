# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# One invariant per example, on small invented collections.
RSpec.describe "site builder invariants" do
  let(:root) { Dir.mktmpdir("site-inv") }
  let(:outside) { Dir.mktmpdir("site-outside") }
  let(:out) { File.join(root, "out") }

  after do
    FileUtils.remove_entry(root)
    FileUtils.remove_entry(outside)
  end

  def doc(body)
    <<~XML
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>Invented</title><docidentifier>INV 1</docidentifier></bibdata>
        #{body}
      </metanorma>
    XML
  end

  def write(path, content)
    full = File.join(root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
    full
  end

  def collection(members)
    entries = members.map { |key, ref| %(<entry target="#{key}" fileref="#{ref}"/>) }.join
    containers = members.keys.map { |key| %(<doc-container id="#{key}"/>) }.join
    write("collection.xml", <<~XML)
      <metanorma-collection xmlns="http://metanorma.org"><bibdata><title>C</title></bibdata>
      <entry><title>C</title>#{entries}</entry>#{containers}</metanorma-collection>
    XML
  end

  def build(input)
    options = Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: out)
    Metanorma::Document::Site::CollectionLoader.build(options)
  end

  def page(path)
    Nokogiri::HTML(File.read(File.join(out, path)))
  end

  describe "writing only inside the output folder" do
    let(:sentinel) { File.join(outside, "sentinel.txt") }
    let(:unsafe) { Metanorma::Document::Site::OutputWriter::UnsafeOutput }

    before do
      File.write(sentinel, "keep")
      write("m/images/pic.svg", "png")
      write("m/doc.xml", doc(%(<sections><clause id="c"><title>T</title><figure id="f"><image src="images/pic.svg" mimetype="image/svg+xml"/></figure></clause></sections>)))
    end

    it "refuses a folder that is a link pointing outside" do
      FileUtils.mkdir_p(File.join(out, "kites"))
      File.symlink(outside, File.join(out, "kites", "assets"))
      expect { build(collection("kites" => "m/doc.xml")) }.to raise_error(unsafe)
      expect(Dir.children(outside)).to eq(["sentinel.txt"])
    end

    it "refuses a file that is a link, for a page, the index and the report" do
      %w[kites/index.html index.html site-report.json].each do |name|
        FileUtils.rm_rf(out)
        FileUtils.mkdir_p(File.dirname(File.join(out, name)))
        File.symlink(sentinel, File.join(out, name))
        expect { build(collection("kites" => "m/doc.xml")) }.to raise_error(unsafe), name
        expect(File.read(sentinel)).to eq("keep")
      end
    end

    it "still builds when the output folder itself is reached through a link" do
      File.symlink(outside, File.join(root, "link"))
      options = Metanorma::Document::CLI::ToSiteOptions.new(input: collection("kites" => "m/doc.xml"), output: File.join(root, "link", "site"))
      expect { Metanorma::Document::Site::CollectionLoader.build(options) }.not_to raise_error
      expect(File).to exist(File.join(outside, "site", "index.html"))
    end
  end

  describe "routing internal links" do
    let(:body) do
      <<~XML
        <sections>
          <clause id="one"><title>One</title><p>Go to <link target="#two">the second</link>.</p></clause>
          <terms id="terms"><title>Terms</title>
            <term id="kite"><preferred><expression><name>kite</name></expression></preferred>
              <source status="identical"><origin bibitemid="ref1" citeas="REF 1">REF 1</origin></source></term></terms>
          <clause id="two"><title>Two</title><p>Here.</p></clause>
        </sections>
        <bibliography><references id="refs" normative="true"><title>References</title>
          <bibitem id="ref1"><formattedref>Invented reference.</formattedref></bibitem></references></bibliography>
      XML
    end

    it "sends a link to a section and a term source to the page holding the target" do
      write("m/doc.xml", doc(body))
      build(collection("kites" => "m/doc.xml"))
      hrefs = lambda do |file|
        page(file).css("main a").filter_map { |a| a["href"] }
      end
      expect(hrefs.call("kites/clauses/1.html")).to include("3.html#two")
      all = Dir.glob("kites/**/*.html", base: out).flat_map { |f| hrefs.call(f) }
      expect(all).to include(a_string_matching(%r{\A(\.\./)?bibliography\.html#ref1\z}))
      expect(all).not_to include("#two")
      expect(all).not_to include("#ref1")
    end
  end

  describe "document assembly" do
    it "loses no text the single-page rendering shows, and keeps index terms" do
      write("m/doc.xml", doc(<<~XML))
        <preface><foreword id="fw"><title>Foreword</title><p>Opening words.</p></foreword></preface>
        <sections>
          <clause id="one"><title>One</title><p>First <index><primary>kites</primary></index>text.</p></clause>
          <clause id="two"><title>Two</title><p>Second text.</p></clause>
        </sections>
        <annex id="ann"><title>Annex</title><p>Annex words.</p></annex>
      XML
      input = collection("kites" => "m/doc.xml")
      build(input)
      model = Metanorma::Document::Site::CollectionLoader.parse(File.join(root, "m/doc.xml"), nil)
      single = Nokogiri::HTML(Metanorma::Html::Generator.renderer_for(model).new.generate_full_document(model))
      words = ->(doc) { doc.css("main#doc-content p, main#doc-content h1, main#doc-content h2, main#doc-content td").map { |e| e.text.gsub(/\s+/, " ").strip }.reject(&:empty?) }
      site_blocks = Dir.glob("kites/**/*.html", base: out).flat_map { |f| words.call(page(f)) }
      missing = words.call(single).reject { |text| site_blocks.include?(text) }
      expect(missing).to be_empty
      expect(Dir.glob("kites/**/*.html", base: out).sum { |f| page(f).css(".index-section").size }).to be >= 1
    end
  end

  describe "images" do
    it "points every image, wherever it is shown, at its copy" do
      write("m/images/a.svg", "<svg><!-- a --></svg>")
      write("m/images/b.svg", "<svg><!-- b --></svg>")
      write("m/doc.xml", doc(<<~XML))
        <preface><foreword id="fw"><title>F</title><figure id="fa"><image src="images/a.svg" mimetype="image/svg+xml"/></figure></foreword></preface>
        <sections><clause id="c"><title>T</title><figure id="fb"><image src="images/b.svg" mimetype="image/svg+xml"/></figure></clause></sections>
      XML
      report = build(collection("kites" => "m/doc.xml"))
      expect(report.missing_assets).to be_empty
      Dir.glob("kites/**/*.html", base: out).each do |file|
        page(file).css("main img").each do |img|
          target = File.expand_path(URI.decode_www_form_component(img["src"]), File.dirname(File.join(out, file)))
          expect(File).to exist(target), "#{file}: #{img['src']}"
        end
      end
    end
  end

  describe "reading order" do
    it "keeps repeated bibliography sections after the clauses and annexes" do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <sections><clause id="c1"><title>C1</title></clause></sections>
          <annex id="a1"><title>A</title></annex>
          <bibliography><references id="r1"><title>R1</title></references><references id="r2"><title>R2</title></references></bibliography>
        </metanorma>
      XML
      model = Metanorma::Standoc::Document::Root.from_xml(xml)
      coll = Metanorma::DocumentCollection::Root.new(doc_container: [Metanorma::DocumentCollection::DocContainer.new(id: "d")])
      graph = Metanorma::Document::Site::Graph.new(coll, documents: { "d" => model })
      order = Metanorma::Document::Site::ReadingOrder.new(graph)
      expect(order.sort(graph.nodes).map(&:source_id)).to eq(%w[c1 a1 r1 r2])
      expect(order.sort(graph.nodes.reverse).first.source_id).to eq("c1")
    end
  end

  describe "telling a collection from a document" do
    it "reads a collection after a long comment, and a document that mentions the collection tag" do
      write("m/doc.xml", doc(%(<sections><clause id="c"><title>T</title></clause></sections>)))
      input = collection("kites" => "m/doc.xml")
      text = File.read(input)
      File.write(input, text.sub("<metanorma-collection", "<!-- #{'x' * 6000} -->\n<metanorma-collection"))
      expect(build(input).pages).to eq(2)
      FileUtils.rm_rf(out)
      single = write("single.xml", doc(%(<sections><clause id="c"><title>T</title></clause></sections>)).sub("<bibdata>", "<!-- <metanorma-collection> --><bibdata>"))
      expect(build(single).pages).to eq(2)
    end
  end
end

RSpec.describe "cover notes in a site" do
  let(:root) { Dir.mktmpdir("site-cover") }
  let(:out) { File.join(root, "out") }

  after { FileUtils.remove_entry(root) }

  it "shows a cover note once, wherever the flavor puts it, and every image resolves" do
    FileUtils.mkdir_p(File.join(root, "images"))
    File.write(File.join(root, "images/c.png"), "png")
    File.write(File.join(root, "doc.xml"), <<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title language="en">Invented</title><docidentifier>INV 1</docidentifier></bibdata>
        <sections><clause id="c"><title>T</title><p>Body.</p>
          <figure id="plain"><image src="images/c.png" mimetype="image/png"/></figure>
          <note coverpage="true"><p>Cover words.</p><figure id="cf"><image src="images/c.png" mimetype="image/png"/></figure></note>
        </clause></sections>
      </metanorma>
    XML
    options = Metanorma::Document::CLI::ToSiteOptions.new(input: File.join(root, "doc.xml"), output: out)
    report = Metanorma::Document::Site::CollectionLoader.build(options)
    expect(report.missing_assets).to be_empty
    files = Dir.glob("**/*.html", base: out)
    expect(files.sum { |f| File.read(File.join(out, f)).scan("Cover words.").size }).to eq(1)
    sources = files.flat_map do |f|
      Nokogiri::HTML(File.read(File.join(out, f))).css("img").map { |i| [f, i["src"]] }
    end
    expect(sources).not_to be_empty
    sources.each do |f, src|
      expect(File).to exist(File.expand_path(src, File.dirname(File.join(out, f)))), "#{f}: #{src}"
    end
  end
end
