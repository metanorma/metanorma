# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Transformer
        # Converts MN <note> / <example> blocks (outside term entries)
        # to STS <non-normative-note> / <non-normative-example>.
        # Guidelines 5.6: the designation (NOTE / EXAMPLE, with any
        # number) is captured in <label>. Term entries use "Note N to
        # entry:" via TermTransformer.
        class NoteTransformer < Base
          # List-carrying attributes across the block classes served by
          # this transformer, in grammar order. Read through the typed
          # registry guard (extract_lists) — not every class declares
          # every slot.
          LIST_ATTRS = %i[ul ol list].freeze

          def transform(source_note)
            paragraphs = extract_paragraphs(source_note)
            lists = extract_lists(source_note)
            preformats = extract_preformats(source_note)
            return nil if paragraphs.empty? && lists.empty? && preformats.empty?

            if example?(source_note)
              label = designation_label(source_note, "EXAMPLE")
              ModelBuilder.non_normative_example(id: example_target_id(source_note),
                                                 paragraph: paragraphs, list: lists,
                                                 preformat: preformats, label: label)
            elsif source_note.is_a?(admonition_block_class)
              ModelBuilder.non_normative_note(paragraph: paragraphs, list: lists,
                                              label: admonition_label(source_note))
            else
              ModelBuilder.non_normative_note(paragraph: paragraphs, list: lists,
                                              label: designation_label(source_note, "NOTE"))
            end
          end

          # Guidelines 5.6: the designation text (NOTE / EXAMPLE, with
          # any number) is captured in <label>. Prefer the presentation
          # fmt-name caption label; synthesize from the kind + autonum
          # when the source carries none. The number can live only in
          # the rendered caption ("EXAMPLE <autonum>1</autonum>") —
          # recover it there when the element carries no @autonum.
          # Only blocks that declare @autonum answer it (QuoteBlock /
          # AdmonitionBlock have no autonum slot — the guarded read
          # keeps unknown block shapes from crashing the dispatch).
          def designation_label(source, kind)
            number = attribute_string(source, :autonum)
            number = caption_number(source) if number.empty?
            number.empty? ? kind : "#{kind} #{number}"
          end

          def caption_number(source)
            return "" unless source.class.attributes.key?(:fmt_name) && source.fmt_name

            text = RenderedTextExtractor.text_of(source.fmt_name).to_s.strip
            # Anchored-prefix match on the reversed string stays linear —
            # an end-anchored \d+\z scan backtracks quadratically.
            text.reverse[/\A\d+/]&.reverse || ""
          end

          # MN renders body examples as "<span class='example-label'>
          # EXAMPLE N</span>" — "Example" plus the autonum, even when

          # SourcecodeBlock stores its listing in a typed <body> (the bare
          # `content` attribute is nil for parsed documents);
          # SourcecodeBody#decoded_content gives its plain text.
          def transform_preformat(source_code)
            text = preformat_text(source_code)
            return nil if text.nil? || text.empty?

            # The block keeps its id: a cross-reference to a sourcecode
            # block (a listing, a figure placeholder) must resolve.
            id = attribute_string(source_code, :id)
            attrs = { id: id.empty? ? nil : id, content: [text] }
            footnotes = listing_footnotes(source_code)
            attrs[:fn] = footnotes unless footnotes.empty?
            ::Sts::NisoSts::Preformat.new(attrs)
          end

          # A footnote in a listing is not listing text (decoded_content
          # leaves it out); it is written as an <fn> of the <preformat>,
          # after the listing text, so its text is not lost. Footnotes
          # nested in a semx, span or xref of the listing count too.
          def listing_footnotes(source_code)
            body = source_code.body if source_code.is_a?(sourcecode_block_class)
            return [] unless body

            body.footnotes.filter_map { |fn| build_listing_fn(fn) }
          end

          # An STS <fn> holds only paragraphs, so every block of the
          # footnote (paragraph, list, table, formula ...) is written, in
          # the order written, as a <p> of its text; a list gives one <p>
          # per item.
          def build_listing_fn(fn_element)
            paragraphs = fn_element.blocks.flat_map do |name, block|
              listing_fn_texts(name, block)
            end
            paragraphs = paragraphs.reject(&:empty?).map do |text|
              ::Sts::NisoSts::Paragraph.new(text: [text])
            end
            return nil if paragraphs.empty?

            attrs = { id: fn_element.id, paragraph: paragraphs }
            label = fn_element.reference.to_s
            attrs[:label] = ::Sts::NisoSts::Label.new(content: [label]) unless label.empty?
            ::Sts::NisoSts::Fn.new(attrs)
          end

          def listing_fn_texts(name, block)
            items = %w[ul ol].include?(name) ? Array(block.listitem) : [block]
            items.map { |item| listing_fn_text(item) }
          end

          # RenderedTextExtractor reads paragraph-like blocks; a table (and
          # other blocks it gives no text for) falls back to the
          # model-walking plain-text extractor.
          def listing_fn_text(block)
            text = RenderedTextExtractor.text_of(block).to_s.strip
            return text unless text.empty?

            Metanorma::Document::PlainText::EXTRACTOR.extract_plain_text(block).to_s.strip
          end

          # Whether #transform writes a block for this note or example:
          # it needs a paragraph, a list or (for an example) a listing.
          def emits?(source_note)
            attrs = LIST_ATTRS.dup
            case source_note
            when note_block_class
              return true if Array(source_note.content).grep(paragraph_block_class).any?
            when example_block_class
              attrs.push(:paragraphs, :sourcecode)
            end
            attrs.any? do |attr|
              source_note.class.attributes.key?(attr) &&
                !Array(source_note.public_send(attr)).empty?
            end
          end

          private

          # Guarded attribute read: only classes that declare the
          # attribute answer it, so blocks lacking a slot (e.g. an
          # autonum on QuoteBlock) yield "" instead of raising.
          def attribute_string(source, attr)
            return "" unless source.class.attributes.key?(attr)

            source.public_send(attr).to_s.strip
          end

          # mnconvert renders an admonition's designation as the block's
          # type, upcased (<admonition type="editorial"> yields
          # <label>EDITORIAL</label>); an untyped admonition carries no
          # designation at all.
          def admonition_label(source)
            type = attribute_string(source, :type)
            type.empty? ? nil : type.upcase
          end

          def example?(source_note)
            source_note.is_a?(example_block_class)
          end

          # Xref targets address examples by their semantic anchor
          # (e.g. <<example-a-1>> → <xref target="example-a-1"/>). The
          # example emits its generated id, and the anchor registers
          # onto it, so the IDREF resolves (XSD 1.0 C.4 integrity —
          # leptris enforces it, libxml2 does not). Examples without a
          # source id carry none.
          def example_target_id(source_note)
            id = attribute_string(source_note, :id)
            return nil if id.empty?

            id_generator.register_anchor(source_note, id)
          end

          def extract_paragraphs(source_note)
            case source_note
            when note_block_class
              Array(source_note.content)
                .grep(paragraph_block_class)
                .map { |p| paragraph_transformer.transform(p) }
            when example_block_class, admonition_block_class, quote_block_class
              Array(source_note.paragraphs).map { |p| paragraph_transformer.transform(p) }
            else
              []
            end
          end

          # The note/example/admonition body lives on typed attributes
          # (content / paragraphs hold the paragraphs; ul / ol / list the
          # block lists; sourcecode the literal blocks) — walking mixed
          # content yields nothing and emits an empty shell. Each
          # attribute is read only where the class declares it (the
          # AdmonitionBlock carries no list slots; the ExampleBlock's
          # grammar spells unordered lists both <list> and <ul>) — the
          # guarded read keeps unknown block shapes from crashing the
          # dispatch: blocks without the expected structure render what
          # they have and skip the rest. The dl/quote/table/figure/
          # requirement carriers have no counterpart on the NisoSts
          # note/example models and are skipped.
          def extract_lists(source_note)
            LIST_ATTRS.flat_map do |attr|
              next [] unless source_note.class.attributes.key?(attr)

              Array(source_note.public_send(attr)).map { |l| list_transformer.transform(l) }
            end
          end

          # Only ExampleBlock carries sourcecode children (NoteBlock has
          # none — the typed interface, not a probe).
          def extract_preformats(source_note)
            return [] unless source_note.is_a?(example_block_class)

            Array(source_note.sourcecode).filter_map { |sc| transform_preformat(sc) }
          end

          def preformat_text(source_code)
            return unless source_code.is_a?(sourcecode_block_class)

            text = source_code.body&.decoded_content(footnotes: false)
            return text unless text.nil? || text.empty?

            decoded_sourcecode_text(source_code)
          end

          # A SourcecodeBlock without a <body> keeps its literal on the
          # plain +content+ attribute (map_content).
          def decoded_sourcecode_text(source_code)
            raw = source_code.content
            return nil if raw.nil?

            text = Metanorma::Utils.unescape_html(Array(raw).join)
            text.empty? ? nil : text
          end

          def note_block_class
            Metanorma::Document::Components::Blocks::NoteBlock
          end

          def example_block_class
            Metanorma::Document::Components::AncillaryBlocks::ExampleBlock
          end

          def admonition_block_class
            Metanorma::Document::Components::MultiParagraph::AdmonitionBlock
          end

          def quote_block_class
            Metanorma::Document::Components::MultiParagraph::QuoteBlock
          end

          def sourcecode_block_class
            Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
          end

          def paragraph_block_class
            Metanorma::Document::Components::Paragraphs::ParagraphBlock
          end
        end
      end
    end
  end
end
