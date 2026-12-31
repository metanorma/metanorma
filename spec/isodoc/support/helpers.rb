# Helpers for the restored isodoc specs (spec/isodoc/**).
#
# The consolidated spec_helper carries the metanorma-standoc spec contracts.
# These specs were written against the archived isodoc gem's own spec_helper,
# whose helpers differ (the word header, and the id-mint mock's seam). They are
# scoped to spec/isodoc here so neither spec tree has to adopt the other's
# contracts.
#
# Loaded through spec/support/isodoc.rb, which spec_helper picks up via its
# spec/support/** glob. The module is prepended, not included, so it wins over
# the globally included UuidMock regardless of the support-file load order.
module Metanorma
  module SpecHelpers
    def presxml_options
      { semanticxmlinsert: "false" }
    end

    def new_xrefs
      klass = Metanorma::Presentation::XMLConvert.new(language: "en", script: "Latn")
      klass.i18n_init("en", "Latn", nil)
      Metanorma::Presentation::Xref
        .new("en", "Latn", klass, klass.i18n,
             { bibrender: klass.bibrenderer })
    end

    # :bibdata is the full relaton hash of //bibdata, tested in
    # metadata_bibdata_spec.rb; too bulky to pin in each metadata test
    def metadata(hash)
      hash.sort.to_h.delete_if do |k, v|
        k == :bibdata || v.nil? || (v.respond_to?(:empty?) && v.empty?)
      end
    end

    # The isodoc goldens are compared through this stripper, which also
    # normalises the Presentation XML id surfaces (semx-id, fmt-*
    # source/target/reference) that the standoc one in spec_helper does not
    # know about.
    def strip_guid(xml)
      xml.gsub(%r{ id="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' id="_"')
         .gsub(%r{ target="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' target="_"')
         .gsub(%r{ from="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' from="_"')
         .gsub(%r{ to="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' to="_"')
         .gsub(%r{ source="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' source="_"')
         .gsub(%r{ container="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' container="_"')
         .gsub(%r{ original-id="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' original-id="_"')
         .gsub(%r{ original-reference="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"}, ' original-reference="_"')
         .gsub(%r( href="#_?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"), ' href="#_"')
         .gsub(%r( href="#fn:_?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"), ' href="#fn:_"')
         .gsub(%r( id="[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"), ' id="_"')
         .gsub(%r( id="ftn_?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{13}"), ' id="ftn_"')
         .gsub(%r( id="fn:_?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"), ' id="fn:_"')
         .gsub(%r( name="_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12,13}"), ' name="_"')
         .gsub(%r( reference="[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"), ' reference="_"')
         .gsub(%r[ src="([^/]+)/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.], ' src="\\1/_.')
         .gsub(%r[ semx-id="([^"]+)"], "")
         .gsub(%r[ _Ref\d+{8,10}], " _Ref")
         .gsub(%r[:_Ref\d+{8,10}], ":_Ref")
      # escape_zs_chars(xml)
    end

    # Pin the Presentation XML id mint seam to an incrementing counter,
    # so golden fixtures record stable `_1`, `_2`, ... ids. In production
    # the mints are content-derived: PresentationXMLConvert#minted_id
    # hashes its seed through Metanorma::Presentation::XMLConvert#contenthash_str
    # (string seeds) or Metanorma::Utils.contenthash (element seeds). The
    # mock replaces both hash sources with one shared counter, so each
    # mint still receives exactly one mock id per call, in conversion
    # order. The contenthash cleanup pass is held at identity, so the mock
    # ids survive into the compared output.
    def mock_uuid_increment
      counter = 0
      mint = ->(*) do
        counter += 1
        "_#{counter}"
      end

      allow(Metanorma::Presentation::XMLConvert).to receive(:new).and_wrap_original do |m, *args|
        instance = m.call(*args)
        allow(instance).to receive(:contenthash_str, &mint)
        allow(Metanorma::Utils).to receive(:contenthash, &mint)
        instance
      end

      # Mock content hashing in the cleanup pass, preserving these GUIDs
      # instead
      allow_any_instance_of(Metanorma::Presentation::XMLConvert)
        .to receive(:add_new_contenthash_id) do |_instance, doc, *args|
        ret = doc.xpath("//*[@id]").each_with_object({}) do |x, m|
          # should always be true
          m[x["id"]] = x["id"]
          args[0][x["id"]] = x["id"]
        end
        warn ret
        ret
      end
    end

    # The isodoc word goldens open with this header; WORD_HDR in
    # spec/spec_helper.rb is the standoc one. The isodoc specs reference this
    # one by its qualified name: a constant in a prepended module is not in the
    # specs' lexical scope, so an unqualified WORD_HDR resolves to standoc's.
    WORD_HDR = <<~HEADER.freeze
      <html
        xmlns:epub="http://www.idpf.org/2007/ops"
        xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office"
        xmlns:w="urn:schemas-microsoft-com:office:word"
        xmlns:m="http://schemas.microsoft.com/office/2004/12/omml"
        lang="en">
          <head> <meta http-equiv="Content-Type" content="text/html; charset=UTF-8"/> <style> </style> </head>
        <body lang="EN-US" link="blue" vlink="#954F72">
          <div class="WordSection1">
            <p> </p>
          </div>
          <p class="section-break"><br clear="all" class="section"/></p>
          <div class="WordSection2">
           <p class="page-break">
           <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
         </p>
         <div class="TOC" id="_">
           <p class="zzContents">Table of contents</p>
         </div>
    HEADER
  end
end

RSpec.configure do |config|
  config.prepend Metanorma::SpecHelpers, file_path: %r{spec/isodoc}
end
