require_relative "document_handoff"
require_relative "presentation_function/block"
require_relative "presentation_function/source"
require_relative "presentation_function/list"
require_relative "presentation_function/list_to_table"
require_relative "presentation_function/reqt"
require_relative "presentation_function/concepts"
require_relative "presentation_function/designations"
require_relative "presentation_function/terms"
require_relative "presentation_function/xrefs"
require_relative "presentation_function/erefs"
require_relative "presentation_function/inline"
require_relative "presentation_function/modified"
require_relative "presentation_function/math"
require_relative "presentation_function/section"
require_relative "presentation_function/section_refs"
require_relative "presentation_function/annex"
require_relative "presentation_function/title"
require_relative "presentation_function/refs"
require_relative "presentation_function/docid"
require_relative "presentation_function/docid_semantic"
require_relative "presentation_function/index"
require_relative "presentation_function/bibdata"
require_relative "presentation_function/metadata"
require_relative "presentation_function/footnotes"
require_relative "presentation_function/ids"
require_relative "presentation_function/cleanup"

module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def initialize(options)
      @format = :presentation
      @suffix = "presentation.xml"
      @new_ids = {} # guids assigned within Presentation XML
      # content seeds already minted, for deterministic disambiguation
      @minted_seeds = Hash.new(0)
      super
    end

    def convert1(docxml, filename, dir)
      presxml_convert_init(docxml, filename, dir)
      conversions(docxml)
      cleanup(docxml.root)
      validate(docxml.root)
      return "" if @options[:omit_presentation_xml_artifact]

      # One pass over the serialized document: the two gsubs copied the
      # 24 MB presentation XML once each.
      docxml.to_xml.gsub(/&lt;|&gt;/,
                         "&lt;" => "&#x3c;", "&gt;" => "&#x3e;")
    end

    # Hand the transformed DOM to same-compile consumers (HTML) when the
    # compile driver asked for the handoff.
    def document_converted(docxml, output_filename)
      return unless @options[:store_presentation_document]

      Metanorma::Presentation::DocumentHandoff.store(output_filename, docxml)
    end

    def counter_init
      @counter = Metanorma::Presentation::XrefGen::Counter.new(0, {})
    end

    def presxml_convert_init(docxml, filename, dir)
      @outputdir = dir
      @outputfile = Pathname.new(filename).basename.to_s
      docid_prefixes(docxml) # feeds @xrefs.parse citation processing
      provide_ids docxml # feeds @xrefs.parse
      bibitem_lookup(docxml) # feeds citeas
      @xrefs.parse docxml
      @xrefs.klass.meta = @meta
      counter_init
    end

    def validate(docxml)
      id_validate(docxml)
    end

    def bibitem_lookup(docxml)
      @bibitem_lookup ||= docxml.xpath(ns("//references/bibitem"))
        .each_with_object({}) do |b, m|
        m[b["id"]] = b
        m[b["anchor"]] = b
      end
    end

    def conversions(docxml)
      metadata docxml
      bibdata docxml
      section docxml
      block docxml
      terms docxml
      inline docxml
    end

    # parse annex after term, references,
    # to deal with single-term and single-ref annexes
    def section(docxml)
      references docxml
      # feeds middle_title
      # triggers xrefs reparse, so put references before all other sections,
      # which alter titles and thus can alter xrefs
      rearrange_clauses docxml # feeds toc, display_order, clausetitle,
      # clause, middle_title
      middle_title docxml
      missing_title docxml # feeds clause
      annex docxml
      clause docxml # feeds clausetitle
      term docxml
      clausetitle docxml # feeds floattitle
      floattitle docxml # feeds rearrange_clauses
      index docxml # fed by strip_duplicate_ids
      toc docxml
      display_order docxml # feeds document_footnotes
    end

    def block(docxml)
      amend docxml # feeds all other blocks
      table docxml
      figure docxml
      sourcecode docxml
      formula docxml
      example docxml
      note docxml
      admonition docxml
      source docxml
      ul docxml # feeds list_to_table
      ol docxml # feeds list_to_table
      list_to_table docxml
      dl docxml
      quote docxml
      permission docxml
      requirement docxml
      recommendation docxml
      requirement_render docxml
    end

    def inline(docxml)
      document_footnotes docxml
      comments docxml
      fmt_ref docxml # feeds citeas, xref, eref, origin, concept
      citeas docxml # feeds xref, eref, origin, concept
      xref docxml
      eref docxml # feeds eref2link
      origin docxml # feeds eref2link
      concept docxml
      eref2link docxml # feeds link
      link docxml
      mathml docxml
      ruby docxml
      variant docxml
      identifier docxml
      date docxml
      passthrough docxml
      inline_format docxml
    end

    def terms(docxml)
      termcontainers docxml
      termexample docxml
      termnote docxml
      termdefinition docxml
      designation docxml
      termsource docxml
      related docxml
      termcleanup docxml
    end

    def metanorma_extension_insert_pt(xml)
      xml.at(ns("//metanorma-extension")) ||
        xml.at(ns("//bibdata"))&.add_next_sibling("<metanorma-extension/>")
          &.first ||
        xml.root.elements.first.add_previous_sibling("<metanorma-extension/>")
          .first
    end

    def postprocess(result, filename, _dir)
      unless @options[:omit_presentation_xml_artifact]
        to_xml_file(result, filename)
      end
      @files_to_delete.each { |f| FileUtils.rm_rf f }
    end

    def to_xml_file(result, filename)
      File.open(filename, "w:UTF-8") { |f| f.write(result) }
    end
  end
end
end
