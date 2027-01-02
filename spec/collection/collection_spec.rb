# frozen_string_literal: true

require_relative "../spec_helper"
require "stringio"
require "tmpdir"

def capture_stdout
  old = $stdout
  $stdout = fake = StringIO.new
  yield
  fake.string
ensure
  $stdout = old
end

INPATH = "spec/fixtures/collection"
OUTPATH = "spec/fixtures/output"

RSpec.describe Metanorma::Collection do
  describe "diagnostics report" do
    let(:base) { "#{INPATH}/collection1" }
    let(:outputs) { %W(#{base}.diagnostics.json #{base}.err.html) }

    before do
      FileUtils.rm_f(outputs)
      col = described_class.parse("#{base}.yml")
      log = col.instance_variable_get(:@log)
      log.add_msg(COLL: { error: "Collection problem", severity: 2,
                          category: "Collection" })
      log.add("COLL", nil, display: false)
      col.send(:clean_exit)
    end

    after { FileUtils.rm_f(outputs) }

    it "writes <manifest>.diagnostics.json with the log's diagnostics" do
      expect(JSON.parse(File.read("#{base}.diagnostics.json")))
        .to include("document" => "collection1",
                    "diagnostics" => [a_hash_including("rule_id" => "COLL")])
    end

    it "writes no err.html" do
      expect(File).not_to exist("#{base}.err.html")
    end
  end

  describe "a flavor gem that fails to load" do
    let(:base) { "#{INPATH}/collection1" }
    let(:report) { "#{base}.diagnostics.json" }
    let(:render_opts) do
      { format: %i[xml], output_folder: OUTPATH,
        compile: { install_fonts: false } }
    end
    let(:parse_failure) do
      { rule_id: "METANORMA_FLAVOR_LOAD", stage: "parse", severity: 0,
        message: a_string_including("metanorma-missing", "no such gem"),
        context: a_string_including(__FILE__) }
    end

    # Every flavor load aborts the way a broken flavor gem does: the
    # :parse Diagnostic goes to the log the load was given, then abort.
    def break_flavor_loads
      loader = Metanorma::Core::FlavorLoader
      allow(loader).to receive(:load_flavor) do |_flavor, log: nil|
        err = LoadError.new("no such gem")
        err.set_backtrace(caller)
        loader.flavor_load_failure(err, "metanorma-missing", log)
      end
    end

    # The <manifest>.diagnostics.json report the aborted run leaves.
    def report_after_abort
      yield
    rescue SystemExit
      Metanorma::Diagnostic::Report.from_json(File.read(report))
    end

    before { FileUtils.rm_f(report) }
    after { FileUtils.rm_f(report) }

    it "writes the :parse Diagnostic to <manifest>.diagnostics.json " \
       "when the collection's flavor load aborts" do
      break_flavor_loads
      expect(report_after_abort { described_class.parse("#{base}.yml") }
        .diagnostics.last).to have_attributes(parse_failure)
    end

    it "writes the :parse Diagnostic to <manifest>.diagnostics.json " \
       "when the flavor load aborts during render" do
      col = described_class.parse("#{base}.yml")
      break_flavor_loads
      written = report_after_abort { col.render(render_opts) }
      expect(written.diagnostics.last).to have_attributes(parse_failure)
    end
  end

  context "parse" do
    it "YAML collection manifest to YAML" do
      mock_pdf
      mc = Metanorma::Collection.parse "#{INPATH}/collection1.yml"
      expect(mc).to be_instance_of Metanorma::Collection
      yaml_out = mc.config.to_yaml
        .gsub(/identifier: ['"]?#{GUID}['"]?[\n\r]+\s*/mo, "\\1")
        .gsub(/([\n\r]+\s+)schema_version: \S+[\n\r]+\s*/m, "\\1")
      expect(yaml_out).to be_yaml_equivalent_to <<~OUTPUT
       ---
       directives:
       - documents-external:
       - coverpage: collection_cover.html
       - coverpage-pdf-portfolio: cover.pdf
       - keystore-pdf-portfolio: keystore.p12
       - keystore-password-pdf-portfolio: '123456'
       bibdata:
         id: ISO12345
         type: collection
         title:
         - language: en
           content: ISO Collection 1
           type: title-main
         docidentifier:
         - content: ISO 12345
           type: iso
           primary: true
         date:
         - type: created
           at: '2020'
         - type: issued
           at: '2020'
         edition:
           content: '1'
         copyright:
         - from: '2020'
           owner:
           - organization:
               name:
               - content: International Organization for Standardization
               abbreviation:
                 content: ISO
         ext:
           flavor: iso
       manifest:
         type: collection
         title: ISO Collection
         index: true
         entry:
         - type: subcollection
           title: Standards
           index: true
           entry:
           - identifier: ISO 17301-1:2016
             pdf-file: rice17301.pdf
             index: true
             file: rice-en.final.xml
             sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
           - identifier: ISO 17302:2016
             url: example/url
             index: true
             file: dummy.xml
             sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
           - identifier: ISO 1701:1974
             index: true
             file: rice1-en.final.xml
             sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
           sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
         - type: subcollection
           title: Amendments
           index: true
           entry:
             - identifier: ISO 17301-1:2016/Amd.1:2017
               index: true
               file: rice-amd.final.xml
               sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
           sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
         - type: attachments
           title: Attachments
           index: true
           entry:
           - identifier: action_schemaexpg1.svg
             attachment: true
             index: true
             file: pics/action_schemaexpg1.svg
             sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
           - identifier: rice_image1.png
             attachment: true
             index: true
             file: "../../assets/rice_image1.png"
             sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
           sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
         sectionsplit-filename: "{basename_legacy}.{sectionsplit-num}"
       format:
       - html
       coverpage: cover.html
       prefatory-content: |2
     
         == Clause
         Welcome to our collection
       final-content: |2
     
         == Exordium
         Hic explicit
   
      OUTPUT
    end

    it "YAML collection to XML" do
      mock_pdf
      xml_file = "#{INPATH}/collection1.xml"
      mc = Metanorma::Collection.parse "#{INPATH}/collection1.yml"
      xml = mc.to_xml
      File.write xml_file, xml, encoding: "UTF-8" unless File.exist? xml_file
      expect(mc).to be_instance_of Metanorma::Collection
      xml_content = read_and_cleanup(xml_file)
      expect(cleanup_id(cleanup_guid(xml)))
        .to be_xml_equivalent_to cleanup_guid(xml_content)
    end

    it "YAML collection with no document identifiers" do
      mock_pdf
      xml_file = "#{INPATH}/collection1.xml"
      mc = Metanorma::Collection.parse "#{INPATH}/collection1noid.yml"
      xml = mc.to_xml
      File.write xml_file, xml, encoding: "UTF-8" unless File.exist? xml_file
      expect(mc).to be_instance_of Metanorma::Collection
      xml_content = read_and_cleanup(xml_file)
      expect(cleanup_id(cleanup_guid(xml)))
        .to be_xml_equivalent_to cleanup_guid(xml_content)
    end

    it "YAML collection with docs inline" do
      skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
        LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

      mock_pdf
      xml_file = "#{INPATH}/collection_docinline.xml"
      mc = Metanorma::Collection
        .parse("#{INPATH}/collection_docinline.yml")
      xml = mc.to_xml
      File.write xml_file, xml, encoding: "UTF-8" unless File.exist? xml_file
      expect(mc).to be_instance_of Metanorma::Collection
      expect(cleanup_guid(cleanup_id(xml)))
        .to be_xml_equivalent_to cleanup_guid(read_and_cleanup(xml_file))

      newyaml = "#{INPATH}/collection_docinline1.yml"
      File.write(newyaml, File.read("#{INPATH}/collection_docinline.yml")
          .sub("- documents-inline", ""))
      mc = Metanorma::Collection.parse(newyaml)
      xml = mc.to_xml
      FileUtils.rm_rf newyaml
      expect(cleanup_guid(cleanup_id(xml)))
        .to be_xml_equivalent_to cleanup_guid(read_and_cleanup(xml_file))
    end

    it "YAML collection with interleaved documents and manifests" do
      mock_pdf
      xml_file = "#{INPATH}/collection1nested.xml"
      mc = Metanorma::Collection.parse "#{INPATH}/collection1nested.yml"
      xml = mc.to_xml
      File.write xml_file, xml, encoding: "UTF-8" unless File.exist? xml_file
      expect(mc).to be_instance_of Metanorma::Collection
      xml_content = read_and_cleanup(xml_file)
      expect(cleanup_id(xml))
        .to be_xml_equivalent_to xml_content
    end

    context "YAML collection with new format" do
      let(:yaml_file) { "#{INPATH}/collection_new.yml" }
      let(:ccm) do
        Metanorma::Collection.parse(yaml_file).manifest
          .to_xml(Moxml.fragment(:leptris)).to_xml
      end

      describe "when constructing collection manifest" do
        it "should inherit sectionsplit and have correct format" do
          expect(cleanup_id(ccm))
            .to be_xml_equivalent_to cleanup_id(<<~OUTPUT)
              <entry index="true">
                <identifier>27b4fbb3-a76e-42c9-a519-3cf18a7ca1c5</identifier>
                <type>collection</type>
                <title>ISO Collection</title>
                <entry index="true">
                  <identifier>00b50518-1656-465e-b14a-ba4e67aff9d0</identifier>
                  <entry index="true">
                    <identifier>4409d72f-9e2d-4aa3-bc3f-732ba76e211c</identifier>
                    <type>collection</type>
                    <title>ISO Collection</title>
                    <entry index="true">
                      <identifier>5a254d10-6c28-4721-872e-4974dfc035a3</identifier>
                      <type>document</type>
                      <title>Document</title>
                      <entry target="doc000000000" sectionsplit="true" index="true" fileref="document-1/document-1.xml">
                        <identifier>ISO 12345-1:2024</identifier>
                      </entry>
                    </entry>
                    <entry index="true">
                      <identifier>eb779c1d-f770-47e4-9d5f-83958e59be0f</identifier>
                      <type>attachments</type>
                      <title>Attachments</title>
                      <entry target="doc000000001" attachment="true" index="true" fileref="document-1/img/action_schemaexpg2.svg">
                        <identifier>action_schemaexpg2.svg</identifier>
                      </entry>
                      <entry target="doc000000002" attachment="true" index="true" fileref="../../assets/rice_image1.png">
                        <identifier>rice_image1.png</identifier>
                      </entry>
                    </entry>
                  </entry>
                </entry>
                <entry index="true">
                  <identifier>fcd781f4-4189-407d-b316-eb676fd04cb9</identifier>
                  <entry index="true">
                    <identifier>67ae8932-3c18-4ff1-987f-b0cb7093f460</identifier>
                    <type>collection</type>
                    <title>ISO Collection</title>
                    <entry index="true">
                      <identifier>862b2f9e-0e7a-4a01-9916-27500e141a46</identifier>
                      <type>document</type>
                      <title>Document</title>
                      <entry target="doc000000003" sectionsplit="true" index="true" fileref="document-2/document-2.xml">
                        <identifier>ISO 12345-2:2024</identifier>
                      </entry>
                    </entry>
                    <entry index="true">
                      <identifier>380c7f48-59e5-44c8-b5db-5ac5d79c12f3</identifier>
                      <type>attachments</type>
                      <title>Attachments</title>
                      <entry target="doc000000004" attachment="true" index="true" fileref="document-2/img/action_schemaexpg3.svg">
                        <identifier>action_schemaexpg3.svg</identifier>
                      </entry>
                       <entry target="doc000000005" attachment="true" index="true" fileref="document-2/img/action_schemaexpg3.svg">
                      <identifier>action_schemaexpg3bis.svg</identifier>
                   </entry>
                    </entry>
                  </entry>
                </entry>
              </entry>
          OUTPUT
        end

        it "should allow user to set identifier" do
          my_identifier_proc = Proc.new do |identifier|
            identifier = case identifier
                         when "action_schemaexpg2.svg"
                           "freedom"
                         else
                           identifier
                         end
            next identifier
          end
          Metanorma::Collection.set_identifier_resolver(&my_identifier_proc)
          xml = moxml_tree(ccm)
          id = xml.at("//entry[@fileref = 'document-1/img/" \
                      "action_schemaexpg2.svg']/identifier")
          expect(id.text).to eq "freedom"
          id = xml.at("//entry[@fileref = 'document-2/img/" \
                      "action_schemaexpg3.svg']/identifier")
          expect(id.text).to eq "action_schemaexpg3.svg"
          id = xml.at("//entry[@fileref = '../../assets/" \
                      "rice_image1.png']/identifier")
          expect(id.text).to eq "rice_image1.png"
        end

        it "should allow user to point fileref to new location conditionally" do
          my_fileref_proc = Proc.new do |ref_folder, fileref|
            if fileref == "document-1/img/action_schemaexpg2.svg"
              fileref = fileref.gsub("img/", "image/")
            end
            fileref = File.join(ref_folder, fileref)
            next fileref
          end
          Metanorma::Collection.set_fileref_resolver(&my_fileref_proc)
          xml = moxml_tree(ccm)
          id = xml.at("//entry[@target = 'doc000000001']/@fileref")
          expect(id.text).to eq "document-1/image/action_schemaexpg2.svg"
        end
      end

      describe "when parsing and rendering model" do
        let(:parse_model) { Metanorma::Collection.parse(yaml_file) }
        let(:collection_opts) do
          {
            format: [:html],
            output_folder: File.join(FileUtils.pwd, OUTPATH),
            compile: {
              install_fonts: false,
            },
            coverpage: "cover1.html",
          }
        end

        let(:compile_adoc) do
          Metanorma::Collection.send(
            :compile_adoc_documents,
            collection_model,
          )
        end

        before do
          my_identifier_proc = Proc.new do |identifier|
            identifier = case identifier
                         when /^spec\/fixtures\/collection\//
                           identifier.gsub("spec/fixtures/collection/", "")
                         else
                           identifier
                         end
            next identifier
          end

          Metanorma::Collection.set_identifier_resolver(&my_identifier_proc)
        end

        it "should allow user to define a proc to run" do
          my_proc = Proc.new { puts "Test Proc!" }
          Metanorma::Collection.unset_fileref_resolver
          Metanorma::Collection.set_pre_parse_model(&my_proc)
          printed = capture_stdout do
            Metanorma::Collection.send(:pre_parse_model, parse_model)
          end
          expect(printed).to include("Test Proc!")
        end

        it "should raise error if adoc files not found" do
          my_dumb_fileref_proc = Proc.new do |ref_folder, fileref|
            /\.adoc$?/.match?(fileref) and fileref = "dunno/#{fileref}"
            fileref = File.join(ref_folder, fileref)
            next fileref
          end

          Metanorma::Collection.set_fileref_resolver(&my_dumb_fileref_proc)

          expect { parse_model.render(collection_opts) }.to raise_error(
            Metanorma::AdocFileNotFoundException, /document-1\.adoc not found!/
          )
        end

        it "should raise error if YAML files not found" do
          my_dumb_fileref_proc = Proc.new do |ref_folder, fileref|
            /\.ya?ml$?/.match?(fileref) and fileref = "dunno/#{fileref}"
            fileref = File.join(ref_folder, fileref)
            next fileref
          end

          Metanorma::Collection.set_fileref_resolver(&my_dumb_fileref_proc)

          expect { parse_model.render(collection_opts) }.to raise_error(
            Metanorma::FileNotFoundException,
            /document-1\/collection\.yml not found!/,
          )
        end

        it "should compile adoc files and return Metanorma::Collection" do
          Metanorma::Collection.unset_fileref_resolver
          xml_paths = [
            "#{INPATH}/document-1/document-1.xml",
            "#{INPATH}/document-2/document-2.xml",
          ]
          xml_paths.each do |x|
            FileUtils.rm_rf(x)
            expect(File.exist?(x)).to be_falsy
          end
          expect(parse_model).to be_instance_of Metanorma::Collection
          xml_paths.each do |x|
            expect(File.exist?(x)).to be_truthy
          end
        end

        it "should render output" do
          Metanorma::Collection.unset_fileref_resolver
          parse_model.render(collection_opts)

          expected_output = {
            "index.html" => "Cover bibdata - Test Title",
            "ISO_12345-1_2024_index.html" => "ISO 12345-1",
            "ISO_12345-2_2024_index.html" => "ISO 12345-2",
          }
          generated_files = Dir["#{OUTPATH}/*"]

          expected_output.each do |k, v|
            expect(generated_files).to include("#{OUTPATH}/#{k}")
            expect(File.read("#{OUTPATH}/#{k}", encoding: "utf-8"))
              .to include(v)
          end
          FileUtils.rm_f("tmp_document-2.presentation.xml")
        end
      end

      describe "when bibdata is in 2.x YAML format" do
        it "should parse 2.x format bibdata (docidentifier: key) via Item.from_yaml" do
          mc = Metanorma::Collection.parse("#{INPATH}/collection_new_v2bibdata.yml")
          expect(mc).to be_instance_of Metanorma::Collection
          bd = mc.bibdata
          expect(bd).not_to be_nil
          expect(Array(bd.docidentifier).first&.content).to eq("12345")
          expect(Array(bd.title).first&.content).to eq("bibdata - Test Title")
          # edition is a structured Edition object in 2.x (not a plain string)
          expect(bd.edition&.content).to eq("12")
        end
      end

      describe "bibdata_yaml_v1_format? format detection" do
        let(:converters_obj) do
          Class.new { include Metanorma::Collection::Config::Converters }.new
        end

        it "detects 1.x format by top-level docid key" do
          h = { "docid" => { "type" => "iso", "id" => "123" } }
          expect(converters_obj.bibdata_yaml_v1_format?(h)).to be true
        end

        it "detects 1.x format by nested docid key" do
          h = { "title" => [{ "content" => "Foo" }],
                "relation" => [{ "bibitem" => { "docid" => { "id" => "bar" } } }] }
          expect(converters_obj.bibdata_yaml_v1_format?(h)).to be true
        end

        it "detects 1.x format by link key" do
          h = { "link" => [{ "type" => "src", "content" => "https://example.com" }] }
          expect(converters_obj.bibdata_yaml_v1_format?(h)).to be true
        end

        it "detects 2.x format (docidentifier:) as not 1.x" do
          h = { "docidentifier" => [{ "type" => "iso", "content" => "123" }] }
          expect(converters_obj.bibdata_yaml_v1_format?(h)).to be false
        end

        it "returns false for nil" do
          expect(converters_obj.bibdata_yaml_v1_format?(nil)).to be false
        end
      end
    end

    describe "flavor-specific bibdata roundtrip" do
      it "roundtrips ISO bibdata with structuredidentifier through from_xml/to_xml" do
        require "relaton/iso"
        xml = <<~XML
          <bibdata type="standard">
            <title language="en" format="text/plain" type="main">Test document</title>
            <docidentifier primary="true" type="ISO">ISO 17302:2016</docidentifier>
            <ext>
              <doctype>international-standard</doctype>
              <structuredidentifier>
                <project-number>ISO 17302</project-number>
              </structuredidentifier>
            </ext>
          </bibdata>
        XML
        item = Relaton::Iso::Item.from_xml(xml)
        expect(item).to be_a(Relaton::Iso::ItemData)
        expect(item.ext).to be_a(Relaton::Iso::Ext)
        output = item.to_xml(bibdata: true)
        expect(output).to include("<structuredidentifier>")
        expect(output).to include("<project-number>ISO 17302</project-number>")
      end
    end

    it "XML collection" do
      mock_pdf
      file = "#{INPATH}/collection1.xml"
      mc = Metanorma::Collection.parse file
      expect(mc).to be_instance_of Metanorma::Collection
      xml = cleanup_id File.read(file, encoding: "UTF-8")
      expect(cleanup_id(mc.to_xml))
        .to be_xml_equivalent_to xml
    end

    it "XML collection with interleaved documents and manifests" do
      mock_pdf
      file = "#{INPATH}/collection1nested.xml"
      mc = Metanorma::Collection.parse file
      expect(mc).to be_instance_of Metanorma::Collection
      xml = cleanup_id File.read(file, encoding: "UTF-8")
      expect(Canon.format_xml(cleanup_id(mc.to_xml)))
        .to be_xml_equivalent_to Canon.format_xml(xml)
    end

    it "XML collection with docs inline" do
      skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
        LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

      mock_pdf
      file = "#{INPATH}/collection_docinline.xml"
      mc = Metanorma::Collection.parse file
      expect(mc).to be_instance_of Metanorma::Collection
      xml = cleanup_id File.read(file, encoding: "UTF-8")
      expect(cleanup_id(mc.to_xml))
        .to be_xml_equivalent_to xml
    end
  end

  it "disambiguates destination filenames" do
    file = "#{INPATH}/collection.dup.yml"
    of = File.join(FileUtils.pwd, OUTPATH)
    col = Metanorma::Collection.parse file
    col.render(
      format: %i[presentation xml html],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: {
        install_fonts: false,
      },
    )
    expect(File.exist?("#{OUTPATH}/dummy.xml")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.1.xml")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.2.xml")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.html")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.1.html")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.2.html")).to be true
    FileUtils.rm_rf of
  end

  describe "rendered collection diagnostics" do
    let(:report) { "#{INPATH}/collection.dup.diagnostics.json" }
    let(:of) { File.join(FileUtils.pwd, OUTPATH) }

    before do
      FileUtils.rm_f(report)
      described_class.parse("#{INPATH}/collection.dup.yml").render(
        format: %i[presentation xml html], output_folder: of,
        coverpage: "collection_cover.html", compile: { install_fonts: false }
      )
    end

    after do
      FileUtils.rm_f(report)
      FileUtils.rm_rf(of)
    end

    it "writes no err.html anywhere in the output or source tree" do
      expect(Dir.glob(["#{OUTPATH}/**/*.err.html", "#{INPATH}/**/*.err.html"]))
        .to be_empty
    end

    it "writes one aggregated <manifest>.diagnostics.json" do
      expect(JSON.parse(File.read(report)))
        .to include("document" => "collection.dup",
                    "diagnostics" => an_instance_of(Array))
    end
  end

  it "renders all members, then aborts naming members whose rendering " \
     "failed (#586)" do
    # A member whose compile produces no outputs (e.g. presentation
    # rendering raised) must not let the collection exit 0 with the
    # document silently missing from the output. The collection renders
    # every remaining member first, then Collection#render raises,
    # attributing the pooled compile errors to the failed member.
    file = "#{INPATH}/collection.dup.yml"
    of = File.join(FileUtils.pwd, OUTPATH)
    col = Metanorma::Collection.parse file
    allow_any_instance_of(Metanorma::Compile).to receive(:compile)
      .and_wrap_original do |m, f, opts|
      if /dummy\.1/.match?(f)
        m.receiver.errors <<
          "Encoding::UndefinedConversionError: \"\\xFF\" to UTF-8"
        nil
      else
        m.call(f, opts)
      end
    end
    err = nil
    begin
      col.render(
        format: %i[presentation xml html],
        output_folder: of,
        coverpage: "collection_cover.html",
        compile: { install_fonts: false },
      )
    rescue Metanorma::RenderFailureException => e
      err = e
    end
    expect(err).not_to be_nil
    expect(err.message).to include("ISO 44002")
    expect(err.message).to include("expected output not generated")
    expect(err.message)
      .to include("Encoding::UndefinedConversionError: \"\\xFF\" to UTF-8")
    expect(err.message).not_to include("ISO 44001")
    expect(err.message).not_to include("ISO 44003")
    # the failure did not stop the remaining members from rendering
    expect(File.exist?("#{OUTPATH}/dummy.html")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.2.html")).to be true
    expect(File.exist?("#{OUTPATH}/dummy.1.html")).to be false
    FileUtils.rm_rf of
  end

  it "inlines sectionsplit documents whole into the collection presentation " \
     "XML (iso-10303#208)" do
    # A sectionsplit document reaching the PDF/presentation concatenation must
    # be inlined whole. Previously it degraded to a bibdata-only <metanorma> in
    # the collection namespace (not the standoc namespace), which mn2pdf's
    # //mn:metanorma XSLT silently drops -- so the collection PDF failed.
    file = "#{INPATH}/collection_sectionsplit.yml"
    of = File.join(FileUtils.pwd, OUTPATH)
    col = Metanorma::Collection.parse file
    col.render(
      format: %i[presentation xml html],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: { install_fonts: false },
    )
    pres = moxml_tree(File.read("#{OUTPATH}/collection.presentation.xml"))
    inner = pres.xpath("//*[local-name()='doc-container']" \
                       "/*[local-name()='metanorma']")
    expect(inner).not_to be_empty
    # every inlined document is in the standoc namespace (not a bibdata-only
    # stub left in the collection namespace) ...
    inner.each do |m|
      expect(m.namespace&.href)
        .to eq("https://www.metanorma.org/ns/standoc")
    end
    # ... and at least the sectionsplit document is inlined with a real body
    expect(inner.any? { |m| m.at_xpath(".//*[local-name()='sections']") })
      .to be true
    FileUtils.rm_rf of
  end

  it "skips indexing of files in coverpage on request" do
    file = "#{INPATH}/collection.dup.yml"
    of = File.join(FileUtils.pwd, OUTPATH)
    col = Metanorma::Collection.parse file
    col.render(
      format: %i[presentation xml html],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: {
        install_fonts: false,
      },
    )
    index = File.read("#{OUTPATH}/index.html")
    expect(index).to include "ISO&nbsp;44001"
    expect(index).not_to include "ISO&nbsp;44002"
    expect(index).to include "ISO&nbsp;44003"
    FileUtils.rm_rf of
  end

  it "inject repository identifiers; leave SVG in logos alone" do
    Dir.chdir("spec")
    file = "../#{INPATH}/collection1.norepo.yml"
    of = File.join(FileUtils.pwd, "../#{OUTPATH}")
    col = Metanorma::Collection.parse file
    col.render(
      format: %i[presentation xml html],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: {
        install_fonts: false,
      },
    )
    Dir.chdir("..")
    index = File.read("#{OUTPATH}/rice-en.final.norepo.xml")
    expect(index).to include "Mass fraction of extraneous matter, milled rice " \
                             "(nonglutinous), sample dividers and " \
                             "recommendations relating to storage and " \
                             "transport conditions"
    # has successfully mapped identifier of ISO 17301-1:2016/Amd.1:2017 in
    # rice-en.final.norepo.xml to the file in the collection,
    # and imported its bibdata
    expect(index).to include 'style="fill:#0f3c80;"' # from SVG logo
    FileUtils.rm_rf of
  end

  it "processes flavor directive" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")

    Dir.chdir("spec")
    yaml = File.read "../#{INPATH}/collection_solo.yml"
    of = File.join(FileUtils.pwd, "../#{OUTPATH}")
    newyaml = "../#{INPATH}/collection_new1.yml"
    isostring = "ISO and IEC maintain terminology databases for use in standardization"
    File.write(newyaml, yaml)
    col = Metanorma::Collection.parse newyaml
    col.render(
      format: %i[presentation xml],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: { install_fonts: false },
    )
    # manifest docid has docid type iso
    expect(File.read("#{of}/collection.xml"))
      .to include(isostring)

    File.write(newyaml, yaml.sub("  - documents-inline",
                                 "  - documents-inline\n  - flavor: standoc"))
    col = Metanorma::Collection.parse newyaml
    col.render(
      format: %i[presentation xml],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: { install_fonts: false },
    )
    expect(File.read("#{of}/collection.xml"))
      .not_to include(isostring)

    File.write(newyaml, yaml.sub("  - documents-inline",
                                 "  - documents-inline\n  - flavor: iso")
        .sub("type: iso", "type: fred"))
    # get flavor from directive not docid
    col = Metanorma::Collection.parse newyaml
    col.render(
      format: %i[presentation xml],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: { install_fonts: false },
    )
    expect(File.read("#{of}/collection.xml"))
      .to include(isostring)

    File.write(newyaml, yaml.sub("  - documents-inline",
                                 "  - documents-inline\n  - flavor: oiml")
        .sub("type: iso", "type: fred"))
    # derive flavor from taste
    col = Metanorma::Collection.parse newyaml
    col.render(
      format: %i[presentation xml],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: { install_fonts: false },
    )
    expect(File.read("#{of}/collection.xml"))
      .to include(isostring)

    File.write(newyaml, yaml.sub("type: iso", "type: fred"))
    # ignorable flavor from docid
    col = Metanorma::Collection.parse newyaml
    col.render(
      format: %i[presentation xml],
      output_folder: of,
      coverpage: "collection_cover.html",
      compile: { install_fonts: true, agree_to_terms: true },
    )
    expect(File.read("#{of}/collection.xml"))
      .not_to include(isostring)

    File.write(newyaml, yaml.sub("  - documents-inline",
                                 "  - documents-inline\n  - flavor: fred"))
    begin
      expect do
        Metanorma::Collection.parse newyaml
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end

    FileUtils.rm_rf of
  end

  it "materialises an absolute coverpage-pdf-portfolio path into the " \
     "output folder for child processes that cannot read gem-internal " \
     "paths" do
    Dir.mktmpdir do |src|
      newyaml = "#{INPATH}/collection_abs_portfolio.yml"
      of = File.join(FileUtils.pwd, OUTPATH)
      begin
        pdf = File.join(src, "pdfportfolio_default_page.pdf")
        File.binwrite(pdf, "%PDF-1.4\nfake portfolio bytes\n")
        File.write(newyaml,
                   File.read("#{INPATH}/collection_solo.yml")
                     .sub("  - documents-inline",
                          "  - documents-inline\n" \
                          "  - coverpage-pdf-portfolio: #{pdf}"))
        col = Metanorma::Collection.parse newyaml
        col.render(
          format: %i[presentation xml],
          output_folder: of,
          coverpage: "collection_cover.html",
          # members have broken anchors on purpose; this tests rendering,
          # not the gate
          compile: { install_fonts: false, novalid: true },
        )
        directive = col.directives
          .find { |d| d.key == "coverpage-pdf-portfolio" }
        expect(Pathname.new(directive.value).absolute?).to be true
        expect(File.expand_path(directive.value))
          .to eq File.expand_path(
            File.join(of, "pdfportfolio_default_page.pdf")
          )
        expect(File.binread(directive.value)).to eq File.binread(pdf)
        # the presentation XML is what mn2pdf XPath-reads the directive from
        pres = moxml_tree(
          File.read("#{OUTPATH}/collection.presentation.xml")
        )
        xval = pres.at_xpath("//*[local-name()='directive']" \
                             "[*[local-name()='key']=" \
                             "'coverpage-pdf-portfolio']" \
                             "/*[local-name()='value']")
        expect(xval&.text).to eq directive.value
      ensure
        FileUtils.rm_f newyaml
        FileUtils.rm_rf of
      end
    end
  end

  it "materialises an absolute keystore-pdf-portfolio path the same way" do
    Dir.mktmpdir do |src|
      newyaml = "#{INPATH}/collection_abs_keystore.yml"
      of = File.join(FileUtils.pwd, OUTPATH)
      begin
        ks = File.join(src, "portfolio.p12")
        File.binwrite(ks, "fake keystore bytes")
        File.write(newyaml,
                   File.read("#{INPATH}/collection_solo.yml")
                     .sub("  - documents-inline",
                          "  - documents-inline\n" \
                          "  - keystore-pdf-portfolio: #{ks}"))
        col = Metanorma::Collection.parse newyaml
        col.render(
          format: %i[presentation xml],
          output_folder: of,
          coverpage: "collection_cover.html",
          # members have broken anchors on purpose; this tests rendering,
          # not the gate
          compile: { install_fonts: false, novalid: true },
        )
        directive = col.directives
          .find { |d| d.key == "keystore-pdf-portfolio" }
        expect(Pathname.new(directive.value).absolute?).to be true
        expect(File.expand_path(directive.value))
          .to eq File.expand_path(File.join(of, "portfolio.p12"))
        expect(File.binread(directive.value)).to eq File.binread(ks)
      ensure
        FileUtils.rm_f newyaml
        FileUtils.rm_rf of
      end
    end
  end

  it "keeps a relative coverpage-pdf-portfolio relative to the output " \
     "folder without copying it" do
    newyaml = "#{INPATH}/collection_rel_portfolio.yml"
    of = File.join(FileUtils.pwd, OUTPATH)
    begin
      File.write(newyaml,
                 File.read("#{INPATH}/collection_solo.yml")
                   .sub("  - documents-inline",
                        "  - documents-inline\n" \
                        "  - coverpage-pdf-portfolio: cover.pdf"))
      col = Metanorma::Collection.parse newyaml
      col.render(
        format: %i[presentation xml],
        output_folder: of,
        coverpage: "collection_cover.html",
        # members have broken anchors on purpose; this tests rendering,
        # not the gate
        compile: { install_fonts: false, novalid: true },
      )
      directive = col.directives
        .find { |d| d.key == "coverpage-pdf-portfolio" }
      expect(Pathname.new(directive.value).relative?).to be true
      expect(File.exist?(File.join(of, "cover.pdf"))).to be false
    ensure
      FileUtils.rm_f newyaml
      FileUtils.rm_rf of
    end
  end

  it "uses local bibdata, preface in prefatory content if needed" do
    skip "metanorma-iho is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iho")

    of = File.join(FileUtils.pwd, OUTPATH)
    col = Metanorma::Collection.parse "#{INPATH}/collection-iho.yml"
    col.render(
      format: %i[html presentation xml],
      output_folder: of,
      coverpage: "cover-iho.html",
      compile: { install_fonts: true, agree_to_terms: true },
    )
    # manifest docid has docid type iso
    index = File.read("#{of}/index.html")
    expect(index)
      .to include("Changes to this Specification are coordinated by the IHO S-100 Working Group")
    expect(index)
      .to include("IHO S-97 IHO Guidelines")
    expect(index)
      .to include("S-100WG")
  end

  it "extract custom fonts from collection XML for PDF", :fontist do
    mock_pdf
    of = File.join(FileUtils.pwd, OUTPATH)
    col = Metanorma::Collection.parse "#{INPATH}/collection-iho.yml"
    renderer = nil
    allow(Metanorma::Collection::Renderer)
      .to receive(:new)
      .and_wrap_original do |orig, *args|
      renderer = orig.call(*args)
      allow(renderer).to receive(:pdfconv).and_call_original
      renderer
    end

    col.render(
      format: %i[pdf presentation xml],
      output_folder: of,
      coverpage: "cover-iho.html",
      compile: { install_fonts: true, agree_to_terms: true, progress: false },
    )
    expect(renderer)
      .to have_received(:pdfconv)
      .with(hash_including(fonts: "Mitimasu;Monoisome",
                           mn2pdf: { font_manifest: hash_including(
                             "Mitimasu" => anything,
                             "Monoisome" => anything,
                           ) }))
  end

  it "prefatory bibdata carries exactly one <edition>, the collection's own" do
    mock_pdf
    mc = Metanorma::Collection.parse "#{INPATH}/collection1.yml"
    xml = mc.prefatory_parse_semantic(<<~CONTENT)
      = Standard
      :edition: 4

      == Clause
      Welcome to our collection
    CONTENT
    bd = xml.at("//xmlns:bibdata")
    editions = bd.xpath("//xmlns:edition")
    # A bibitem has exactly one edition; fusing the collection's edition
    # into the chunk's own produced two and aborted relaton re-parses
    # (relaton/relaton-db#149). The chunk's own edition survives; the
    # collection's is stripped before the merge.
    expect(editions.size).to eq(1)
    expect(editions.first.text).to eq("4")
  end

  it "renders prefatory content from the semantic model DOM" do
    mc = Metanorma::Collection.parse "#{INPATH}/collection1.yml"
    out = mc.prefatory_parse("= Standard\n\n== Clause\nWelcome here\n")
    expect(out).to include("Welcome here")
  end
end
