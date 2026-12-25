# frozen_string_literal: true

require "nokogiri"

module Metanorma
  module Ceradoc
    # Reproduces the whitespace text nodes of the legacy semantic XML in the
    # model's serialization. They are not the model's own formatting: the
    # Asciidoctor front end's converter joins content blocks with a
    # newline, adds its line breaks around selected element boundaries,
    # the fetched bibliography items keep the bibliography renderer's
    # indentation, and the legacy cleanup passes leave the text runs of
    # the elements they move. The presentation stage carries these text
    # nodes into its own tree, and the content-hash identifiers digest
    # them, so they are part of the output the Ceradoc front end must
    # produce.
    class SemanticLayout
      BLOCKS = %w[
        p ul ol dl table figure formula sourcecode quote example note
        admonition clause annex appendix terms definitions term
        requirement recommendation permission form source termnote
        termexample floating-title
      ].freeze

      DESIGNATIONS = %w[preferred admitted deprecates related].freeze

      def initialize(converter)
        @converter = converter
      end

      # The bibliography renderer (Relaton) indents the fetched entries it
      # renders; the legacy front end splices that rendering verbatim, so
      # the indentation is part of the tree before the front end's line
      # breaks are inserted. Only fetched entries were rendered that way;
      # the manual entries carry no schema version.
      def indent_bibliography(document)
        document.xpath("//bibliography//bibitem[@schema-version]").each do |item|
          indent_element(item, 0)
        end
        document
      end

      # The element boundaries after the front end's line breaks are
      # inserted: container block joins, the bibliography and preface
      # boundaries the legacy restructuring produced, the sections runs the
      # moved preface/annex/bibliography elements left behind, the term
      # presentation, and the document root's line breaks.
      def layout(document)
        root_layout(document.root)
        document.xpath("//*").each do |element|
          next if element.name == "metanorma" || in_skipped(element)

          block_join(element)
        end
        strip_container(document.xpath("//bibliography | //preface"))
        sections_layout(document)
        document.xpath("//term").each { |term| term_layout(term) }
        document
      end

      private

      def in_skipped(element)
        %w[term sections bibitem].include?(element.name) ||
          element.ancestors("term, bibitem").any?
      end

      # Relaton's serialization of a bibliographic item: element-only
      # content is laid out one child per line, indented two spaces per
      # level; text-bearing content stays inline.
      def indent_element(node, depth)
        children = node.element_children
        return if children.empty?
        return if node.children.any? { |c| c.text? && !c.content.strip.empty? }

        node.children.to_a.each(&:remove)
        children.each do |child|
          node.add_child(Nokogiri::XML::Text.new("\n#{'  ' * (depth + 1)}", node.document))
          node.add_child(child)
          indent_element(child, depth + 1)
        end
        node.add_child(Nokogiri::XML::Text.new("\n#{'  ' * depth}", node.document))
      end

      def root_layout(root)
        root.xpath("./text()").each(&:remove)
        set_leading(root, "\n")
        set_trailing(root, "\n")
        bibdata = root.element_children.find { |c| c.name == "bibdata" }
        following = bibdata && bibdata.next_element
        set_gap(bibdata, following, "\n") if bibdata && following
      end

      # Consecutive blocks in a container are joined with a newline, and
      # the front end's line break follows the closing tag of the earlier
      # block when that tag is one it breaks after.
      def block_join(element)
        previous_block = nil
        element.element_children.to_a.each do |child|
          next unless child.element?
          if BLOCKS.include?(child.name)
            set_gap(previous_block, child, block_gap(previous_block)) if previous_block
            previous_block = child
          else
            previous_block = nil
          end
        end
      end

      def block_gap(previous_block)
        "\n#{close_break?(previous_block) ? "\n" : ''}"
      end

      def close_break?(element)
        @converter.class::CLOSE_TAG.match?("</#{element.name}>")
      end

      def term_layout(term)
        children = term.element_children.to_a
        designations = children.take_while { |c| DESIGNATIONS.include?(c.name) }
        return if designations.empty? || designations.first.name != "preferred"

        designations.each_cons(2) { |a, b| set_gap(a, b, "") }
        rest = children[designations.size..] || []
        run = "\n" * (1 + (3 * (designations.size - 1)))
        if rest.empty?
          set_trailing(term, run)
        else
          set_gap(designations.last, rest.first, run)
          layout_term_definition(term, rest)
        end
      end

      # The definition the legacy cleanup wraps around the definition
      # paragraphs, and the source that cleanup moves to the end of the term.
      def layout_term_definition(term, rest)
        definition = rest.find { |c| c.name == "definition" }
        source = rest.find { |c| c.name == "source" }
        return unless definition

        strip_container([definition])
        definition.element_children.each { |c| strip_container([c]) }
        paragraphs = definition.xpath(".//p").size
        after_definition = rest[rest.index(definition) + 1]
        if source
          set_gap(definition, after_definition, ("\n" * ((2 * paragraphs) + 1)) + " ") if after_definition
          set_trailing(term, "")
        else
          set_trailing(term, ("\n" * paragraphs) + " ")
        end
      end

      # The moved preface/annex/bibliography elements of the legacy
      # restructuring leave the whitespace runs of the draft sections
      # behind: the draft joins its blocks with a newline, and the front
      # end breaks after the closing tag of each block it breaks after.
      def sections_layout(document)
        sections = document.at("//sections") or return
        retained = sections.element_children.to_a
        runs = {}
        pending = +""
        draft_section_blocks(document, retained).each_with_index do |element, index|
          pending << "\n" if index.positive?
          if retained.include?(element)
            runs[element] = pending.dup
            pending = +""
          end
          pending << "\n" if close_break?(element)
        end
        apply_section_runs(sections, retained, runs, pending)
      end

      def apply_section_runs(sections, retained, runs, trailing)
        sections.xpath("./text()").each(&:remove)
        retained.each do |element|
          text = runs[element].to_s
          next if text.empty?

          element.add_previous_sibling(
            Nokogiri::XML::Text.new(text, sections.document),
          )
        end
        return if trailing.empty?

        sections.add_child(
          Nokogiri::XML::Text.new(trailing, sections.document),
        )
      end

      # The blocks of the draft documents sections, in draft order: the
      # preface items, the retained sections children with the normative
      # references after the first of them, the annexes, and the
      # bibliography references.
      def draft_section_blocks(document, retained)
        preface = Array(document.at("//preface")&.element_children)
        bibliography = Array(document.at("//bibliography")&.element_children)
        normative, general = bibliography.partition do |r|
          r["normative"] == "true"
        end
        annexes = document.root.element_children.select { |c| c.name == "annex" }
        blocks = preface + retained
        unless normative.empty?
          at = retained.empty? ? preface.size : preface.size + 1
          blocks.insert(at, *normative)
        end
        blocks + annexes + general
      end

      def strip_container(elements)
        elements.each do |element|
          element.xpath("./text()").each do |text|
            text.remove if text.content.strip.empty?
          end
        end
      end

      def set_gap(left, right, text)
        between = []
        node = left.next_sibling
        while node && node != right
          between << node
          node = node.next_sibling
        end
        between.each { |n| n.remove if n.text? }
        right.add_previous_sibling(Nokogiri::XML::Text.new(text, left.document)) unless text.empty?
      end

      def set_leading(element, text)
        first = element.children.first
        if first&.text? && first.content.strip.empty?
          first.content = text
        else
          element.children.first&.add_previous_sibling(
            Nokogiri::XML::Text.new(text, element.document),
          )
        end
      end

      def set_trailing(element, text)
        last = element.children.last
        if last&.text? && last.content.strip.empty?
          if text.empty?
            last.remove
          else
            last.content = text
          end
        elsif !text.empty?
          element.add_child(Nokogiri::XML::Text.new(text, element.document))
        end
      end
    end
  end
end
