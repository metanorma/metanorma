require_relative "../../spec_helper"

RSpec.describe Metanorma::Input::Asciidoc do
  it "extracts Asciidoctor document attributes" do
    input = <<~INPUT
      = Document title
      Author
      :sectionsplit: a
      :body-font: b
      :header-font: c
      :title-font: d
      :i18nyaml: e
      :htmlstylesheet: f
      :htmlcoverpage: g
      :htmlintropage: h
      :scripts: i
      :scripts-pdf: j
      :wordstylesheet: k
      :standardstylesheet: l
      :header: m
      :wordcoverpage: n
      :wordintropage: o
      :ulstyle: p
      :olstyle: q
      :data-uri-image: false
      :htmltoclevels: r
      :doctoclevels: s
      :hierarchical-assets: t
      :use-xinclude: u
      :break-up-urls-in-tables: v
      :bare: w
      :htmlstylesheet-override: x
      :wordstylesheet-override: y
      :scripts-override: z
      :suppress-asciimath-dup: true
      :base-asset-path: aa
      :align-cross-elements: ab
      :pdf-encrypt: ac
      :pdf-encryption-length: ad
      :pdf-user-password: ae
      :pdf-owner-password: af
      :pdf-allow-copy-content: ag
      :pdf-allow-edit-content: ah
      :pdf-allow-assemble-document: ai
      :pdf-allow-edit-annotations: aj
      :pdf-allow-print: ak
      :pdf-allow-print-hq: al
      :pdf-allow-fill-in-forms: am
      :pdf-allow-access-content: an
      :pdf-encrypt-metadata: ao
      :toc-figures: ap
      :toc-tables: aq
      :toc-recommendations: ar
      :fonts: as
      :font-license-agreement: at
      :iso-word-template: au
      :document-scheme: av
      :ieee-dtd: aw
      :localize-number: ax
      :iso-word-bg-strip-color: ay
      :modspec-identifier-base: az
      :toclevels: ba
      :source-highlighter: bb
      :pdf-stylesheet: bc
      :pdf-stylesheet-override: bd
      :relaton-render-config: be
      :html-site-chrome: bf
    INPUT
    output = { aligncrosselements: "ab", bare: "w", baseassetpath: "aa",
               bodyfont: "b", breakupurlsintables: true, datauriimage: false,
               doctoclevels: "s", documentscheme: "av",
               fontlicenseagreement: "at", fonts: "as", header: "m",
               headerfont: "c", hierarchicalassets: true, htmlcoverpage: "g",
               htmlintropage: "h", htmlsitechrome: "bf", htmlstylesheet: "f",
               htmlstylesheet_override: "x", htmltoclevels: "r", i18nyaml: "e",
               ieeedtd: "aw", isowordbgstripcolor: "ay", isowordtemplate: "au",
               localizenumber: "ax", modspecidentifierbase: "az", olstyle: "q",
               pdfallowaccesscontent: "an", pdfallowassembledocument: "ai",
               pdfallowcopycontent: "ag", pdfalloweditannotations: "aj",
               pdfalloweditcontent: "ah", pdfallowfillinforms: "am",
               pdfallowprint: "ak", pdfallowprinthq: "al", pdfencrypt: "ac",
               pdfencryptionlength: "ad", pdfencryptmetadata: "ao",
               pdfownerpassword: "af", pdfstylesheet: "bc",
               pdfstylesheet_override: "bd", pdfuserpassword: "ae",
               relatonrenderconfig: "be", scripts: "i", scripts_override: "z",
               scripts_pdf: "j", sectionsplit: "a", sourcehighlighter: true,
               standardstylesheet: "l", suppressasciimathdup: true,
               titlefont: "d", tocexamples: false, tocfigures: true,
               toclevels: "ba",
               tocrecommendations: true, toctables: true, ulstyle: "p",
               usexinclude: true, wordcoverpage: "n", wordintropage: "o",
               wordstylesheet: "k", wordstylesheet_override: "y" }
    expect(Metanorma::Input::Asciidoc.new
        .extract_options(input)).to eq output

    input = <<~INPUT
      = Document title
      Author
      :sectionsplit:   a
      :body-font:   b
      :header-font:   c
      :title-font:   d
      :i18nyaml:   e
      :htmlstylesheet:   f
      :htmlcoverpage:   g
      :htmlintropage:   h
      :scripts:   i
      :scripts-pdf:   j
      :wordstylesheet:   k
      :standardstylesheet:   l
      :header:   m
      :wordcoverpage:   n
      :wordintropage:   o
      :ulstyle:   p
      :olstyle:   q
      :data-uri-image:   false
      :htmltoclevels:   r
      :doctoclevels:   s
      :hierarchical-assets:   t
      :use-xinclude:   u
      :break-up-urls-in-tables:   v
      :bare:   w
      :htmlstylesheet-override:   x
      :wordstylesheet-override:   y
      :scripts-override:   z
      :suppress-asciimath-dup:   true
      :base-asset-path:   aa
      :align-cross-elements:   ab
      :pdf-encrypt:   ac
      :pdf-encryption-length:   ad
      :pdf-user-password:   ae
      :pdf-owner-password:   af
      :pdf-allow-copy-content:   ag
      :pdf-allow-edit-content:   ah
      :pdf-allow-assemble-document:   ai
      :pdf-allow-edit-annotations:   aj
      :pdf-allow-print:   ak
      :pdf-allow-print-hq:   al
      :pdf-allow-fill-in-forms:   am
      :pdf-allow-access-content:   an
      :pdf-encrypt-metadata:   ao
      :toc-figures:   ap
      :toc-tables:   aq
      :toc-recommendations:   ar
      :fonts:   as
      :font-license-agreement:   at
      :iso-word-template:   au
      :document-scheme:   av
      :ieee-dtd:   aw
      :localize-number:   ax
      :iso-word-bg-strip-color:   ay
      :modspec-identifier-base:   az
      :toclevels:   ba
      :source-highlighter:   bb
      :pdf-stylesheet: bc
      :pdf-stylesheet-override: bd
      :relaton-render-config: be
      :html-site-chrome: bf
    INPUT
    expect(Metanorma::Input::Asciidoc.new
        .extract_options(input)).to eq output
  end

  it "extracts Asciidoctor document attributes with default values" do
    input = <<~INPUT
      = Document title
      Author

    INPUT
    output =
      { breakupurlsintables: false, datauriimage: true,
        hierarchicalassets: false, sourcehighlighter: true,
        suppressasciimathdup: true, tocexamples: false, tocfigures: false,
        tocrecommendations: false, toctables: false, usexinclude: true }
    expect(Metanorma::Input::Asciidoc.new
      .extract_options(input)).to eq output
  end

  it "extracts Asciidoctor document attributes with default values and empty settings" do
    input = <<~INPUT
      = Document title
      Author
      :hierarchical-assets:
      :use-xinclude:
      :break-up-urls-in-tables:
      :suppress-asciimath-dup:
      :toc-tables:
      :toc-figures:
      :toc-examples:
      :toc-recommendations
      :datauriimage:
      :source-highlighter:
    INPUT
    output =
      { breakupurlsintables: true, datauriimage: true,
        hierarchicalassets: true, sourcehighlighter: true,
        suppressasciimathdup: true, tocexamples: true, tocfigures: true,
        tocrecommendations: false, toctables: true, usexinclude: true }
    expect(Metanorma::Input::Asciidoc.new
      .extract_options(input)).to eq output
  end

  it "extracts Asciidoctor document attributes with default values and contrary settings" do
    input = <<~INPUT
      = Document title
      Author
      :hierarchical-assets: false
      :use-xinclude: false
      :break-up-urls-in-tables: true
      :suppress-asciimath-dup: true
      :toc-tables: false
      :toc-figures: false
      :toc-examples: false
      :toc-recommendations: false
      :data-uri-image: false
      :source-highlighter: false
    INPUT
    output =
      { breakupurlsintables: true, datauriimage: false,
        hierarchicalassets: false, sourcehighlighter: false,
        suppressasciimathdup: true, tocexamples: false, tocfigures: false,
        tocrecommendations: false, toctables: false, usexinclude: false }
    expect(Metanorma::Input::Asciidoc.new
      .extract_options(input)).to eq output
  end

  it "extracts Asciidoctor document attributes for Metanorma" do
    input = <<~INPUT
      = Document title
      Author
      :mn-document-class: a
      :mn-output-extensions: b
      :mn-relaton-output-file: c
      :mn-keep-asciimath:
      :novalid:
    INPUT
    output =
      { asciimath: true, extensions: "b", novalid: true, relaton: "c",
        type: "a" }
    expect(Metanorma::Input::Asciidoc.new
      .extract_metanorma_options(input)).to eq output

    expect(Metanorma::Input::Asciidoc.new
      .extract_metanorma_options(input.gsub(":mn-", ":")))
      .to eq output

    expect(Metanorma::Input::Asciidoc.new
      .extract_metanorma_options(input
      .sub(/document-class/, "flavor"))).to eq output

    expect(Metanorma::Input::Asciidoc.new
      .extract_metanorma_options(input.gsub(":mn-", ":")
      .sub(/document-class/, "flavor"))).to eq output

    input = <<~INPUT
      = Document title
      Author
    INPUT
    expect(Metanorma::Input::Asciidoc.new
      .extract_metanorma_options(input)).to eq({})
  end

  it "extracts Asciidoctor document attributes for Metanorma with no options" do
    input = <<~INPUT
      = Document title
      Author
    INPUT
    output = {}
    expect(Metanorma::Input::Asciidoc.new
      .extract_metanorma_options(input)).to eq output
  end

  it "forwards novalid as a document attribute" do
    Class.new(Asciidoctor::Converter::Base) do
      register_for "novalidtest"
      def convert(node, _transform = nil, _opts = {})
        %(<root novalid="#{node.document.attr?('novalid')}"/>)
      end
    end
    out = Metanorma::Input::Asciidoc.new
      .process("= T\n\nbody", "t.adoc", :novalidtest, novalid: true)
    expect(out).to include('novalid="true"')

    out = Metanorma::Input::Asciidoc.new
      .process("= T\n\nbody", "t.adoc", :novalidtest)
    expect(out).to include('novalid="false"')
  end

  # The stem attribute is passed as a soft set (`stem@`): it enables
  # STEM syntax handling corpus-wide, but a document's own `:stem:`
  # entry decides the flavor. A hard set clobbers `:stem: latexmath`
  # with the empty default, and every stem then goes through the
  # AsciiMath parser — mangling LaTeX source like \lceil into literal
  # "\ l" runs (metanorma/isodoc#898).
  it "enables stem handling while a document :stem: entry decides the flavor" do
    Class.new(Asciidoctor::Converter::Base) do
      register_for "stemflavortest"
      def convert(node, _transform = nil, _opts = {})
        %(<root stem="#{node.document.attributes['stem']}"/>)
      end
    end

    # Document-supplied flavor survives the soft-set attribute.
    out = Metanorma::Input::Asciidoc.new
      .process("= T\n:stem: latexmath\n\nbody", "t.adoc", :stemflavortest)
    expect(out).to include('stem="latexmath"')

    # Without a document entry, STEM syntax handling is still enabled
    # (empty value = Asciidoctor's default AsciiMath flavor).
    out = Metanorma::Input::Asciidoc.new
      .process("= T\n\nbody", "t.adoc", :stemflavortest)
    expect(out).to include('stem=""')
  end

  it "keeps STEM block flavor resolution driven by the document :stem: entry" do
    input = <<~INPUT
      = T
      :stem: latexmath

      [stem]
      ++++
      x = 1
      ++++
    INPUT
    Class.new(Asciidoctor::Converter::Base) do
      register_for "stemblockflavortest"
      def convert(node, _transform = nil, _opts = {})
        stem = node.find_by(context: :stem).first
        %(<root style="#{stem.style}"/>)
      end
    end
    out = Metanorma::Input::Asciidoc.new
      .process(input, "t.adoc", :stemblockflavortest)
    expect(out).to include('style="latexmath"')

    # The bare soft-set still applies when the document is silent;
    # Asciidoctor resolves its empty default to the AsciiMath flavor.
    input = <<~INPUT
      = T

      [stem]
      ++++
      x = 1
      ++++
    INPUT
    out = Metanorma::Input::Asciidoc.new
      .process(input, "t.adoc", :stemblockflavortest)
    expect(out).to include('style="asciimath"')
  end

  # 1x1 transparent PNG
  PNG_DATA = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQV" \
             "R42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=".freeze

  it "anchors assets and the include jail at base_dir when given, not at the working directory" do
    require "tmpdir"
    require "fileutils"
    Dir.mktmpdir do |dir|
      member = File.join(dir, "member")
      FileUtils.mkdir_p(member)
      File.binwrite(File.join(member, "img.png"), PNG_DATA.unpack1("m"))
      File.write(File.join(member, "inc.adoc"), "Included content here.\n")
      docfile = File.join(member, "doc.adoc")
      input = <<~INPUT
        = T
        :data-uri:

        image::img.png[Alt]

        include::inc.adoc[]
      INPUT

      FileUtils.mkdir_p(File.join(dir, "elsewhere"))
      Dir.chdir(File.join(dir, "elsewhere")) do
        out = Metanorma::Input::Asciidoc.new
          .process(input, docfile, :html5, base_dir: member)
        expect(out).to include("data:image/png;base64,#{PNG_DATA}")
        expect(out).to include("Included content here.")
        expect(out).not_to include("Unresolved directive")
      end
    end
  end

  it "anchors assets and the include jail at the working directory when no base_dir is given" do
    require "tmpdir"
    require "fileutils"
    Dir.mktmpdir do |dir|
      member = File.join(dir, "member")
      FileUtils.mkdir_p(member)
      File.write(File.join(member, "inc.adoc"), "Included content here.\n")
      docfile = File.join(member, "doc.adoc")
      input = <<~INPUT
        = T

        include::inc.adoc[]
      INPUT

      elsewhere = File.join(dir, "elsewhere")
      FileUtils.mkdir_p(elsewhere)
      Dir.chdir(elsewhere) do
        out = Metanorma::Input::Asciidoc.new.process(input, docfile, :html5)
        # The include target resolves against the process working
        # directory, which holds no such file: the documented default
        # until a compile opts into docfile anchoring.
        expect(out).to include("Unresolved directive")
        expect(out).not_to include("Included content here.")
      end
    end
  end
  describe "header extraction" do
    let(:commented_header) do
      <<~ADOC
        = T
        :docnumber: 1
        ////
        Licence text

        more licence text
        ////
        :mn-document-class: standoc
        :novalid:
      ADOC
    end

    it "keeps a multiline comment and the following attributes in the header",
       :aggregate_failures do
      body = "== Scope\nBody one.\n\n== Second\nBody two.\n"
      input = "#{commented_header}\n#{body}"
      expect(described_class.new.header(input)).to eq([commented_header, body])
      expect(described_class.new.extract_metanorma_options(input))
        .to eq(type: "standoc", novalid: true)
    end

    ["[%hardbreaks]\n= T", "# T", "Title\n====="].each do |title|
      it "reads options after the title #{title.inspect}" do
        input = "#{title}\n:mn-document-class: standoc\n:novalid:\n\n== Scope"
        expect(described_class.new.extract_metanorma_options(input))
          .to eq(type: "standoc", novalid: true)
      end
    end

    ["// lead", ":foo: 1"].each do |prefix|
      it "finds the document class after #{prefix} and a separated title" do
        input = "#{prefix}\n\n= T\n:mn-document-class: standoc\n\n== Scope"
        expect(described_class.new.extract_metanorma_options(input))
          .to eq(type: "standoc")
      end
    end

    ["ifdef::foo[]", "ifndef::foo[]", "include::a.adoc[]"].each do |directive|
      it "reads attributes after a blank line and #{directive}" do
        input = "= T\n:foo: 1\n\n#{directive}\n:mn-document-class: standoc\n"
        input << "endif::[]\n" unless directive.start_with?("include")
        input << "\n== Scope"
        options = described_class.new.extract_metanorma_options(input)
        expect(options).to eq(type: "standoc")
      end
    end

    it "detects the document class after two blank lines" do
      input = "= T\n\n\n:mn-document-class: standoc\n\n== Scope"
      options = described_class.new.extract_metanorma_options(input)
      expect(options[:type]).to eq("standoc")
    end

    it "keeps only includes preceding a title or attributes in the header" do
      header = "include::setup.adoc[]\n= T\n\ninclude::attrs.adoc[]\n:foo: 1\n"
      body = "include::a.adoc[]\ninclude::b.adoc[]\ncontinued.\n"
      expect(described_class.new.header("#{header}\n#{body}"))
        .to eq([header, body])
    end

    it "keeps a leading include with a titleless paragraph" do
      body = "include::start.adoc[]\ncontinued.\n"
      expect(described_class.new.header(body).last).to eq(body)
    end

    it "keeps a conditional include and its directives together in the body" do
      body = "ifdef::draft[]\ninclude::note.adoc[]\nendif::[]\n== Scope"
      expect(described_class.new.header("= T\n\n#{body}"))
        .to eq(["= T\n", body])
    end

    it "keeps a closed header conditional with an attribute and include" do
      input = "= T\n\nifndef::draft[]\n:mn-document-class: standoc\n" \
              "include::attrs.adoc[]\nendif::[]\n\n== Scope"
      expect(described_class.new.extract_metanorma_options(input))
        .to eq(type: "standoc")
    end

    it "splits before the outer condition even after a nested attribute" do
      header = "= T\n\nifndef::other[]\n:flavor: standoc\nendif::[]\n"
      body = "ifdef::draft[]\nifndef::final[]\n:foo: 1\nendif::[]\n" \
             "Draft note.\nendif::[]\n== Scope"
      expect(described_class.new.header("#{header}\n#{body}"))
        .to eq([header, body])
    end

    it "spans blank lines between the doctitle and the attributes" do
      input = <<~INPUT
        = Document title

        :mn-document-class: iho
        :mn-output-extensions: xml,html,pdf

        == Scope
        Text.
      INPUT
      hdr, rest = Metanorma::Input::Asciidoc.new.header(input)
      expect(hdr).to include(":mn-document-class: iho")
      expect(Metanorma::Input::Asciidoc.new.extract_metanorma_options(input)[:type])
        .to eq("iho")
      expect(rest).to start_with("== Scope")
    end

    it "spans blank lines and comments between attribute entries" do
      input = <<~INPUT
        = Document title
        :mn-document-class: iho

        // flavor note
        :mn-output-extensions: xml,html,pdf

        == Scope
      INPUT
      hdr, rest = Metanorma::Input::Asciidoc.new.header(input)
      expect(hdr).to include(":mn-output-extensions: xml,html,pdf")
      opts = Metanorma::Input::Asciidoc.new.extract_metanorma_options(input)
      expect(opts[:type]).to eq("iho")
      expect(opts[:extensions]).to eq("xml,html,pdf")
      expect(rest).to start_with("== Scope")
    end

    it "keeps attribute continuation lines in the header" do
      input = <<~INPUT
        = Document title
        :remark: line one
        +
        line two

        == Scope
      INPUT
      hdr, rest = Metanorma::Input::Asciidoc.new.header(input)
      expect(hdr).to include("line two")
      expect(rest).to start_with("== Scope")
    end

    it "reads attributes after successive backslash continuations" do
      input = "= T\n\n:description: foo \\\nbar \\\nbaz\n:novalid:\n\n== Scope"
      expect(described_class.new.extract_metanorma_options(input))
        .to eq(novalid: true)
    end

    it "handles an attribute entry ending the file without a newline" do
      input = "= Document title\n:mn-a: 1\n\n:mn-b: 2"
      hdr, rest = Metanorma::Input::Asciidoc.new.header(input)
      expect(hdr).to include(":mn-b: 2")
      expect(rest).to eq("")
    end

    it "falls back to the first block for files without a doctitle" do
      input = ":mn-document-class: iho

content
"
      hdr, rest = Metanorma::Input::Asciidoc.new.header(input)
      expect(hdr).to eq(":mn-document-class: iho
")
      expect(rest).to eq("content
")
    end
  end
end
