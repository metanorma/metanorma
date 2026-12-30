# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module AncillaryBlocks
        # Block containing a figure: a visual rather than textual asset, possibly with accompanying text.
        class FigureBlock < Metanorma::Document::Components::Blocks::BasicBlockNoNotes
          # A URI or other reference intended to link to an externally hosted image (or equivalent).
          attribute :source, :string

          # The block should be excluded from any automatic numbering of blocks of this class in the document.
          attribute :unnumbered, :boolean

          # Define a subsequence for numbering of this block; e.g. if this block would be numbered
          # as 7, but it has a subsequence value of XYZ, this block, and all consecutive blocks
          # of the same class and with the same subsequence value, will be numbered consecutively
          # with the same number and in a subsequence: 7a, 7b, 7c etc.
          attribute :subsequence, :string

          # The number the presentation XML assigned to this figure, when it
          # carries one (figures added by an amendment).
          attribute :number, :string

          # The caption of the block.
          attribute :name, Metanorma::Document::Components::Inline::NameWithIdElement

          # The semantic category of the figure. This is to allow different classes of figure (e.g. _Plate_,
          # _Chart_, _Diagram_) to be auto-numbered and captioned differently.
          attribute :figure_class, :string

          attribute :anchor, :string
          attribute :semx_id, :string
          attribute :autonum, :string
          attribute :displayorder, :integer
          attribute :height, :string
          attribute :width, :string
          attribute :align, :string

          # The image file to be included in the figure as its main content.
          attribute :image, Metanorma::Document::Components::IdElements::Image

          # An SVG figure whose svg root sits directly under <figure>: the
          # collection svgmap processing unnests the <image> wrapper around
          # the svg (svg_unnest), so the presentation XML reaches the model
          # without an <image>. Same raw element representation as
          # Image#inline_svg.
          attribute :inline_svg, :string

          # The video file to be included in the figure as its main content.
          attribute :video, Metanorma::Document::Components::IdElements::Video

          # The audio file to be included in the figure as its main content.
          attribute :audio, Metanorma::Document::Components::IdElements::Audio

          # Figures embedded within the main figure.
          attribute :figure,
                    Metanorma::Document::Components::AncillaryBlocks::Subfigure, collection: true

          # Definition lists: the symbols used in the figure, or, in a
          # pseudocode figure, its inputs and outputs.
          attribute :dl, Metanorma::Document::Components::Lists::DefinitionList,
                    collection: true
          attribute :p, Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                    collection: true
          attribute :sourcecode,
                    Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
                    collection: true

          # The steps of a pseudocode figure.
          attribute :ol, Metanorma::Document::Components::Lists::OrderedList,
                    collection: true
          attribute :ul, Metanorma::Document::Components::Lists::UnorderedList,
                    collection: true

          # Pre-formatted text content within the figure (e.g., ASCII art).
          attribute :pre, Metanorma::Document::Components::AncillaryBlocks::LiteralBlock

          # Key definitions for figure
          attribute :key, KeyElement

          # Bibliographic source citations for the figure content
          # (metanorma-ietf#296 item 3); @source remains the attribute
          # spelling on the element itself.
          attribute :sources,
                    Metanorma::Document::Components::ReferenceElements::SourceElement,
                    collection: true

          # Optional footnotes specific to the figure.
          attribute :footnotes, Metanorma::Document::Components::Inline::FnElement,
                    collection: true

          # Notes attached to the figure.
          attribute :note, Metanorma::Document::Components::Blocks::NoteBlock,
                    collection: true

          # Presentation-specific elements
          attribute :fmt_name, Metanorma::Document::Components::Inline::FmtNameElement
          attribute :fmt_xref_label,
                    Metanorma::Document::Components::Inline::FmtXrefLabelElement, collection: true

          attribute :json_type, :string

          def json_type
            "figure"
          end

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "image", to: :image
            map "name", to: :name
          end

          attribute :fmt_figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FmtFigureElement",
                    collection: true

          xml do
            element "figure"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "semx-id", to: :semx_id
            map_attribute "autonum", to: :autonum
            map_attribute "displayorder", to: :displayorder
            map_attribute "height", to: :height
            map_attribute "width", to: :width, render_empty: true
            map_attribute "align", to: :align
            map_attribute "source", to: :source
            map_attribute "unnumbered", to: :unnumbered
            map_attribute "subsequence", to: :subsequence
            map_attribute "number", to: :number
            map_element "name", to: :name
            map_attribute "class", to: :figure_class
            map_element "image", to: :image
            map_element "svg", to: :inline_svg, raw: :element
            map_element "video", to: :video
            map_element "audio", to: :audio
            map_element "figure", to: :figure
            map_element "dl", to: :dl
            map_element "p", to: :p
            map_element "sourcecode", to: :sourcecode
            map_element "ol", to: :ol
            map_element "ul", to: :ul
            map_element "pre", to: :pre
            map_element "key", to: :key
            map_element "fn", to: :footnotes
            map_element "note", to: :note
            map_element "source", to: :sources
            map_element "fmt-figure", to: :fmt_figure
            map_element "fmt-name", to: :fmt_name
            map_element "fmt-xref-label", to: :fmt_xref_label
          end
        end
      end
    end
  end
end
