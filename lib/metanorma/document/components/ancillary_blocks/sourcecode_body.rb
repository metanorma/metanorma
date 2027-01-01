# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module AncillaryBlocks
        # The <body> of a <sourcecode>: the listing's text runs, mixed with
        # the inline elements a listing can hold — callouts, footnotes,
        # semx/xref/fmt-xref cross-references (hyperlinked schemas),
        # bookmarks, highlight spans. Read it with `each_mixed_content`.
        class SourcecodeBody < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          xml do
            # Type-only (embedded) model: SourcecodeBlock carries the
            # <body> tag through its own `map_element "body"` mapping.
            mixed_content
            map_content to: :text
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
              .apply_inline_mappings(self)
          end

          # A comment node of the listing, as each_body_node yields it.
          Comment = Struct.new(:text)

          # lutaml-model (0.12.14) keeps a CDATA section of the body in
          # element_order but leaves its text out of the `text` runs. On
          # to_xml the runs are matched to element_order's text and CDATA
          # entries by position, so the CDATA text was written as "" (or
          # shifted). This puts the CDATA text into the runs, in order,
          # the first time they are read, so the listing text survives;
          # to_xml writes it as escaped text, not as a CDATA section.
          module CdataRuns
            def text
              runs = super
              return runs if @cdata_runs_merged || element_order.nil?

              @cdata_runs_merged = true
              return runs unless element_order.any?(&:cdata?)

              self.text = element_order
                .select { |el| el.text? || el.cdata? }
                .map { |el| el.text_content.to_s }
            end
          end
          prepend CdataRuns

          # The listing text, XML-escaped, under the name the raw capture
          # had: released callers unescape `body.content`.
          def content
            Metanorma::Utils.escape_html(decoded_content)
          end

          # The listing as plain text, built from the text runs. Callouts
          # show as their literal `<1>` marker, as the legacy isodoc output
          # does. Any other element (semx, xref, a highlight span) is
          # presentation: its text is kept. XML comments in the listing stay
          # literal ("<!-- ... -->"). A footnote's text stays where it was
          # written, so a consumer that only reads this text loses nothing;
          # one that writes footnotes itself passes footnotes: false.
          def decoded_content(footnotes: true)
            return Array(text).join unless element_order

            listing_nodes.map do |node|
              if node.is_a?(Comment)
                "<!--#{node.text}-->"
              else
                self.class.listing_part(node, footnotes: footnotes)
              end
            end.join
          end

          # The body's nodes to print, in order, each reference once.
          def listing_nodes
            self.class.without_rendered_sources(each_body_node.to_a)
          end

          # Every footnote in the listing, in the order written: those
          # directly in the body and those nested in a presentation
          # element (a semx, span or xref).
          def footnotes
            found = []
            each_body_node { |node| self.class.collect_footnotes(node, found) }
            found
          end

          # [parent element, child element] names for every element of the
          # listing, at any depth, that no model reads: its text is not in
          # the listing, so renderers warn about it.
          def unread_elements
            self.class.collect_unread(self, "body", [])
          end

          def self.collect_unread(node, name, found)
            return found unless node.is_a?(Lutaml::Model::Serializable)

            mapped = node.class.mappings_for(:xml).mapping_elements_hash
              .values.flatten.map { |rule| rule.name.to_s }
            Array(node.element_order).each do |el|
              next unless el.element?
              next if mapped.include?(el.name.to_s)

              found << [name, el.name.to_s]
            end
            node.each_mixed_content do |child|
              collect_unread(child, child.class.name.to_s.split("::").last, found)
            end
            found
          end

          def self.collect_footnotes(node, found)
            case node
            when Metanorma::Document::Components::Inline::FnElement
              found << node
            when Lutaml::Model::Serializable
              node.each_mixed_content { |child| collect_footnotes(child, found) }
            end
          end

          # A footnote's blocks as plain text. The footnote model exposes no
          # element_order, so the text extractor cannot walk it directly.
          def self.footnote_text(footnote)
            footnote.blocks.map do |_, block|
              Metanorma::Document::PlainText::EXTRACTOR.extract_plain_text(block)
            end.join(" ")
          end

          # Presentation XML keeps a reference beside its rendered copy
          # (<xref id="a"/><semx source="a">...</semx>). Only the rendered
          # copy is listing text; a footnote is never dropped here.
          def self.without_rendered_sources(nodes)
            rendered = nodes.filter_map do |node|
              case node
              when Metanorma::Document::Components::Inline::SemxElement
                node.source unless listing_text(node).empty?
              end
            end
            return nodes if rendered.empty?

            nodes.reject { |node| rendered_source?(node, rendered) }
          end

          def self.rendered_source?(node, rendered)
            case node
            when String, Comment,
                 Metanorma::Document::Components::Inline::FnElement,
                 Metanorma::Document::Components::Inline::SemxElement
              false
            else
              node.respond_to?(:id) && !node.id.nil? &&
                rendered.include?(node.id)
            end
          end

          def self.listing_text(node, footnotes: true)
            without_rendered_sources(node.each_mixed_content.to_a).map do |child|
              listing_part(child, footnotes: footnotes)
            end.join
          end

          def self.listing_part(child, footnotes: true)
            case child
            when String then child
            when Metanorma::Document::Components::ReferenceElements::Callout
              "<#{Array(child.text).join}>"
            when Metanorma::Document::Components::Inline::FnElement
              footnotes ? footnote_text(child) : ""
            when Lutaml::Model::Serializable
              element_text(child, footnotes: footnotes)
            else child.to_s
            end
          end

          # A presentation element's text: its mixed runs (semx, spans),
          # or, for an element without them (xref, concept), the plain
          # text the model-walking extractor gives.
          def self.element_text(child, footnotes: true)
            text = listing_text(child, footnotes: footnotes)
            return text unless text.empty?

            Metanorma::Document::PlainText::EXTRACTOR
              .extract_plain_text(child, strip: false).to_s
          end

          # The one exception to the CLAUDE.md rule "use each_mixed_content
          # for mixed content": each_mixed_content in lutaml-model
          # (lib/lutaml/xml/serialization/instance_methods.rb:167-175 in
          # 0.8.175) yields only text and element nodes, so it drops the
          # listing's XML comments, although element_order keeps them and
          # to_xml writes them back. This walk reads element_order once, in
          # order, and yields text, the mapped elements (taken from the
          # typed collections as each_mixed_content does) and comments, so
          # nothing between the elements is lost. It goes away, in favour of
          # each_mixed_content, once lutaml-model yields comment nodes
          # (upstream issue: "each_mixed_content should yield comment nodes
          # (they are already in element_order and to_xml writes them back)").
          # The HTML code renderer walks the body with it too, so comments
          # stay in the rendered listing.
          def each_body_node
            return enum_for(:each_body_node) unless block_given?

            return unless element_order

            attr_for = body_element_attributes
            taken = ::Hash.new(0)
            element_order.each do |el|
              if el.text? || el.cdata?
                text = el.text_content
                yield text unless text.nil? || text.empty?
              elsif el.comment?
                yield Comment.new(el.text_content.to_s)
              elsif el.element? && (name = attr_for[el.name.to_s])
                item = Array(public_send(name))[taken[name]]
                taken[name] += 1
                yield item unless item.nil?
              end
            end
          end

          private

          def body_element_attributes
            self.class.mappings_for(:xml).mapping_elements_hash
              .values.flatten.to_h { |rule| [rule.name.to_s, rule.to] }
          end
        end
      end
    end
  end
end
