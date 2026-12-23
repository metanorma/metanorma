# frozen_string_literal: true

module Metanorma
  class Collection
    module Util
      # The converter surface the collection reads: docid prefixes
      # (#docid_prefix), i18n, document metadata (#info, #meta) and the
      # Liquid cover (#populate_template), plus #parse for the prefatory
      # and final content snippets. All of it lives on IsoDoc::Convert,
      # which the presentation XML converter shares; none of it needs the
      # legacy IsoDoc::HtmlConvert (frozen, deleted under B6,
      # metanorma/metanorma#1545).
      #
      # The format stays :html, as the legacy converter's was, so a
      # +formats="html"+ passthrough in prefatory content is still kept.
      #
      # Loaded on first use: IsoDoc is in memory once the flavor is.
      class MetadataConverter < ::IsoDoc::PresentationXMLConvert
        def initialize(options)
          super
          @format = :html
          @suffix = "html"
        end

        # IsoDoc::Function::Blocks#para_class asks this; only the frozen
        # HTML and Word mixins define it.
        def in_comment
          @in_comment
        end
      end
    end
  end
end
