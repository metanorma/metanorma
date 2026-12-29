# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # The processor-generated <metanorma-extension> metadata: the semantic
      # flags and presentation hints the legacy front end derives from the
      # document attributes in its metadata and TOC cleanups.
      module ExtensionMetadata
        private

        def metanorma_extension(root)
          extension = ::Metanorma::Standoc::Document::Metadata::MetanormaExtension.new
          extension.semantic_metadata = semantic_metadata(root)
          extension.presentation_metadata = presentation_metadata
          unitsml = unitsml_extension
          extension.unitsml = unitsml if unitsml
          extension
        end

        def semantic_metadata(root)
          ::Metanorma::Standoc::Document::Metadata::SemanticMetadata.new(
            stage_published: extension_stage_published(root),
          )
        end

        def presentation_metadata
          levels = toc_levels
          ::Metanorma::Standoc::Document::Metadata::PresentationMetadata.new(
            document_scheme: document_scheme,
            output_extensions: output_extensions,
            toc_heading_levels: levels[:toc],
            html_toc_heading_levels: levels[:html],
            doc_toc_heading_levels: levels[:doc],
            pdf_toc_heading_levels: levels[:pdf],
          )
        end

        # The :docstage-published: attribute trumps; otherwise the stage of
        # the bibliographic record decides (published stages at 60 and up,
        # or the literal "published").
        def extension_stage_published(root)
          declared = @node&.attr("docstage-published")
          unless declared.nil?
            return declared == "true" ? "true" : "false"
          end

          stage = root.bibdata&.status&.stage&.content.to_s
          published = stage.casecmp("published").zero? ||
            (!stage.empty? && stage.to_i.positive? && stage.to_i >= 60)
          published ? "true" : "false"
        end

        def document_scheme
          return unless @converter && @node

          @converter.document_scheme(@node)&.to_s
        end

        def output_extensions
          value = @node&.attr("mn-output-extensions")
          return if value.nil?

          value = value.split(",").map(&:strip).reject(&:empty?).join(",")
          value.empty? ? nil : value
        end

        def toc_levels
          defaults = toc_default
          toclevels = @node&.attr("toclevels")
          {
            toc: (toclevels || defaults[:html_levels]).to_s,
            html: (@node&.attr("toclevels-html") ||
                   @node&.attr("htmltoclevels") || toclevels ||
                   defaults[:html_levels]).to_s,
            doc: (@node&.attr("toclevels-doc") ||
                  @node&.attr("doctoclevels") || toclevels ||
                  defaults[:word_levels]).to_s,
            pdf: (@node&.attr("toclevels-pdf") || toclevels ||
                  defaults[:pdf_levels]).to_s,
          }
        end

        def toc_default
          (@converter && @converter.toc_default) ||
            { word_levels: 2, html_levels: 2, pdf_levels: 2 }
        end
      end
    end
  end
end
