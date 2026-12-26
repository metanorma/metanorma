# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders a BibliographicItem as a single bibliography-entry
      # paragraph (BiblioEntry for informative, RefNorm for normative),
      # followed by one BiblioDescription paragraph per <note> child.
      #
      # The bookmark anchor (when present) lets hyperlinks scroll to
      # the entry; the entry content is the biblio tag (auto-numbered
      # citation) followed by the formatted reference text.
      #
      # <abstract> children of the bibitem are metadata about the cited
      # document and are NOT rendered as visible content — including
      # them produced stray abstract paragraphs after each entry.
      class BibliographyRenderer
        include Base
        include ModelUtils

        def render(bibitem, doc)
          render_entry(bibitem, doc)
          render_notes(bibitem, doc)
        end

        private

        def render_entry(bibitem, doc)
          para = build_unstyled_paragraph
          para.style = bib_item_style
          with_bibitem_bookmark(bibitem, para) do
            render_bib_entry_content(bibitem, para)
          end
          doc << para
        end

        # Bibitem <note> children (e.g. availability remarks) render as
        # BiblioDescription paragraphs directly after the entry.
        #
        # Unpublished-Status notes are NOT body content: the presentation
        # layer (IsoDoc::PresentationXMLConvert#date_note_process) already
        # lifts them into an <fn> attached to the biblio-tag, which the
        # inline renderer turns into a real footnote reference. Rendering
        # them again here duplicated the footnote body as a plain body
        # paragraph (metanorma-pdfa#120). The PDF path's XSL applies the
        # same exclusion (note[not(@type='Unpublished-Status')]).
        def render_notes(bibitem, doc)
          return unless bibitem.class.attributes.key?(:note)

          Array(bibitem.note).each do |note|
            next if footnote_carrier_note?(note)

            para = build_unstyled_paragraph
            para.style = @resolver.paragraph_style(:biblio_description)
            @inline_renderer.render(note, para)
            doc << para
          end
        end

        def footnote_carrier_note?(note)
          type = attribute_value(note, :type)
          return false unless type

          # note/@type may carry a comma-separated type list.
          type.to_s.split(",").map(&:strip).include?("Unpublished-Status")
        end

        def bib_item_style
          key = @context.in_normative ? :normref : :biblio_entry
          @resolver.paragraph_style(key)
        end

        def with_bibitem_bookmark(bibitem, para)
          name = @context.claim_bookmark_name(bibitem_bookmark_name(bibitem))
          return yield unless name

          bm_id = @context.next_bookmark_id.to_s
          para << Uniword::Wordprocessingml::BookmarkStart.new(id: bm_id,
                                                               name: name)
          yield
          para << Uniword::Wordprocessingml::BookmarkEnd.new(id: bm_id)
        end

        def bibitem_bookmark_name(bibitem)
          anchor = attribute_value(bibitem, :anchor)
          return anchor if anchor

          id = attribute_value(bibitem, :id)
          id if id
        end

        def render_bib_entry_content(bibitem, para)
          tag = attribute_value(bibitem, :biblio_tag)
          if tag
            @inline_renderer.render(tag, para)
          else
            text = collect_text(bibitem)
            para << text if text && !text.empty?
          end
          render_formatted_ref(bibitem, para)
        end

        def render_formatted_ref(bibitem, para)
          ref = attribute_value(bibitem, :formatted_ref)
          return unless ref

          @inline_renderer.render(ref, para)
        end
      end
    end
  end
end
