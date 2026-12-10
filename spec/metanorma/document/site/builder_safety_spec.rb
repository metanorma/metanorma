# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "open3"
require "rbconfig"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# Everything here is invented: small collections written to a temp folder.
RSpec.describe "building a site from a folder of presentation XML" do
  let(:root) { Dir.mktmpdir("site-src") }
  let(:out) { File.join(root, "out") }
  let(:exe) { File.expand_path("../../../../exe/metanorma-document", __dir__) }

  after { FileUtils.remove_entry(root) }

  def doc(body, title: "Invented")
    <<~XML
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>#{title}</title><docidentifier>INV 1</docidentifier></bibdata>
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

  def run_exe(*args)
    Open3.capture3(RbConfig.ruby, exe, *args, chdir: root)
  end

  def clause(id, text = "Some text.")
    %(<sections><clause id="#{id}"><title>T</title><fmt-title>1 T</fmt-title><p>#{text}</p></clause></sections>)
  end

  it "never writes an image outside the output folder" do
    write("box/victim.svg", "<svg/>")
    write("box/p/q/r/s/doc.xml", doc(%(<sections><clause id="c"><title>T</title><figure id="f"><image src="../../../../victim.svg" mimetype="image/svg+xml"/></figure></clause></sections>)))
    input = collection("kites" => "box/p/q/r/s/doc.xml")
    deep = File.join(root, "o1", "o2")
    options = Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: deep)
    report = Metanorma::Document::Site::CollectionLoader.build(options)
    expect(report.missing_assets).to be_empty
    expect(Dir.children(root).sort).to eq(%w[box collection.xml o1])
    expect(Dir.glob("**/victim.svg", base: deep).size).to eq(1)
  end

  def figure(src) = %(<figure id="f#{src.hash.abs}"><image src="#{src}" mimetype="image/svg+xml"/></figure>)

  def decoded_file(base, url)
    path = url.split("#").first.split("/").map { |p| URI.decode_www_form_component(p.gsub("+", "%2B")) }.join("/")
    File.expand_path(path, base)
  end

  it "builds with a relative output folder and links the copied image" do
    write("doc/images/pic.svg", "<svg><!-- rel --></svg>")
    write("doc/m.xml", doc(%(<sections><clause id="c"><title>T</title>#{figure('images/pic.svg')}</clause></sections>)))
    input = collection("kites" => "doc/m.xml")
    Dir.chdir(root) do
      options = Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: "rel-out")
      report = Metanorma::Document::Site::CollectionLoader.build(options)
      expect(report.missing_assets).to be_empty
      page = File.read("rel-out/kites/clauses/1.html")
      src = page[/<img src="([^"]+)"/, 1]
      expect(File).to exist(decoded_file(File.dirname("rel-out/kites/clauses/1.html"), src))
    end
  end

  it "gives different images different destinations, whatever their folder or spelling" do
    write("a/one/logo.svg", "<svg><!-- one --></svg>")
    write("a/two/logo.svg", "<svg><!-- two --></svg>")
    write("a/logo.svg", "<svg><!-- parent --></svg>")
    write("a/doc/_up/logo.svg", "<svg><!-- literal up --></svg>")
    write("a/doc/m.xml", doc(%(<sections><clause id="c"><title>T</title>#{figure('_up/logo.svg')}#{figure('../logo.svg')}#{figure('../one/logo.svg')}#{figure('../two/logo.svg')}#{figure('../logo.svg')}</clause></sections>)))
    report = build(collection("kites" => "a/doc/m.xml"))
    expect(report.missing_assets).to be_empty
    page = File.read(File.join(out, "kites/clauses/1.html"))
    srcs = page.scan(/<img src="([^"]+)"/).flatten
    expect(srcs.size).to eq(5)
    expect(srcs.uniq.size).to eq(4) # the repeated ../logo.svg is one file
    contents = srcs.map { |src| File.read(decoded_file(File.join(out, "kites/clauses"), src)) }
    expect(contents[0]).to include("literal up")
    expect(contents[1]).to include("parent")
    expect(contents[2]).to include("one")
    expect(contents[3]).to include("two")
    expect(contents[4]).to include("parent")
    expect(Dir.glob("**/*", base: root).select { |f| f.end_with?(".svg") && !f.start_with?("a/", "out/") }).to be_empty
  end

  it "writes index links and image URLs that decode to the files on disk" do
    names = ["plot#1.svg", "100%.svg", "q?x.svg", "caf\u00e9.svg", "a b.svg"]
    # Windows cannot hold these characters in a file name.
    names.reject! { |name| name.match?(/[?*:"<>|]/) } if RbConfig::CONFIG["host_os"].match?(/mswin|mingw|cygwin/)
    names.each { |n| write("m/images/#{n}", "<svg/>") }
    write("m/m.xml", doc(%(<sections><clause id="c"><title>T</title>#{names.map { |n| figure("images/#{n}") }.join}</clause></sections>)))
    write("n.xml", doc(clause("c")))
    keys = ["a+b", "100%", "caf\u00e9", "."]
    input = collection(keys[0] => "m/m.xml", keys[1] => "n.xml", keys[2] => "n.xml", keys[3] => "n.xml")
    report = build(input)
    expect(report.missing_assets).to be_empty
    index = File.read(File.join(out, "index.html"))
    index.scan(/<a href="([^"]+)"/).flatten.each do |href|
      expect(File).to exist(decoded_file(out, CGI.unescapeHTML(href))), href
    end
    page_file = "a%2Bb/clauses/1.html"
    srcs = File.read(File.join(out, page_file)).scan(/<img src="([^"]+)"/).flatten
    expect(srcs.size).to eq(names.size)
    srcs.each do |src|
      expect(File).to exist(decoded_file(File.join(out, File.dirname(page_file)), CGI.unescapeHTML(src))), src
    end
  end

  it "keeps pages of a document keyed .. or . inside the output folder" do
    write("a.xml", doc(clause("c")))
    write("b.xml", doc(clause("c")))
    input = collection(".." => "a.xml", "." => "b.xml")
    build(input)
    files = Dir.glob("**/*", base: root).select { |f| f.end_with?(".html") }
    expect(files).to all(start_with("out/"))
    expect(Dir.glob("*.html", base: root)).to be_empty
  end

  it "reads each collection member's images beside that member" do
    image = %(<sections><clause id="c"><title>T</title><figure id="f"><image src="images/pic.svg" mimetype="image/svg+xml"/></figure></clause></sections>)
    write("one/m.xml", doc(image))
    write("two/m.xml", doc(image))
    write("one/images/pic.svg", "<svg><!-- one --></svg>")
    write("two/images/pic.svg", "<svg><!-- two --></svg>")
    input = collection("d1" => "one/m.xml", "d2" => "two/m.xml")
    report = build(input)
    expect(report.missing_assets).to be_empty
    expect(File.read(File.join(out, "d1/assets/images/pic.svg"))).to include("one")
    expect(File.read(File.join(out, "d2/assets/images/pic.svg"))).to include("two")
  end

  it "builds a colophon and reaches its generated anchor" do
    write("m.xml", doc(%(#{clause('c')}<colophon><clause><title>Colophon clause</title><p>Printed in the garden.</p></clause></colophon>)))
    report = build(collection("kites" => "m.xml"))
    expect(report.pages).to be >= 4
    page = File.read(File.join(out, "kites/colophon.html"))
    expect(page).to match(/<div id="doc-[0-9a-f]+--section-\d+">/)
    expect(Dir.glob("kites/colophon*.html", base: out).size).to be >= 2
  end

  it "renders content directly inside a section container on the document page, once" do
    body = %(<sections><p>Loose words here.</p><clause id="c"><title>T</title><fmt-title>1 T</fmt-title><p>Clause words.</p></clause></sections>)
    write("m.xml", doc(body))
    build(collection("kites" => "m.xml"))
    index = File.read(File.join(out, "kites/index.html"))
    expect(index.scan("Loose words here.").size).to eq(1)
    expect(File.read(File.join(out, "kites/clauses/1.html"))).not_to include("Loose words")
  end

  describe "the executable's exit status" do
    let(:good) { write("good.xml", doc(clause("c"))) }

    it "is 0 for a clean build" do
      _, _, status = run_exe("to-site", good, "-o", out)
      expect(status.exitstatus).to eq(0)
    end

    it "is 0 when only citations outside the collection are missing" do
      cite = write("cite.xml", doc(%(<sections><clause id="c"><title>T</title><p><xref target="Some Work 2020">x</xref></p></clause></sections>)))
      _, _, status = run_exe("to-site", cite, "-o", out)
      expect(status.exitstatus).to eq(0)
    end

    it "keeps to-html and to-mirror exiting 0 on success" do
      [["to-html", "-f", "standoc", good, "-o", File.join(root, "o.html")],
       ["to-mirror", "-f", "standoc", good, "-o", File.join(root, "o.json")]].each do |args|
        _, err, status = run_exe(*args)
        expect(status.exitstatus).to eq(0), err
      end
    end

    it "is 1 for a missing link, a missing image and missing arguments" do
      link = write("link.xml", doc(%(<sections><clause id="c"><title>T</title><p><xref target="nowhere">x</xref></p></clause></sections>)))
      image = write("img.xml", doc(%(<sections><clause id="c"><title>T</title><figure id="f"><image src="gone.svg" mimetype="image/svg+xml"/></figure></clause></sections>)))
      [[link], [image], []].each do |args|
        _, _, status = run_exe("to-site", *args, "-o", File.join(root, "o#{args.size}#{args.first.to_s.size}"))
        expect(status.exitstatus).to eq(1)
      end
    end
  end
end
