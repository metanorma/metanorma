# frozen_string_literal: true

# metanorma-generic's spec constants and helpers, carried over from its
# spec/spec_helper.rb (the ones its restored specs use). They cannot live in
# the root spec/spec_helper.rb: the root OPTIONS, BLANK_HDR and
# ASCIIDOC_BLANK_HDR are the standoc backend's, and a bare constant reference
# inside an example group resolves to the top-level one before any included
# module — an unscoped OPTIONS would silently convert on the standoc backend.
# The colliding constants are therefore qualified at the use site; only the
# methods are mixed into the generic example groups.
require "metanorma/generic"

module GenericSpecHelpers
  # Separator-agnostic: the file_path metadata carries OS-native separators.
  SPEC_FILE_PATH = %r{spec[/\\]metanorma[/\\]generic[/\\]}

  OPTIONS = [{ backend: :generic, header_footer: true }].freeze

  ASCIIDOC_BLANK_HDR = <<~HDR
    = Document title
    Author
    :docfile: test.adoc
    :nodoc:
    :novalid:

  HDR

  BLANK_HDR = <<~HDR.freeze
    <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Generic::VERSION}" flavor="generic">
    <bibdata type="standard">
     <title language="en" type="main">Document title</title>
      <docidentifier primary="true" type="Acme">Acme</docidentifier>
      <contributor>
        <role type="author"/>
        <organization>
          <name>#{Metanorma::Generic::ORGANIZATION_NAME_LONG}</name>
          <abbreviation>#{Metanorma::Generic::ORGANIZATION_NAME_SHORT}</abbreviation>
        </organization>
      </contributor>
      <contributor>
        <role type="publisher"/>
        <organization>
          <name>#{Metanorma::Generic::ORGANIZATION_NAME_LONG}</name>
          <abbreviation>#{Metanorma::Generic::ORGANIZATION_NAME_SHORT}</abbreviation>
        </organization>
      </contributor>

      <language>en</language>
      <script>Latn</script>
      <status>
             <stage>published</stage>
     </status>
      <copyright>
        <from>#{Time.now.year}</from>
        <owner>
          <organization>
            <name>#{Metanorma::Generic::ORGANIZATION_NAME_LONG}</name>
          <abbreviation>#{Metanorma::Generic::ORGANIZATION_NAME_SHORT}</abbreviation>
          </organization>
        </owner>
      </copyright>
      <ext>
      <doctype>standard</doctype>
      <flavor>generic</flavor>
      </ext>
    </bibdata>
              <metanorma-extension>
                    <semantic-metadata>
           <stage-published>true</stage-published>
        </semantic-metadata>
              <presentation-metadata>
                <toc-heading-levels>2</toc-heading-levels>
           <html-toc-heading-levels>2</html-toc-heading-levels>
           <doc-toc-heading-levels>2</doc-toc-heading-levels>
           <pdf-toc-heading-levels>2</pdf-toc-heading-levels>
              </presentation-metadata>
            </metanorma-extension>
  HDR

  def metadata(xml)
    # :bibdata is the full relaton hash of //bibdata, populated and
    # tested in isodoc; too bulky to pin in each metadata test
    xml.sort.to_h.delete_if do |k, v|
      k == :bibdata || v.nil? || (v.respond_to?(:empty?) && v.empty?)
    end
  end

  def fixture_path(path)
    File.join(File.expand_path("../fixtures", __dir__), path)
  end

  def strip_guid(xml)
    xml.gsub(%r{ id="_[^"]+"}, ' id="_"')
      .gsub(%r{ semx-id="[^"]*"}, "")
      .gsub(%r{ target="_[^"]+"}, ' target="_"')
      .gsub(%r{ source="_[^"]+"}, ' source="_"')
      .gsub(%r{ href="#_[^"]+"}, ' href="#_"')
      .gsub(%r{<fetched>[^<]+</fetched>}, "<fetched/>")
      .gsub(%r{ schema-version="[^"]+"}, "")
  end

  def presxml_options
    { semanticxmlinsert: "false" }
  end
end

RSpec.configure do |config|
  config.include GenericSpecHelpers, file_path: GenericSpecHelpers::SPEC_FILE_PATH

  # context_spec (and any taste test) reconfigures the global
  # Metanorma::Generic configuration; a leaked default_stage then flips
  # the status stage of every later example. Reset it per example, then
  # set the defaults each run starts from.
  config.before(:each, file_path: GenericSpecHelpers::SPEC_FILE_PATH) do
    Metanorma::Generic.configuration = nil
    Metanorma::Generic.configure do |cn|
      cn.organization_name_short = Metanorma::Generic::ORGANIZATION_NAME_SHORT
      cn.organization_name_long = Metanorma::Generic::ORGANIZATION_NAME_LONG
    end
  end
end
