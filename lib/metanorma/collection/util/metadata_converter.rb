# frozen_string_literal: true

module Metanorma
  class Collection
    module Util
      # The converter surface the collection reads: docid prefixes
      # (#docid_prefix), i18n, document metadata (#info, #meta) and the
      # Liquid cover (#populate_template), plus #parse for the prefatory
      # and final content snippets. The metadata surface lives on
      # IsoDoc::Convert, which the presentation XML converter shares; none
      # of it needs the legacy IsoDoc::HtmlConvert class (frozen, deleted
      # under B6, metanorma/metanorma#1545).
      #
      # The snippets are HTML, so #parse takes the HTML block overrides
      # (IsoDoc::HtmlFunction::Html, the module IsoDoc::HtmlConvert
      # includes): without them a sourcecode block renders as a <p> that
      # loses its whitespace, and an image loses its <picture> wrapper.
      # This converter only parses snippets; it never converts a document,
      # so the module's document-level methods (#convert1, #postprocess)
      # are not reached.
      #
      # The format stays :html, as the legacy converter's was, so a
      # +formats="html"+ passthrough in prefatory content is still kept.
      #
      # Loaded on first use: IsoDoc is in memory once the flavor is.
      class MetadataConverter < ::IsoDoc::PresentationXMLConvert
        include ::IsoDoc::HtmlFunction::Html

        def initialize(options)
          super
          @format = :html
          @suffix = "html"
        end
      end
    end
  end
end
