# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders an Annex section: forces a page break before, sets the
      # annex zone flag (so descendants know they're inside an annex),
      # and uses the dedicated Annex paragraph style for the title.
      class AnnexRenderer < SectionRenderer
        # Standoc parses an annex's subclauses as AnnexSection too. Only
        # the annex itself starts a page; a subclause nests one level
        # deeper, as a body clause does.
        def around_section(_section, doc, &)
          doc.page_break unless @context.in_annex
          @context.section_depth += 1
          @context.with_annex(&)
        ensure
          @context.section_depth -= 1
        end

        # The annex heading for the annex, then annex_heading2, 3...
        # by depth for its subclauses.
        def title_style_for(_section)
          depth = @context.section_depth
          return @resolver.paragraph_style(:annex) if depth <= 1

          @resolver.heading_style([depth, 6].min)
        end

        private

        # A variant-only annex still needs one real heading for Word's
        # ANNEX style selector. A second hidden paragraph leaves a
        # visible paragraph mark and can duplicate the title on refresh.
        def section_title(section)
          title = super
          return title if title && !heading_body_empty?(title)

          Array(section.variant_title).find do |variant|
            variant.type == "toc"
          end || title
        end
      end
    end
  end
end
