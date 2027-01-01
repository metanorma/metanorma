require "singleton"
require_relative "xref_util"

module Metanorma
  module Presentation
  module XrefGen
    module Anchor
      class SeenAnchor
        def initialize(xmldoc)
          @seen = {}
          # ignore all metanorma-extension ids
          xmldoc.xpath("//xmlns:metanorma-extension//*[@id]").each do |x|
            add(x["id"])
          end
        end

        def seen(elem)
          @seen.has_key?(elem)
        end

        def add(elem)
          @seen[elem] = true
        end
      end

      def initialize
        @anchors = {}
      end

      def get_anchors
        @anchors
      end

      def anchor_struct_label(lbl, node, elem)
        case elem
        when @labels["appendix"]
          s = "<semx element='autonum' source='#{node['id'] || node[:id]}'>" \
            "#{lbl}</semx>"
          "<span class='fmt-element-name'>#{elem}</span> #{s}"
        else
          anchor_struct_value(lbl, elem)
        end
      end

      def anchor_struct_xref(lbl, node, elem)
        unless lbl.blank?
          lbl = semx(node, lbl)
          s = " #{anchor_struct_value(lbl, elem)}"
        end
        "<span class='fmt-element-name'>#{elem}</span>#{s}".chomp(" ")
      end

      def anchor_struct_value(lbl, elem)
        case elem
          # TODO hardcoded ( ) ?
        when @labels["formula"], @labels["inequality"] then <<~SPAN.strip
          #{delim_wrap('(')}#{lbl}#{delim_wrap(')')}
        SPAN
        else
          lbl.to_s
        end
      end

      # def anchor_struct(lbl, container, elem, type, unnumb = false)
      def anchor_struct(lbl, node, elem_name, type, opt = {})
        ret = { type: type, elem: elem_name, label: nil }
        opt[:unnumb] != "true" and
          ret[:label] = anchor_struct_label(lbl, node, elem_name)
        ret[:xref] =
          anchor_struct_xref(opt[:unnumb] == "true" ? "(??)" : lbl, node,
                             elem_name)
        ret[:container] = @klass.get_clause_id(node) if opt[:container]
        ret[:value] = stripsemx(lbl)
        t = asset_title(node) and ret[:title] = t
        ret
      end

      # Caption of a numbered asset (its <name>, or a modspec requirement's
      # <title>), semx-wrapped, so that xrefstyle=full can render
      # "Table 3, caption" the way clauses render "Clause 6, Title". Returns nil
      # when the asset has no caption, so anchor_xref_full falls back to short.
      #
      # Footnote references are dropped from the captured caption: this
      # capture is taken while parsing the anchors, before the footnote
      # numbering passes have inserted fmt-fn-label into any copy of the
      # caption. Embedding it into xrefstyle=full cross-reference text
      # would inject footnote references that no fmt-fn-label numbering
      # pass ever reaches, which the HTML/DOC renderers cannot resolve
      # (and would duplicate the caption's own footnote marker in
      # unrelated text).
      def asset_title(node)
        n = asset_caption_node(node) or return nil
        # Serialize the caption in a throwaway fragment rather than a copy
        # in the document: creating the copy's nodes advances the
        # document's mutation clock, and the native XPath engine rebuilds
        # its element index on the next descendant query (once per asset
        # and again for every nested note lookup).
        fragment = Moxml::DocumentFragment.parse(n.children.to_xml)
        fragment.xpath(".//fn | .//fmt-fn-label").each(&:remove)
        semx(node, fragment.children.to_xml, n.name)
      end

      # The asset's own caption child: its <name>, else its <title>. Asked
      # once per anchor on every xref pass, so the children are scanned
      # directly rather than through two child queries.
      def asset_caption_node(node)
        title = nil
        node.elements.each do |c|
          return c if c.name == "name"
          title ||= c if c.name == "title"
        end
        title
      end

      include ::Metanorma::Presentation::XrefGen::Util
    end
  end
end
end
