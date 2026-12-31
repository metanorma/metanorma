require "spec_helper"

# Phase 1A of the teardown (metanorma/mxg #65): the frozen legacy
# IsoDoc::Function mixins, the legacy HTML/CSS assets and the SCSS build
# leg are deleted. Live helpers moved to
# IsoDoc::PresentationFunction::Utils (presentation/Xref) and
# IsoDoc::HtmlSnippet (HTML fragment rendering inherited by Convert).
RSpec.describe "removed legacy IsoDoc code and assets" do
  let(:root) { File.expand_path("../..", __dir__) }

  def lib_files
    Dir.glob(File.join(root, "lib/**/*.rb"))
  end

  it "deletes lib/isodoc/function and the Function namespace" do
    expect(File.exist?(File.join(root, "lib/isodoc/function"))).to be(false)
    expect(File.exist?(File.join(root, "lib/isodoc/function.rb"))).to be(false)
    expect(defined?(IsoDoc::Function)).to be_nil
    expect(lib_files.select { |f| File.read(f).include?("isodoc/function") })
      .to be_empty
  end

  it "deletes the legacy HTML/CSS assets and stylesheet code" do
    %w(lib/isodoc/base_style lib/isodoc/html/scripts.html
       lib/isodoc/generic/html lib/isodoc/css.rb
       lib/isodoc/sassc_importer.rb).each do |path|
      expect(File.exist?(File.join(root, path))).to be(false), path
    end
    expect(defined?(SasscImporter)).to be_nil
    conv = IsoDoc::Convert.new({})
    %i[html_doc_path convert1 convert1_namespaces populate_css
       generate_css precompiled_style_or_original localpath
       scss_fontheader convert_scss compile_scss scss_load_paths
       sassc_available? write_css preprocess_css].each do |m|
      expect(conv.respond_to?(m)).to be(false), m.to_s
    end
  end

  it "keeps the live presentation helpers on Convert and Xref" do
    conv = IsoDoc::PresentationXMLConvert.new({})
    %i[csv_attribute_extract get_clause_id get_note_container_id
       fragment_verbatim_text? text_node_xml populate_template
       labelled_ancestor cleanup_entities sentence_join extract_delims
       i18n_delim clausedelim single_term_clause? norm_ref_xpath
       bibliography_xpath info init_file emf? eps? imgfile_suffix
       save_dataimage].each do |m|
      expect(conv.respond_to?(m)).to be(true), m.to_s
    end
    %i[csv_attribute_extract fragment_verbatim_text? text_node_xml
       labelled_ancestor].each do |m|
      expect(IsoDoc::Xref.allocate.respond_to?(m)).to be(true), m.to_s
    end
  end

  it "keeps HTML fragment rendering on Convert" do
    expect(IsoDoc::Convert.ancestors).to include(IsoDoc::HtmlSnippet)
    expect(IsoDoc::Convert.new({}).respond_to?(:parse)).to be(true)
  end
end
