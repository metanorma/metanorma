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
          attachments = Array(@extension_attachments)
          unless attachments.empty?
            extension.attachment = attachments.map do |entry|
              ::Metanorma::Standoc::Document::Metadata::MetanormaExtension::Attachment.new(
                name: entry[:name], content: entry[:content],
              )
            end
          end
          extension
        end

        def semantic_metadata(root)
          metadata = ::Metanorma::Standoc::Document::Metadata::SemanticMetadata.new(
            stage_published: extension_stage_published(root),
          )
          apply_metadata_attributes(metadata, "semantic-metadata")
          metadata
        end

        def presentation_metadata
          levels = toc_levels
          metadata = ::Metanorma::Standoc::Document::Metadata::PresentationMetadata.new(
            document_scheme: document_scheme,
            output_extensions: output_extensions,
            toc_heading_levels: levels[:toc],
            html_toc_heading_levels: levels[:html],
            doc_toc_heading_levels: levels[:doc],
            pdf_toc_heading_levels: levels[:pdf],
          )
          metadata.index_case_sensitive = index_case_sensitive
          metadata.coverpage_image = coverpage_images("coverpage-image")
          metadata.innercoverpage_image =
            coverpage_images("innercoverpage-image")
          metadata.tocside_image = coverpage_images("tocside-image")
          metadata.backpage_image = coverpage_images("backpage-image")
          apply_metadata_attributes(metadata, "presentation-metadata")
          metadata
        end

        COVERPAGE_IMAGE_ATTR = /\A(?:image:)?([^\[]+)\[([^\]]*)\]\z/.freeze
        private_constant :COVERPAGE_IMAGE_ATTR

        def coverpage_images(name)
          value = @node&.attr(name)
          return if value.nil? || value.empty?

          images = value.to_s.split(",").filter_map do |item|
            match = COVERPAGE_IMAGE_ATTR.match(item)
            src, alt = match ? [match[1], match[2]] : [item, nil]
            next if src.empty?

            ::Metanorma::Standoc::Document::Metadata::CoverpageImage::Image.new(
              src: image_uri(src, image_type(src)), alt: alt,
            )
          end
          return if images.empty?

          ::Metanorma::Standoc::Document::Metadata::CoverpageImage.new(
            image: images,
          )
        end

        # The document attributes whose names carry processor metadata
        # (`presentation-metadata-<name>`, `semantic-metadata-<name>`): each
        # value's CSV items become entries of the typed metadata child the
        # name maps to (converter/base.rb metadata_attrs).
        def apply_metadata_attributes(metadata, prefix)
          attributes = @node&.attributes
          return unless attributes.respond_to?(:to_h)

          rules = metadata.class.mappings_for(:xml).elements.to_h do |rule|
            [rule.name.to_s, rule.to]
          end
          attributes.to_h.each do |name, value|
            key = name.to_s
            next unless key.start_with?("#{prefix}-")

            attribute = rules[key.delete_prefix("#{prefix}-")] or next
            text = ::Metanorma::Utils.unescape_html(
              value.to_s.gsub("&amp;#", "&#"),
            )
            text = escape_metadata_links(text)
            values = ::Metanorma::Utils.csv_split(text, ",") || []
            next if values.empty?

            definition = metadata.class.attributes[attribute]
            assigned = if definition&.collection?
                         Array(metadata.public_send(attribute)) + values
                       elsif values.size == 1
                         values.first
                       else
                         text
                       end
            metadata.public_send("#{attribute}=", assigned)
          end
        end

        # Legacy LinkProtectPreprocessor escapes bare URLs in every input
        # line Asciidoctor treats as body text, including processor
        # metadata attribute overrides when the source opens with a blank
        # line before the doctitle (then the overrides land after the
        # header boundary and are preprocessed as body).
        def escape_metadata_links(text)
          return text unless legacy_header_attribute_escaped?
          return text unless defined?(::Metanorma::Standoc::LinkProtectPreprocessor)

          ::Metanorma::Standoc::LinkProtectPreprocessor.new
            .escape_line(text, false)
        rescue StandardError
          text
        end

        def legacy_header_attribute_escaped?
          path = @node&.attr("docfile").to_s
          return false if path.empty? || !File.file?(path)

          first = File.open(path, "rb") { |file| file.gets }.to_s
          first.strip.empty?
        end

        # The index case-folding opt-out (metanorma/metanorma#298).
        def index_case_sensitive
          value = @node&.attr("index-case-sensitive")
          return if value.nil? || value == "false"

          "true"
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
