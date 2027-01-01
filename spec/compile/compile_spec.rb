require_relative "../spec_helper"
require "fileutils"

RSpec.describe Metanorma::Compile do
  def clean_outputs
    %w(xml presentation.xml html alt.html doc relaton.xml err rxl pdf)
      .each { |ext| FileUtils.rm_f Dir["spec/assets/*.#{ext}"] }

    FileUtils.rm_rf "spec/assets/test"
    FileUtils.rm_rf "spec/assets/extract"
    FileUtils.rm_f "*-error.log"
  end

  around(:each) do |example|
    clean_outputs
    example.run
    clean_outputs
  rescue SystemExit
    fail "Unexpected exit encountered"
  end

  describe "compiling AsciiDoc headers" do
    include DocxReader

    let(:adoc) do
      <<~ADOC
        = T
        :docnumber: 1
        :docidentifier: X 1
        :mn-document-class: standoc
        :novalid:

        == Scope
        Body one.

        == Second
        Body two.

        == Third
        Body three.
      ADOC
    end

    def compile_outputs(content, docx: false, **options)
      Dir.mktmpdir do |dir|
        input = File.join(dir, "t.adoc")
        File.write(input, content)
        yield dir if block_given?
        formats = %i[xml presentation html]
        formats << :docx if docx
        described_class.new.compile(
          input, extension_keys: formats, base_dir: dir,
                 output_dir: dir, install_fonts: false, **options
        )
        read_outputs(dir, docx)
      end
    end

    def read_outputs(dir, docx)
      outputs = %w[xml presentation.xml html].map do |ext|
        File.read(File.join(dir, "t.#{ext}"))
      end
      outputs << docx_body_text(File.join(dir, "t.docx")) if docx
      outputs
    end

    ["\uFEFF", "////\nLicence\n////\n", "[[doc]]\n"].each do |prefix|
      it "infers the type with #{prefix.inspect} before the title" do
        outputs = compile_outputs("#{prefix}#{adoc}")
        expect(outputs).to all(include("Body one."))
      end
    end

    [1, 2].each do |count|
      it "keeps novalid out of a body of #{count} includes",
         :aggregate_failures do
        outputs = compile_included_sections(count)
        expect(outputs).to all(include("Body #{count}."))
        expect(outputs.join).not_to include(":novalid:")
      end
    end

    it "keeps an included paragraph together with its continuation" do
      input = "= T\n\ninclude::start.adoc[]\ncontinued.\n"
      outputs = compile_outputs(input, type: "standoc") do |dir|
        File.write(File.join(dir, "start.adoc"), "== Scope\nParagraph\n")
      end
      expect(outputs).to all(match(/Paragraph\s+continued\./))
    end

    { header: {}, option: { novalid: true } }.each do |source, options|
      it "keeps #{source} novalid before an include adjacent to the header",
         :aggregate_failures do
        header = adoc.split("\n\n").first
        header = header.delete_suffix("\n:novalid:") if source == :option
        outputs = compile_adjacent_include(header, options)
        expect(outputs).to all(include("Included paragraph."))
        expect(outputs.join).not_to include(":novalid:")
      end
    end

    def compile_adjacent_include(header, options)
      input = "#{header}\ninclude::body.adoc[]\n"
      compile_outputs(input, docx: true, **options) do |dir|
        body = "\n== Scope\nIncluded paragraph.\n"
        File.write(File.join(dir, "body.adoc"), body)
      end
    end

    context "when a directive ends the header" do
      let(:header) { adoc.split("\n:novalid:").first }
      let(:directive) { "include::attrs.adoc[]" }
      let(:metadata) { %w[77 9 Inctitle] }

      def compile_metadata(lines, **options)
        input = "#{lines}\n\n== Scope\nBody one.\n"
        xml = compile_outputs(input, type: "standoc", **options) do |dir|
          attrs = ":docnumber: 77\n:edition: 9\n:title-main-en: Inctitle\n"
          File.write(File.join(dir, "attrs.adoc"), attrs)
        end.first
        bib = Nokogiri::XML(xml).remove_namespaces!.at_xpath("/metanorma/bibdata")
        %w[docnumber edition title[@type='main']].map do |path|
          bib.at_xpath(path)&.text
        end
      end

      it "reads metadata supplied by the last include" do
        expect(compile_metadata("#{header}\n#{directive}")).to eq(metadata)
      end

      it "reads included metadata after a novalid attribute" do
        input = "#{header}\n:novalid:\n#{directive}"
        expect(compile_metadata(input)).to eq(metadata)
      end

      it "reads included metadata with the novalid option" do
        input = "#{header}\n#{directive}"
        expect(compile_metadata(input, novalid: true)).to eq(metadata)
      end

      it "reads an attributes include immediately after the title" do
        expect(compile_metadata("= T\n#{directive}")).to eq(metadata)
      end

      it "reads metadata from a conditional include" do
        input = "#{header}\nifndef::zz[]\n#{directive}\nendif::[]"
        expect(compile_metadata(input, novalid: true)).to eq(metadata)
      end

      [false, true].each do |novalid|
        it "applies a final inline conditional with novalid=#{novalid}" do
          input = "#{header}\nifndef::zz[:edition: 9]"
          expect(compile_metadata(input, novalid: novalid)).to eq(%w[1 9 T])
        end
      end

      it "keeps a blank-separated body include out of the metadata" do
        input = "#{header}\n\n#{directive}"
        expect(compile_metadata(input)).to eq(["1", nil, "T"])
      end
    end

    it "infers the type after a blank-separated author and revision" do
      input = adoc.sub("= T\n", "= T\n\nAuthor Name\nv1.0, 2026-01-01\n\n")
      expect(compile_outputs(input)).to all(include("Body one."))
    end

    it "infers the type when an attribute precedes the author",
       :aggregate_failures do
      input = adoc.sub(":docnumber: 1", ":docnumber: 1\nAuthor Name")
      outputs = compile_outputs(input, docx: true)
      expect(outputs).to all(include("Body one."))
      expect(outputs.join).not_to match(/:mn-document-class:|:novalid:/)
    end

    ["ifndef::anon[]", "ifdef::pub[]"].each do |condition|
      it "infers the document class after an author in #{condition}" do
        input = "= T\n#{condition}\nJo Doe <a@b.c>\nendif::[]\n" \
                ":docnumber: 1\n:mn-document-class: standoc\n\n" \
                "== Scope\nBody one.\n"
        expect(compile_outputs(input).first).to include("Body one.")
      end
    end

    it "keeps attributes adjacent to a separated author out of the body",
       :aggregate_failures do
      input = adoc.sub("= T\n", "= T\n\nAuthor Name\n")
      outputs = compile_outputs(input, docx: true)
      expect(outputs).to all(include("Body one."))
      expect(outputs.join).not_to match(/:mn-document-class:|:novalid:/)
    end

    def compile_included_sections(count)
      header = adoc.split("\n\n").first
      includes = (1..count).map { |i| "include::s#{i}.adoc[]" }
      input = "#{header}\n\n#{includes.join("\n\n")}\n"
      compile_outputs(input, type: "standoc") do |dir|
        (1..count).each do |i|
          path = File.join(dir, "s#{i}.adoc")
          File.write(path, "== Clause #{i}\nBody #{i}.\n")
        end
      end
    end

    ["// lead", ":foo: 1"].each do |prefix|
      it "infers the type after #{prefix} and a blank line" do
        outputs = compile_outputs("#{prefix}\n\n#{adoc}")
        expect(outputs).to all(include("Body one."))
      end
    end

    it "infers the type from a conditional after a blank line" do
      input = adoc.sub(":mn-document-class: standoc") do |entry|
        "\nifndef::foo[]\n#{entry}\nendif::[]"
      end
      expect(compile_outputs(input)).to all(include("Body one."))
    end

    context "when the body starts with a false conditional" do
      let(:header) { adoc.split("\n\n").first }
      let(:body) { "== Scope\nBody one stem:[x^2].\n" }
      let(:stem) { '<stem block="false" type="AsciiMath">x^2</stem>' }

      it "keeps AsciiMath in the included section after the conditional" do
        input = "#{header}\n\nifdef::draft[]\ninclude::note.adoc[]\n" \
                "endif::[]\ninclude::body.adoc[]\n"
        expect(compile_with_includes(input)).to include(stem)
      end

      it "keeps AsciiMath in the inline section after the conditional" do
        input = "#{header}\n\nifdef::draft[]\nDraft note.\nendif::[]\n#{body}"
        outputs = compile_outputs(input, type: "standoc", asciimath: true)
        expect(outputs.first).to include(stem)
      end

      def compile_with_includes(input)
        compile_outputs(input, type: "standoc", asciimath: true) do |dir|
          File.write(File.join(dir, "note.adoc"), "Draft note.\n")
          File.write(File.join(dir, "body.adoc"), body)
        end.first
      end
    end

    context "when a body attribute separates two includes" do
      let(:header) { adoc.split("\n:novalid:").first }
      let(:first_include) { "include::s1.adoc[]" }

      def compile_stems(first, **options)
        input = "#{header}\n\n#{first}\n\n:foo: bar\n\ninclude::s2.adoc[]\n"
        xml = compile_outputs(input, asciimath: true, **options) do |dir|
          File.write(File.join(dir, "s1.adoc"), "== Scope\nOne stem:[x^2].\n")
          second = "== Second\nTwo stem:[y^2] {foo}.\n"
          File.write(File.join(dir, "s2.adoc"), second)
        end.first
        Nokogiri::XML(xml).remove_namespaces!
      end

      [false, true].each do |novalid|
        it "keeps both stems as AsciiMath with novalid=#{novalid}",
           :aggregate_failures do
          xml = compile_stems(first_include, novalid: novalid)
          expect(xml.xpath("//stem[@type='AsciiMath']").map(&:text))
            .to eq(%w[x^2 y^2])
          expect(xml.at_xpath("//sections").text).to include("bar.")
        end
      end

      it "keeps both stems as AsciiMath after a conditional include" do
        xml = compile_stems("ifndef::zz[]\n#{first_include}\nendif::[]")
        expect(xml.xpath("//stem[@type='AsciiMath']").map(&:text))
          .to eq(%w[x^2 y^2])
      end
    end

    it "infers the type after a block comment containing a blank line" do
      comment = "////\nLicence text\n\nmore licence text\n////"
      input = adoc.sub(":docidentifier: X 1", comment).sub(":novalid:\n", "")
      expect(compile_outputs(input)).to all(include("Body one."))
    end

    context "with a backslash-continued description" do
      let(:description) do
        <<~'ADOC'
          :description: foo \
          barcont
        ADOC
      end
      let(:before_title) do
        "// c\n#{description}" + adoc.sub(":novalid:\n", "")
      end

      { inferred: {}, explicit: { type: "standoc" } }.each do |source, options|
        it "keeps the header out of the body with an #{source} type",
           :aggregate_failures do
          outputs = compile_outputs(before_title, docx: true, **options)
          expect(outputs).to all(include("Body one."))
          expect(outputs.join).not_to match(/barcont\s+= T|:docnumber:/)
        end
      end

      it "keeps novalid after a separated description out of the body",
         :aggregate_failures do
        input = adoc.sub(":mn-document-class: standoc\n", "")
          .sub(":docidentifier:") { "\n#{description}:docidentifier:" }
        outputs = compile_outputs(input, type: "standoc", docx: true)
        expect(outputs).to all(include("Body two."))
        expect(outputs.join).not_to match(/:docidentifier:|:novalid:/)
      end
    end

    { header: {}, option: { novalid: true } }.each do |source, options|
      it "keeps novalid out of the body when set by the #{source}",
         :aggregate_failures do
        adoc.sub!(":novalid:\n", "") if source == :option
        outputs = compile_outputs(adoc, type: "standoc", docx: true, **options)
        expect(outputs).to all(include("Body two."))
        expect(outputs.join).not_to include(":novalid:")
      end
    end

    it "keeps novalid out of a document starting with a section",
       :aggregate_failures do
      body = adoc[adoc.index("== Scope")..]
      outputs = compile_outputs(body, type: "standoc", novalid: true)
      expect(outputs).to all(include("Body one."))
      expect(outputs.join).not_to include(":novalid:")
    end
  end

  it "passes asciidoc options onto isodoc" do
    log = Metanorma::Utils::Log.new
    mock_iso_processor_output(
      File.expand_path("spec/assets/test2.xml"),
      File.expand_path("spec/assets/test2.presentation.xml"),
      {
        bare: nil,
        datauriimage: true,
        breakupurlsintables: false,
        hierarchicalassets: false,
        usexinclude: true,
        suppressasciimathdup: true,
        install_fonts: nil,
        sectionsplit: nil,
        sectionsplit_filename: nil,
        sourcefilename: "spec/assets/test2.adoc",
        sourcehighlighter: true,
        strict: nil,
        baseassetpath: "spec/assets",
        aligncrosselements: "p,table",
        tocfigures: true,
        toctables: true,
        tocrecommendations: true,
        tocexamples: true,
        i18nyaml: "spec/assets/i.yaml",
        relatonrenderconfig: "spec/assets/j.yaml",
        fonts: "Source Serif Pro",
        output_formats: {
          presentation: "presentation.xml",
        },
        log: an_instance_of(Metanorma::Utils::Log),
        supplied_type: :iso,
        # the compile's shared work root (asset store + scratch), created
        # by init_work_root before the output legs run
        workdir:
          a_string_starting_with(File.join(Dir.tmpdir, "metanorma",
                                           "work-")),
      },
    )

    Metanorma::Compile.new.compile(
      "spec/assets/test2.adoc",
      type: "iso",
      extension_keys: [:presentation],
      bare: nil,
      baseassetpath: "spec/assets",
      suppressasciimathdup: true,
      sectionsplit: nil,
      sectionsplit_filename: nil,
      datauriimage: true,
      aligncrosselements: "p,table",
      tocfigures: true,
      toctables: true,
      tocrecommendations: true,
      tocexamples: true,
      agree_to_terms: true,
      i18nyaml: "spec/assets/i.yaml",
      supplied_type: :iso,
      relatonrenderconfig: "spec/assets/j.yaml",
      fonts: "Source Serif Pro",
      log: log,
      output_formats: {
        doc: "doc",
        html: "html",
        html_alt: "alt.html",
        isosts: "iso.sts.xml",
        pdf: "pdf",
        presentation: "presentation.xml",
        rxl: "rxl",
        sts: "sts.xml",
        xml: "xml",
      },
    )
  end

  it "processes sectionsplit attribute from asciidoc header" do
    log = Metanorma::Utils::Log.new

    # Mock process_input_adoc_hdr to add :sectionsplit: true attribute
    mock_add_sectionsplit

    # Mock the processor output to verify sectionsplit: "true" is passed
    mock_iso_processor_output(
      File.expand_path("spec/assets/test2.xml"),
      File.expand_path("spec/assets/test2.presentation.xml"),
      hash_including(sectionsplit: "true"),
    )

    Metanorma::Compile.new.compile(
      "spec/assets/test2.adoc",
      type: "iso",
      extension_keys: [:presentation],
      agree_to_terms: true,
      log: log,
    )
  end

  describe "diagnostics report" do
    let(:dir) { Dir.mktmpdir("compile-diagnostics") }
    let(:report_path) { File.join(dir, "xref_error.diagnostics.json") }
    let(:input) do
      File.join(dir, "xref_error.adoc").tap do |path|
        File.write(path, <<~CONTENT)
          = X
          A
          :docnumber: 1
          :no-isobib:

          == Clause

          <<a,b>>
        CONTENT
      end
    end

    after { FileUtils.rm_rf(dir) }

    # The broken xref is an error-policy diagnostic: the build gate stops
    # the compile (SystemExit) after the report is written. The exit is
    # caught here so the report can be inspected: returns the exit status,
    # nil when the compile completes.
    def compile_input(**options)
      Metanorma::Compile.new.compile(
        input, type: :generic, extension_keys: [:xml],
               no_install_fonts: true, **options
      )
      nil
    rescue SystemExit => e
      e.status
    end

    context "with a validation error" do
      let(:report) { JSON.parse(File.read(report_path)) }
      let!(:exit_status) { compile_input }

      it "fails the build" do
        expect(exit_status).to be_a(Integer).and be_positive
      end

      it "writes <doc>.diagnostics.json named after the document" do
        expect(report["document"]).to eq "xref_error"
      end

      it "holds the validation error in the report" do
        expect(report["diagnostics"]).to include(
          a_hash_including("rule_id" => "STANDOC_38", "policy" => "error",
                           "stage" => "validation",
                           "message" => "Crossreference target a is undefined"),
        )
      end

      it "writes no err.html" do
        expect(Dir[File.join(dir, "*.err.html")]).to be_empty
      end
    end

    it "writes the report to the output directory", :aggregate_failures do
      FileUtils.mkdir_p(out = File.join(dir, "out"))
      compile_input(output_dir: out)
      expect(File).to exist(File.join(out, "xref_error.diagnostics.json"))
      expect(File).not_to exist(report_path)
    end

    it "prints the diagnostics to stderr" do
      expect { compile_input }
        .to output(/\[error\] STANDOC_38 .*Crossreference target a is undef/)
        .to_stderr
    end

    it "writes no report and does not gate under novalid",
       :aggregate_failures do
      expect(compile_input(novalid: true)).to be_nil
      expect(File).not_to exist(report_path)
    end
  end

  it "overrides asciidoc options in icc" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    expect do
      Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                     type: :icc,
                                     extension_keys: %i[xml presentation],
                                     agree_to_terms: true)
    end.not_to raise_error
    xml = File.read("spec/assets/test.xml", encoding: "utf-8")
    expect(xml).to include "International Color Consortium"
  end

  context "fontist integration", :fontist do
  # The install leg installs each font of the flavor's manifest on its own, so
  # every expectation on the leg is per font.
  def iso_manifest_size
    Metanorma::Registry.instance.find_processor(:iso).fonts_manifest.size
  end

  before(:all) do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    require "metanorma-iso"
    iso = Metanorma::Registry.instance.find_processor(:iso)
    Fontist::Manifest.from_hash((iso&.fonts_manifest || {}).dup).install(
      confirmation: "yes",
      no_progress: true,
    )
  end

  it "fontist_install called" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
    expect(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
      .exactly(iso_manifest_size).times

    compile.compile("spec/assets/test.adoc", type: "iso", agree_to_terms: true)
  end

  it "fontist_install called with explicit install_fonts=true" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
    expect(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
      .exactly(iso_manifest_size).times

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             agree_to_terms: true,
                                             install_fonts: true)
  end

  it "skip font install with install_fonts=false" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
    expect(Metanorma::Util::FontistHelper).not_to receive(:fontist_install)

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             install_fonts: false)
  end

  it "skip font install with xml-only extension" do
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
    expect(Metanorma::Util::FontistHelper).not_to receive(:fontist_install)

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             extension_keys: [:xml])
  end

  it "skip font install with xml+presentation extension" do
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
    expect(Metanorma::Util::FontistHelper).not_to receive(:fontist_install)

    compile.compile("spec/assets/test.adoc",
                    type: "iso",
                    extension_keys: %i[xml presentation])
  end

  it "skip font install with rxl-only extension" do
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
    expect(Metanorma::Util::FontistHelper).not_to receive(:fontist_install)

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             extension_keys: [:rxl])
  end

  it "fontist_install still called for mixed xml+html extensions" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
    expect(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
      .exactly(iso_manifest_size).times

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             agree_to_terms: true,
                                             extension_keys: %i[xml html])
  end

  it "exit on license error" do
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::LicensingError)

    expect do
      compile.compile("spec/assets/test.adoc", type: "iso")
    end.to raise_error SystemExit
  end

  it "skip license error" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::LicensingError)
    expect(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .exactly(iso_manifest_size).times

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             continue_without_fonts: true)
  end

  it "exit on license error" do
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::LicensingError)
    # The refusal is fatal, so it ends the leg at the first font.
    expect(Metanorma::Util::FontistHelper).to receive(:fontist_install).once

    expect do
      compile.compile("spec/assets/test.adoc", type: "iso")
    end.to raise_error SystemExit
  end

  it "names a refused licence as the cause, and reports the font once" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::LicensingError)
    allow(Fontist::Manifest).to receive(:from_hash)
      .and_raise(Fontist::Errors::MissingFontError.new("Cambria"))
    allow(Metanorma::Util::FontistHelper).to receive(:location_manifest)
      .and_return({})
    allow(Metanorma::Util).to receive(:log).and_call_original

    expect(Metanorma::Util).to receive(:log)
      .with(/A font licence was refused/, any_args)
      .exactly(iso_manifest_size).times
    expect(Metanorma::Util).not_to receive(:log)
      .with(/install as complete/, any_args)

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             continue_without_fonts: true)
  end

  it "reports a font that fails inside fontist without the flag, and continues" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(NoMethodError.new("undefined method 'platforms' for nil"))
    allow(Fontist::Manifest).to receive(:from_hash)
      .and_raise(NoMethodError.new("undefined method 'platforms' for nil"))

    expect do
      compile.compile("spec/assets/test.adoc", type: "iso")
    end.not_to raise_error
  end

  it "reports a font whose verification fails inside fontist" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_return({})
    allow(Fontist::Manifest).to receive(:from_hash)
      .and_raise(NoMethodError.new("undefined method 'platforms' for nil"))
    allow(Metanorma::Util).to receive(:log).and_call_original

    expect(Metanorma::Util).to receive(:log)
      .with(/'Cambria' could not be verified \(NoMethodError/, any_args)
    compile.compile("spec/assets/test.adoc", type: "iso")
  end

  it "answers a lookup that fails inside fontist without a manifest" do
    processor = Metanorma::Registry.instance.find_processor(:iso)
    allow(Fontist::Manifest).to receive(:from_hash)
      .and_raise(NoMethodError.new("undefined method 'platforms' for nil"))
    allow(Metanorma::Util).to receive(:log).and_call_original

    expect(Metanorma::Util).to receive(:log)
      .with(/font lookup failed \(NoMethodError/, any_args)
    expect(Metanorma::Util::FontistHelper.location_manifest(processor, {},
                                                             continue_without_fonts: true))
      .to be_nil
    expect do
      Metanorma::Util::FontistHelper.location_manifest(processor, {},
                                                       continue_without_fonts: false)
    end.to raise_error NoMethodError
  end

  it "reports a font it cannot provide without the flag, and continues" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::FontError.new("Font 'SomeFont' not found"))
    allow(Fontist::Manifest).to receive(:from_hash)

    expect do
      compile.compile("spec/assets/test.adoc", type: "iso")
    end.not_to raise_error
  end

  it "handle on missing fonts" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::FontError.new("Font 'SomeFont' not found"))
    expect(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .exactly(iso_manifest_size).times

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             continue_without_fonts: true)
  end

  if defined?(Fontist::Errors::SizeLimitError)
    it "reports an over-sized formula without the flag, and continues" do
      mock_pdf
      mock_sts
      compile = Metanorma::Compile.new

      allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
        .and_raise(Fontist::Errors::SizeLimitError.new("Formulas above 300 MB"))
      allow(Fontist::Manifest).to receive(:from_hash)

      expect do
        compile.compile("spec/assets/test.adoc", type: "iso")
      end.not_to raise_error
    end

    it "handle formula size limit" do
      mock_pdf
      mock_sts
      compile = Metanorma::Compile.new

      allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
        .and_raise(Fontist::Errors::SizeLimitError.new("Formulas above 300 MB"))
      expect(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .exactly(iso_manifest_size).times

      compile.compile("spec/assets/test.adoc", type: "iso",
                                               continue_without_fonts: true)
    end
  end

  it "handle missing fontist index" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    @called = 0
    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install) do
      @called += 1
      raise Fontist::Errors::FormulaIndexNotFoundError if @called == 1
    end
    allow(Fontist::Formula).to receive(:update_formulas_repo)
    expect(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .exactly(iso_manifest_size + 1).times

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             continue_without_fonts: true)
  end

  it "exit on twice missing fontist index" do
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .and_raise(Fontist::Errors::FormulaIndexNotFoundError)

    expect do
      compile.compile("spec/assets/test.adoc", type: "iso")
    end.to raise_error SystemExit
  end

  it "reports a font with no formula after a missing fontist index" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    @called = 0
    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install) do
      @called += 1
      raise Fontist::Errors::FormulaIndexNotFoundError if @called == 1
      raise Fontist::Errors::UnsupportedFontError.new("TestFnt") if @called == 2
    end
    allow(Fontist::Formula).to receive(:update_formulas_repo)
    allow(Fontist::Manifest).to receive(:from_hash)

    expect do
      compile.compile("spec/assets/test.adoc", type: "iso")
    end.not_to raise_error
  end

  it "handle not supported font after missing fontist index" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    @called = 0
    allow(Metanorma::Util::FontistHelper).to receive(:fontist_install) do
      @called += 1
      raise Fontist::Errors::FormulaIndexNotFoundError if @called == 1
      raise Fontist::Errors::UnsupportedFontError.new("TestFnt") if @called == 2
    end
    allow(Fontist::Formula).to receive(:update_formulas_repo)
    allow(Fontist::Manifest).to receive(:from_hash)
    expect(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .exactly(iso_manifest_size + 1).times

    compile.compile("spec/assets/test.adoc", type: "iso",
                                             continue_without_fonts: true)
  end

  it "handle no_progress" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Fontist::Manifest).to receive(:from_hash)
    expect(Metanorma::Util::FontistHelper).to receive(:fontist_install)
      .with(anything, false, true).exactly(iso_manifest_size).times

    compile.compile("spec/assets/test.adoc", type: "iso", progress: false)
  end

  it "handle :fonts attribute in adoc" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    allow(Metanorma::Util::FontistHelper).to receive(:install_fonts_safe)
      .and_return(nil)

    allow(Metanorma::Util::FontistHelper).to receive(:location_manifest)
      .with(anything, anything, continue_without_fonts: anything)
      .and_return({})

    compile.compile("spec/assets/custom_fonts.adoc", type: "iso")

    expect(Metanorma::Util::FontistHelper).to have_received(:install_fonts_safe)
      .with({ "MS Gothic" => nil }, false, false, true)
  end

  it "installs fonts before performing any location_manifest lookup" do
    mock_pdf
    mock_sts
    compile = Metanorma::Compile.new

    call_order = []
    allow(Metanorma::Util::FontistHelper)
      .to receive(:install_fonts_safe) { call_order << :install_fonts_safe }
    allow(Metanorma::Util::FontistHelper)
      .to receive(:location_manifest) { call_order << :location_manifest; {} }

    compile.compile("spec/assets/custom_fonts.adoc", type: "iso",
                                                     agree_to_terms: true)

    expect(call_order.first).to eq(:install_fonts_safe)
  end
  end

  it "processes metanorma options inside Asciidoc" do
    FileUtils.rm_rf "spec/assets/test1.xml"
    FileUtils.rm_rf "spec/assets/test1.doc"
    FileUtils.rm_rf "spec/assets/test1.html"
    FileUtils.rm_rf "spec/assets/test1.alt.html"
    FileUtils.rm_rf "spec/assets/test1.relaton.xml"
    Metanorma::Compile.new.compile("spec/assets/test1.adoc",
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test1.xml")).to be true
    expect(File.exist?("spec/assets/test1.doc")).to be false
    expect(File.exist?("spec/assets/test1.html")).to be true
    expect(File.exist?("spec/assets/test1.alt.html")).to be false
    expect(File.exist?("spec/assets/test1.relaton.xml")).to be true
    xml = File.read("spec/assets/test1.xml", encoding: "utf-8")
    expect(xml).to include ' flavor="iso"'
  end

  it "overrides metanorma extension options inside Asciidoc" do
    FileUtils.rm_rf "spec/assets/test1.xml"
    FileUtils.rm_rf "spec/assets/test1.doc"
    FileUtils.rm_rf "spec/assets/test1.html"
    FileUtils.rm_rf "spec/assets/test1.alt.html"
    FileUtils.rm_rf "spec/assets/test1.relaton.xml"
    Metanorma::Compile.new.compile("spec/assets/test1.adoc",
                                   extension_keys: [:xml],
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test1.xml")).to be true
    expect(File.exist?("spec/assets/test1.doc")).to be false
    expect(File.exist?("spec/assets/test1.html")).to be false
    expect(File.exist?("spec/assets/test1.alt.html")).to be false
    # expect(File.exist?("spec/assets/test1.relaton.xml")).to be false
    xml = File.read("spec/assets/test1.xml", encoding: "utf-8")
    expect(xml).to include ' flavor="iso"'
  end

  it "processes an asciidoc ISO document" do
    mock_pdf
    mock_sts
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test.xml")).to be true
    expect(File.exist?("spec/assets/test.docx")).to be true
    expect(File.exist?("spec/assets/test.html")).to be true
    expect(File.exist?("spec/assets/test.alt.html")).to be true
  end

  it "processes all extensions of an asciidoc ISO document" do
    mock_pdf
    mock_sts
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   extension_keys: [:all],
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test.xml")).to be true
    expect(File.exist?("spec/assets/test.docx")).to be true
    expect(File.exist?("spec/assets/test.html")).to be true
    expect(File.exist?("spec/assets/test.alt.html")).to be true
  end

  it "processes specific extensions of an asciidoc ISO document" do
    mock_pdf
    mock_sts
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   extension_keys: %i(xml doc),
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test.xml")).to be true
    expect(File.exist?("spec/assets/test.docx")).to be true
    expect(File.exist?("spec/assets/test.html")).to be false
    expect(File.exist?("spec/assets/test.alt.html")).to be false
    xml = File.read("spec/assets/test.xml", encoding: "utf-8")
    expect(xml).to include ' flavor="iso"'
  end

  it "write documents to specified output dir" do
    mock_pdf
    mock_sts
    Metanorma::Compile.new.compile(
      "spec/examples/metanorma-collection/dummy.adoc",
      output_dir: "spec/assets",
      agree_to_terms: true,
    )
    expect(File.exist?("spec/assets/dummy.doc"))
    expect(File.exist?("spec/assets/dummy.html"))
    expect(File.exist?("spec/assets/dummy.pdf"))
    expect(File.exist?("spec/assets/dummy.rxl"))
    expect(File.exist?("spec/assets/dummy.xml"))
    expect(File.exist?("spec/assets/dummy.alt.xml"))
    expect(File.exist?("spec/assets/dummy.presentation.xml"))
    expect(File.exist?("spec/assets/dummy.err"))
    Dir["spec/assets/dummy.*"].each { |f| File.delete f }
  end

  it "processes a Metanorma XML ISO document" do
    mock_pdf
    mock_sts
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test.xml")).to be true
    FileUtils.rm_f(%w(test.html test.alt.html test.doc)
      .map { |f| "spec/assets/#{f}" })
    expect do
      Metanorma::Compile.new.compile("spec/assets/test.xml")
    end.not_to output(/Error: Please specify a standard type/).to_stdout
    expect(File.exist?("spec/assets/test.html")).to be true
    html = File.read("spec/assets/test.html", encoding: "utf-8")
    expect(html).to include "ISO copyright office"
  end

  it "extracts isodoc options from asciidoc file" do
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   extension_keys: [:html],
                                   agree_to_terms: true)
    html = File.read("spec/assets/test.html", encoding: "utf-8")
    expect(html).to match(/font-family:\s*["']?body-font["']?(?=\s*[,;!])/)
    expect(html).to match(/font-family:\s*["']?header-font["']?(?=\s*[,;!])/)
    expect(html).to match(/font-family:\s*["']?monospace-font["']?(?=\s*[,;!])/)
  end

  it "inserts RXL extension key" do
    FileUtils.rm_f("spec/assets/test.rxl")
    Metanorma::Compile.new.compile(
      "spec/assets/test.adoc",
      type: "iso",
      extension_keys: [:html],
      agree_to_terms: true,
    )
    expect(File.exist?("spec/assets/test.rxl")).to be false
    Metanorma::Compile.new.compile(
      "spec/assets/test.adoc",
      type: "iso",
      extension_keys: [:html],
      agree_to_terms: true,
      site_generate: true,
    )
    expect(File.exist?("spec/assets/test.rxl")).to be true
  end

  it "wraps HTML output" do
    Metanorma::Compile.new.compile(
      "spec/assets/test.adoc",
      type: "iso",
      wrapper: true,
      extension_keys: [:html],
      agree_to_terms: true,
    )
    expect(File.exist?("spec/assets/test/test.html")).to be true
  end

  it "data64 encodes images" do
    Metanorma::Compile.new.compile(
      "spec/assets/test.adoc",
      type: "iso",
      datauriimage: true,
      extension_keys: [:html],
      agree_to_terms: true,
    )
    expect(File.exist?("spec/assets/test.html")).to be true
    html = File.read("spec/assets/test.html", encoding: "utf-8")
    expect(html).to include "data:image"
  end

  it "exports bibdata" do
    Metanorma::Compile.new.compile(
      "spec/assets/test.adoc",
      type: "iso",
      relaton: "spec/assets/testrelaton.xml",
      extension_keys: [:xml],
      agree_to_terms: true,
    )
    expect(File.exist?("spec/assets/testrelaton.xml")).to be true
    xml = File.read("spec/assets/testrelaton.xml", encoding: "utf-8")
    expect(xml).to include %(<bibdata type="standard">)
  end

  it "exports bibdata, rxl" do
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   extension_keys: [:rxl],
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test.rxl")).to be true
    xml = File.read("spec/assets/test.rxl", encoding: "utf-8")
    expect(xml).to include %(<bibdata type="standard">)
  end

  it "exports assets" do
    sourcecode = "spec/assets/extract/sourcecode"
    %w(sourcecode-0000.txt sourcecode-0001.txt a.html).each do |w|
      FileUtils.rm_f "#{sourcecode}/#{w}"
    end
    %w(image-0000.png image-0001.png img1.png).each do |w|
      FileUtils.rm_f "#{sourcecode}/image/#{w}"
    end
    %w(requirement-0000.xml requirement-0001.xml permission-0001.xml reqt1.xml)
      .each do |w|
      FileUtils.rm_f "#{sourcecode}/requirement/#{w}"
    end
    Metanorma::Compile.new.compile(
      "spec/assets/test_datauri.adoc",
      type: "iso",
      extract: "spec/assets/extract",
      extract_type: %i(sourcecode image requirement),
      extension_keys: %i(xml html),
      agree_to_terms: true,
    )

    expect(File.exist?("spec/assets/test_datauri.xml")).to be true
    expect(File.exist?("#{sourcecode}/sourcecode-0000.txt")).to be true
    expect(File.exist?("#{sourcecode}/sourcecode-0001.txt")).to be false
    expect(File.exist?("#{sourcecode}/a.html")).to be true
    expect(File.read("#{sourcecode}/sourcecode-0000.txt", encoding: "utf-8"))
      .to eq <<~OUTPUT.chomp
        def ruby(x)#{' '}
          if x < 0 && x > 1
            return
          end
        end
      OUTPUT
    # expect(File.read("#{sourcecode}/a.html", encoding: "utf-8"))
    #  .to eq <<~OUTPUT.chomp
    #   <html>
    #    <head>&</head>
    # </html>
    # OUTPUT
    expect(File.exist?("spec/assets/extract/image/rice_image1.png")).to be true
    expect(File.exist?("spec/assets/extract/image/img1.png")).to be true
    expect(File.exist?("spec/assets/extract/requirement/requirement-0000.xml"))
      .to be true
    expect(File.exist?("spec/assets/extract/requirement/requirement-0001.xml"))
      .to be false
    expect(File.exist?("spec/assets/extract/requirement/permission-0001.xml"))
      .to be false
    expect(File.exist?("spec/assets/extract/requirement/reqt1.xml")).to be true
  end

  it "warns when no standard type provided" do
    expect do
      supress_exit do
        Metanorma::Compile.new
          .compile(
            "spec/assets/test.adoc",
            relaton: "testrelaton.xml",
            agree_to_terms: true,
          )
      end
    end.to output(/Please specify a standard type/).to_stdout
  end

  it "throw an error when bogus standard type requested" do
    expect do
      supress_exit do
        Metanorma::Compile.new
          .compile(
            "spec/assets/test.adoc",
            type: "bogus_format",
          )
      end
    end.to output(/standard type `bogus_format` is unknown to Metanorma/).to_stdout
  end

  it "warns when bogus format requested" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    expect do
      supress_exit do
        Metanorma::Compile.new.compile(
          "spec/assets/test.adoc",
          type: "iso",
          format: "bogus_format",
          agree_to_terms: true,
        )
      end
    end.to output(/Only source file format currently supported is 'asciidoc'/)
      .to_stdout
  end

  it "warns when bogus extension requested" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    expect do
      supress_exit do
        Metanorma::Compile.new.compile(
          "spec/assets/test.adoc",
          type: "iso",
          extension_keys: [:bogus_format],
          agree_to_terms: true,
        )
      end
    end.to output(/bogus_format format is not supported for this standard/)
      .to_stdout
  end

  it "rewrites remote include paths" do
    Metanorma::Compile.new.compile("spec/assets/test2.adoc",
                                   type: "iso",
                                   extension_keys: [:xml])
    expect(File.exist?("spec/assets/test2.xml")).to be true
    xml = File.read("spec/assets/test2.xml", encoding: "utf-8")
    expect(xml).to include "ABC"
    expect(xml).to include "<stem"
  end

  it "processes a Metanorma XML ISO document with CRLF line endings" do
    doc_name = "spec/assets/test_crlf"
    docfile = "#{doc_name}.adoc"

    # convert LF -> CRLF
    eol = "\n" # Gem.win_platform? ? "\n" : "\r\n"
    File.open(docfile, "w:UTF-8") do |output|
      File.readlines("spec/assets/test1.adoc", chomp: true)
        .each do |line|
          output.write("#{line}#{eol}")
        end
    end

    Metanorma::Compile.new.compile(docfile)
    expect(File.exist?("#{doc_name}.xml")).to be true
  end

  it "don't skip mn2pdf errors" do
    exception_msg = "[mn2pdf] Fatal:"
    allow(Mn2pdf).to receive(:convert).and_raise(exception_msg)

    c = Metanorma::Compile.new
    c.compile("spec/assets/test2.adoc", type: "iso", extension_keys: [:pdf])

    expect(c.errors).to include("RuntimeError: #{exception_msg}")
  end

  it "pools a non-Fatal exception raised by a pooled output stage (#601)" do
    require "metanorma/standoc"
    # A real processor whose PDF output stage fails the way #601
    # reports it: Mn2pdf's spawn dies with Errno::ENOENT inside the
    # worker-pool thread. No stubbing: the raise crosses the pool for
    # real.
    failing_processor = Class.new(Metanorma::Processor) do
      # rubocop:disable Lint/MissingSuper -- Processor#initialize
      # raises; the class is abstract and has no state to chain
      def initialize
        @short = :metanorma601
        @input_format = :asciidoc
        @asciidoctor_backend = :standoc
      end
      # rubocop:enable Lint/MissingSuper

      def output_formats
        super.merge(pdf: "pdf")
      end

      def output(isodoc_node, inname, outname, format, options = {})
        if format == :pdf
          raise Errno::ENOENT, "posix_spawn /bin/sh"
        end

        super
      end
    end
    Metanorma::Registry.instance.register(failing_processor)

    begin
      File.write("metanorma601.adoc", <<~ADOC)
        = Document title
        Author
        :nodoc:
        :novalid:

        Content
      ADOC
      c = Metanorma::Compile.new
      c.compile("metanorma601.adoc", type: "metanorma601",
                                     extension_keys: [:pdf],
                                     agree_to_terms: true)

      # The failure must reach the compile result: the standalone CLI
      # reads this pool and aborts, so a missing PDF can never pair
      # with exit code 0.
      expect(c.errors).to include(a_string_matching(/Errno::ENOENT/))
        .and include(a_string_matching(/posix_spawn/))
      expect(File.exist?("metanorma601.pdf")).to be false
      # The sibling output stage still ran: the pool stays parallel,
      # one failed format does not stall the others.
      expect(File.exist?("metanorma601.presentation.xml")).to be true
    ensure
      Metanorma::Registry.instance.processors.delete(:metanorma601)
      FileUtils.rm_f("metanorma601.adoc")
    end
  end

  it "don't skip Presentation XML errors" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    require "metanorma-iso"
    allow_any_instance_of(IsoDoc::Iso::PresentationXMLConvert)
      .to receive(:convert)
      .and_raise("Anything")
    c = Metanorma::Compile.new
    c.compile("spec/assets/test2.adoc", type: "iso", extension_keys: [:html],
                                        strict: true)
    expect(c.errors).to include("RuntimeError: Anything")
  end

  it "use threads number from METANORMA_PARALLEL" do
    expect(ENV).to receive(:[]).with("METANORMA_PARALLEL").and_return(1)
    allow(ENV).to receive(:[]).and_call_original
    expect(Metanorma::Util::WorkersPool).to receive(:new).with(1)
      .and_call_original
    mock_pdf
    mock_sts
    Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                   type: "iso",
                                   agree_to_terms: true)
    expect(File.exist?("spec/assets/test.xml")).to be true
    expect(File.exist?("spec/assets/test.docx")).to be true
    expect(File.exist?("spec/assets/test.html")).to be true
    expect(File.exist?("spec/assets/test.alt.html")).to be true
    # this isn't really testing threads
  end

  it "preloads the native output libraries the output legs require lazily" do
    Metanorma::Compile.new.preload_native_output_libraries
    expect(defined?(Kaleidl)).to be_truthy
    expect(defined?(Semalume)).to be_truthy
  end

  it "aborts cleanly without error log on missing flavor" do
    error_log_file = "#{Date.today}-error.log"
    FileUtils.rm_f(error_log_file)

    expect do
      Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                     type: "missing-flavor",
                                     agree_to_terms: true)
    end.to raise_error SystemExit

    expect(File.exist?(error_log_file)).to be false
  end

  it "allow mapping of virtual flavors to implemented flavors" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    registry_instance = Metanorma::Registry.instance
    allow(registry_instance).to receive(:alias).and_return(nil)
    allow(registry_instance).to receive(:alias)
      .with(:"missing-flavor").and_return(:iso)
    expect do
      Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                     type: "missing-flavor",
                                     extension_keys: %i[xml presentation],
                                     agree_to_terms: true)
    end.not_to raise_error
    xml = File.read("spec/assets/test.xml", encoding: "utf-8")
    expect(xml).to include ' flavor="iso"'
  end

  it "allow mapping of tastes to implemented flavors" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    expect do
      Metanorma::Compile.new.compile("spec/assets/test.adoc",
                                     type: "oiml",
                                     extension_keys: %i[xml presentation],
                                     agree_to_terms: true)
    end.not_to raise_error
    xml = File.read("spec/assets/test.xml", encoding: "utf-8")
    expect(xml).to include ' flavor="iso"'
  end

  it "shows log messages" do
    output = Metanorma::Compile.new.extract_log_messages("iso")
    expect(output).to include("STANDOC_")
    expect(output).to include("ISODOC_")
    expect(output).to include("ISO_")
    expect(output).not_to include("NIST_")
  end

  describe "Output filename templating" do
    let(:processor) do
      double("processor").tap do |p|
        allow(p).to receive(:output_formats).and_return(
          {
            rxl: "rxl",
            xml: "xml",
            presentation: "presentation.xml",
          },
        )
        allow(p).to receive(:extract_options).and_return({})
        allow(p).to receive(:use_presentation_xml).and_return(true)
        allow(p).to receive(:input_to_isodoc).and_return(isodoc)
        allow(p).to receive(:output) do |_, _, outfile, _format, _|
          puts "output to #{outfile}"
          FileUtils.touch(outfile)
        end
      end
    end

    let(:bibdata_xml) do
      <<~XML
        <bibdata type="standard">
          <docidentifier>ISO/IEC FDIS 10118-3</docidentifier>
          <docnumber>10118</docnumber>
          <partnumber>3</partnumber>
          <edition>2</edition>
          <version>
            <revision-date>2023</revision-date>
            <draft>FDIS</draft>
          </version>
          <language>en</language>
          <script>Latn</script>
          <status>
            <stage>50</stage>
            <substage>00</substage>
          </status>
          <ext>
            <doctype>international-standard</doctype>
          </ext>
        </bibdata>
      XML
    end

    let(:source_file) { "test.adoc" }
    let(:isodoc) { "<root>#{bibdata_xml}</root>" }
    let(:bibdata) { Nokogiri::XML(isodoc).at("//bibdata") }
    let(:relaton_drop) { instance_double(Metanorma::Compile::RelatonDrop) }

    before(:each) do
      allow(Metanorma::Registry.instance).to receive(:find_processor)
        .and_return(processor)
      FileUtils.mkdir_p(output_dir)
      File.write(source_file, "= Test Document\n\nContent")
      allow_any_instance_of(Metanorma::Compile)
        .to receive(:validate_options!).and_return(true)
      allow_any_instance_of(Metanorma::Compile)
        .to receive(:require_libraries).and_return(true)
      allow_any_instance_of(Metanorma::Compile)
        .to receive(:extract_relaton_metadata).and_return(bibdata)
      # compile.rb re-roots the bibdata fragment into its own document
      # before use, so the node identity differs from the stub's return;
      # assert on behavior (filename from drop content), not identity
      allow(Metanorma::Compile::RelatonDrop)
        .to receive(:new).and_return(relaton_drop)
      allow(relaton_drop).to receive(:to_liquid).and_return(
        {
          "docidentifier" => "ISO/IEC FDIS 10118-3",
          "language" => "en",
          "edition" => "2",
          "doctype" => "international-standard",
          "docnumber" => "10118",
          "partnumber" => "3",
        },
      )
    end

    let(:output_dir) { "output" }

    after(:each) do
      FileUtils.rm_f(source_file)
      FileUtils.rm_rf(output_dir)
    end

    let(:compile_options) do
      {
        output_dir: output_dir,
        filename: source_file,
        extension_keys: %i[xml presentation html pdf],
        type: "iso",
        filename_template: template,
        log: double("log", write: nil),
        agree_to_terms: true,
        novalid: true,
      }
    end

    let(:compile) { Metanorma::Compile.new }
    let(:action) { proc { compile.compile(source_file, compile_options) } }

    context "with a valid template" do
      let(:template) do
        "{{ document.docidentifier" \
        " | downcase" \
        " | replace: '/' , '-'" \
        " | replace: ' ' , '-' }}" \
        "_{{ document.language }}_{{ document.edition }}"
      end

      it "generates filenames based on the template" do
        action.call

        expect(File.exist?("output/iso-iec-fdis-10118-3_en_2.xml")).to be true
        expect(File.exist?("output/iso-iec-fdis-10118-3_en_2.presentation.xml"))
          .to be true
      end

      it "does not generate files that are not specified in the output_formats" do
        expect(File.exist?("output/iso-iec-fdis-10118-3_en_2.html")).to be false
        expect(File.exist?("output/iso-iec-fdis-10118-3_en_2.pdf")).to be false
      end
    end

    context "with a template that has a missing variable" do
      let(:template) do
        "{{ nonexistent }}_{{ document.language }}"
      end

      it "handles missing template variables gracefully" do
        action.call

        expect(File.exist?("output/_en.xml")).to be true
        expect(File.exist?("output/_en.presentation.xml")).to be true
      end
    end

    context "with a template that has conditionals" do
      let(:template) do
        "{% if document.doctype == 'international-standard' %}" \
        "iso-"\
        "{% else %}"\
        "is-"\
        "{% endif %}" \
        "{{ document.docnumber }}-{{ document.partnumber }}"
      end

      it "supports complex template expressions" do
        action.call

        expect(File.exist?("output/iso-10118-3.xml")).to be true
        expect(File.exist?("output/iso-10118-3.presentation.xml")).to be true
      end
    end

    context "with an invalid template" do
      let(:template) do
        "{{ invalid syntax }"
      end

      it "raises Liquid::SyntaxError" do
        expect(&action).to raise_error(Liquid::SyntaxError)
      end
    end

    context "without filename template" do
      let(:compile_options) do
        {
          output_dir: output_dir,
          filename: source_file,
          extension_keys: %i[xml presentation html pdf],
          type: "iso",
          log: double("log", write: nil),
          agree_to_terms: true,
          novalid: true,
        }
      end

      it "uses default filename" do
        action.call

        expect(File.exist?("output/test.xml")).to be true
        expect(File.exist?("output/test.presentation.xml")).to be true
      end

      it "does not generate extraneous outputs" do
        action.call

        expect(File.exist?("output/test.html")).to be false
        expect(File.exist?("output/test.pdf")).to be false
      end
    end
  end

  describe "#output_format_mapping" do
    it "returns empty hash before compilation" do
      compile = Metanorma::Compile.new
      expect(compile.output_format_mapping).to eq({})
    end

    it "returns format mapping after compilation with default extensions" do
      compile = Metanorma::Compile.new

      # Mock processor to return specific output formats
      processor = double("processor")
      allow(processor).to receive(:output_formats).and_return({
                                                                xml: "xml",
                                                                html: "html",
                                                                doc: "doc",
                                                                pdf: "pdf",
                                                                presentation: "presentation.xml",
                                                              })
      allow(processor).to receive(:use_presentation_xml).and_return(true)
      allow(processor).to receive(:input_to_isodoc).and_return("<root><bibdata/></root>")
      allow(processor).to receive(:output)
      allow(processor).to receive(:extract_options).and_return({})

      allow(Metanorma::Registry.instance).to receive(:find_processor).and_return(processor)

      # Mock the XML parsing and bibdata extraction
      allow_any_instance_of(Metanorma::Compile).to receive(:extract_relaton_metadata) do
        Nokogiri::XML("<bibdata/>").root
      end

      # Mock file operations
      allow(File).to receive(:read).and_return("= Test Document\n\nContent")

      compile.compile("test.adoc", type: "iso", agree_to_terms: true,
                                   novalid: true)

      mapping = compile.output_format_mapping
      expect(mapping).to include(
        xml: "xml",
        html: "html",
        doc: "doc",
        pdf: "pdf",
        presentation: "presentation.xml",
      )
    end

    it "returns format mapping with mn-output-extensions override" do
      compile = Metanorma::Compile.new

      # Mock processor to return specific output formats
      processor = double("processor")
      allow(processor).to receive(:output_formats).and_return({
                                                                xml: "xml",
                                                                html: "html",
                                                                doc: "doc",
                                                                pdf: "pdf",
                                                                presentation: "presentation.xml",
                                                              })
      allow(processor).to receive(:use_presentation_xml).and_return(true)
      allow(processor).to receive(:input_to_isodoc).and_return("<root><bibdata/></root>")
      allow(processor).to receive(:output)
      allow(processor).to receive(:extract_options).and_return({})

      allow(Metanorma::Registry.instance).to receive(:find_processor).and_return(processor)

      # Mock the XML parsing and bibdata extraction
      allow_any_instance_of(Metanorma::Compile).to receive(:extract_relaton_metadata) do
        Nokogiri::XML("<bibdata/>").root
      end

      # Mock file operations
      allow(File).to receive(:read).and_return("= Test Document\n\nContent")

      # Compile with specific extension override
      compile.compile("test.adoc",
                      type: "iso",
                      extension_keys: %i[xml html],
                      agree_to_terms: true,
                      novalid: true)

      mapping = compile.output_format_mapping
      # Should only include the overridden extensions
      expect(mapping).to eq({
                              xml: "xml",
                              html: "html",
                              presentation: "presentation.xml", # Added automatically for html
                            })
      # Should not include doc or pdf
      expect(mapping).not_to have_key(:doc)
      expect(mapping).not_to have_key(:pdf)
    end

    it "demonstrates dynamic extension processing with taste overrides" do
      skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
        LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

      require "metanorma-iso"

      compile = Metanorma::Compile.new
      processor = Metanorma::Registry.instance.find_processor(:iso)
      allow(processor).to receive(:input_to_isodoc)
        .and_return("<root><bibdata/></root>")
      allow(processor).to receive(:output)

      # A taste of its own: it narrows the extension set, the way a real
      # taste's overrides do
      taste = Class.new(Metanorma::Taste::Base) do
        def process_input_adoc_overrides(attrs, options)
          attrs << ":mn-output-extensions: xml,rxl"
          options[:extension_keys] = %i[xml rxl]
          attrs
        end
      end.new(:iso, Metanorma::Taste::TasteConfig.new(flavor: "iso"),
              directory: Dir.pwd)

      register = Metanorma::TasteRegister.instance
      allow(register).to receive(:available_tastes).and_return([:iso])
      allow(register).to receive(:get).with(:iso).and_return(taste)

      compile.compile("spec/assets/test.adoc",
                      type: :iso,
                      supplied_type: :iso,
                      agree_to_terms: true,
                      novalid: true)

      mapping = compile.output_format_mapping
      expect(mapping).to eq({ xml: "xml", rxl: "rxl" })
      expect(mapping).not_to have_key(:html)
      expect(mapping).not_to have_key(:doc)
    end
  end

  private

  def mock_iso_processor_output(inname, outname, hash)
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    require "metanorma-iso"
    expect(Metanorma::Registry.instance.find_processor(:iso))
      .to receive(:output).with(
        an_instance_of(String),
        inname,
        outname,
        :presentation,
        hash,
      ).at_least :once
  end

  context "isodoc_error_process (#586)" do
    it "prints exception class and message adjacent to the backtrace, " \
       "and pools class and message" do
      c = Metanorma::Compile.new
      err = Encoding::UndefinedConversionError.new("from ASCII-8BIT to UTF-8")
      err.set_backtrace(["lib/somewhere.rb:1:in 'decode'"])
      expect { c.send(:isodoc_error_process, err) }
        .to output(
          %r{UndefinedConversionError: from ASCII-8BIT to UTF-8\nlib/somewhere},
        ).to_stdout
      expect(c.errors)
        .to include("Encoding::UndefinedConversionError: " \
                    "from ASCII-8BIT to UTF-8")
    end

    it "prints and pools on the non-strict path (#601)" do
      c = Metanorma::Compile.new
      err = RuntimeError.new("non-fatal problem")
      err.set_backtrace(["lib/somewhere.rb:1"])
      expect { c.send(:isodoc_error_process, err) }
        .to output(/RuntimeError: non-fatal problem/).to_stdout
      expect(c.errors).to include("RuntimeError: non-fatal problem")
    end
  end

  # Mock process_input_adoc_hdr to add :sectionsplit: true attribute
  def mock_add_sectionsplit
    allow_any_instance_of(Metanorma::Compile)
      .to receive(:process_input_adoc_hdr) do |_instance, file, options|
      # Simulate the original method behavior but add sectionsplit attribute
      hdr, rest = Metanorma::Input::Asciidoc.new.header(file)
      attrs = hdr.split("\n")
      options[:asciimath] and attrs << ":mn-keep-asciimath:"
      # Add the sectionsplit attribute
      attrs << ":sectionsplit: true"
      "#{attrs.join("\n")}\n\n#{rest}"
    end
  end
end
