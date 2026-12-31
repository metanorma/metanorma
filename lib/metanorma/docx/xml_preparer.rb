# frozen_string_literal: true

require "moxml"

module Metanorma
  module Docx
    # Rewrites presentation XML before the model parse so that the model
    # keeps what the renderers draw (carried over unchanged from the
    # metanorma-iso DOCX adapter):
    #
    # - PreParsePruner drops nodes the renderers would print twice;
    # - each semantic <stem> / <fmt-stem> twin pair collapses to one copy;
    # - a semantic <xref> / <eref> / <origin> with a formatted twin loses
    #   its text;
    # - provision descriptions expose their blocks to the table cell;
    # - rich <tt> content moves into a <semx>, which models it;
    # - a number-only stem outside a formula becomes plain text, so a
    #   numeric table cell renders as a number, not a MathML tree.
    class XmlPreparer
      include ModelUtils

      NUMBER_MATH_WRAPPERS = %w[mstyle mrow].freeze
      # Text forms a stem may carry next to its MathML.
      NUMBER_STEM_COPIES = %w[asciimath latexmath].freeze
      MATHML_NS = "http://www.w3.org/1998/Math/MathML"
      STEMS_OUTSIDE_FORMULAS =
        ".//*[local-name()='stem' or local-name()='fmt-stem']" \
        "[not(ancestor::*[local-name()='formula'])]"

      REFERENCE_TWINS =
        ".//*[local-name()='semx']" \
        "[@element='xref' or @element='eref' or @element='origin']"

      CELL_DESCRIPTIONS =
        ".//*[local-name()='td' or local-name()='th']" \
        "/*[local-name()='semx' and @element='description']"
      DESCRIPTION_BLOCKS = %w[ol ul dl sourcecode].freeze

      TOC_LEVELS =
        "./*[local-name()='metanorma-extension']" \
        "/*[local-name()='presentation-metadata']" \
        "/*[local-name()='doc-toc-heading-levels']"

      # The document's doc-toc-heading-levels, or nil; set by #prepare_root,
      # which drops the metadata that holds it.
      attr_reader :toc_levels

      # The XML of +source+ (an XML string, a file path or an object
      # whose to_s is XML), prepared for the model parse.
      def prepare(source)
        document = parse(source)
        return source_xml(source) unless document&.root

        prepare_root(document.root)
        document.to_xml
      end

      # The Moxml document of +source+ (an XML string, a file path or an
      # object whose to_s is XML); nil when the input is malformed.
      def parse(source)
        parse_document(source_xml(source))
      end

      # The XML text of +source+: the file's content when +source+ names a
      # file, else its string form.
      def source_xml(source)
        return source.to_s unless source.is_a?(String)
        return File.read(source, encoding: "utf-8") if File.exist?(source)

        source
      end

      # Apply the transforms to +root+ (a document root element) in place
      # and return it. The root may be a document root or a subtree root
      # (a collection member), so one prepared DOM serves a whole
      # conversion without serialising and parsing between the stages.
      def prepare_root(root)
        @toc_levels = nil
        read_toc_levels(root)
        prune_and_wrap(root)
        root.xpath(STEMS_OUTSIDE_FORMULAS).each do |stem|
          flatten_number_stem(root, stem)
        end
        root
      end

      private

      # Malformed input is left unchanged for the model parse to reject.
      def parse_document(xml)
        Moxml.parse(xml)
      rescue Moxml::ParseError
        nil
      end

      def read_toc_levels(root)
        levels = root.at_xpath(TOC_LEVELS)&.text.to_i
        @toc_levels = levels if levels.positive?
      end

      def prune_and_wrap(root)
        PreParsePruner.prune(root)
        prune_stem_twins(root)
        prune_reference_twins(root)
        unwrap_cell_descriptions(root)
        wrap_rich_monospace(root)
      end

      # A description semx normally renders inline. Lists and code need
      # the cell's block handlers, with the inline runs between them kept
      # together in paragraphs.
      def unwrap_cell_descriptions(root)
        root.xpath(CELL_DESCRIPTIONS).each do |description|
          names = description.element_children.map(&:name)
          next unless DESCRIPTION_BLOCKS.intersect?(names)

          split_description(description)
        end
      end

      def split_description(description)
        blocks = Renderers::TableRenderer::CELL_BLOCK_ELEMENTS
        groups = description.children.chunk { |n| blocks.include?(n.name) }
        groups.each do |block, nodes|
          if block
            nodes.each { |node| description.add_previous_sibling(node) }
          else
            wrap_description_text(description, nodes)
          end
        end
        description.unlink
      end

      def wrap_description_text(description, nodes)
        return if nodes.all? { |node| node.text? && node.text.strip.empty? }

        paragraph = description.document.create_element("p")
        paragraph.namespace = description.namespace
        description.add_previous_sibling(paragraph)
        nodes.each { |node| paragraph.add_child(node) }
      end

      def flatten_number_stem(root, stem)
        container = number_stem_container(stem)
        number = container && number_stem_text(container)
        return unless number

        if container.name == "fmt-stem"
          container.content = number
        else
          container.children = asciimath_node(root, stem, number)
        end
      end

      # The stem renderer reads a semx's asciimath, not its text.
      def asciimath_node(root, stem, number)
        text = root.document.create_element("asciimath")
        text.namespace = stem.namespace
        text.text = number
        text
      end

      # TtElement models only text and semx, so bold, italic, links,
      # footnotes and stems inside <tt> would be dropped. A SemxElement
      # models them, so moving the content into one keeps it, and
      # MonospaceRenderer styles it as InlineCode.
      def wrap_rich_monospace(root)
        root.xpath(".//*[local-name()='tt'][*[not(local-name()='semx')]]")
          .each do |tt|
          semx = root.document.create_element("semx")
          semx.namespace = tt.namespace
          semx["element"] = "tt"
          semx.children = tt.children
          tt.children = semx
        end
      end

      # A cross-reference given its own text carries it twice: in the
      # semantic element and in the semx that points back to it. Both
      # would be drawn, so the semantic element is emptied; it stays in
      # place as the twin's source.
      def prune_reference_twins(root)
        root.xpath(REFERENCE_TWINS).each do |semx|
          next if semx.text.strip.empty?

          semantic_reference(semx)&.children&.remove
        end
      end

      # The <xref> / <eref> / <origin> the semx points back to: a child of the
      # semx's parent, or of an ancestor when the twin is wrapped (a
      # superscript citation).
      def semantic_reference(semx)
        semx.ancestors.each do |ancestor|
          break unless ancestor.element?

          found = ancestor.element_children.find do |child|
            child.name == semx["element"] && child["id"] == semx["source"]
          end
          return found if found
        end
        nil
      end

      # Collapses each semantic <stem> / <fmt-stem> twin pair (the
      # fmt-stem's semx source is the stem's id, both on one parent)
      # so the model parse reads the MathML once instead of twice.
      #
      # Most parents model <fmt-stem>, and the renderer already skips
      # the semantic twin there (fmt_twin_of_stem?), so the stem is
      # dropped. A <semx> parent (a table name, for example) does not
      # model <fmt-stem>: the parse discards the twin and the stem is
      # the only copy rendered, so there the stem is kept and takes the
      # fmt-stem's content, the formatted value, and the fmt-stem is
      # dropped.
      def prune_stem_twins(root)
        root.xpath(".//*[local-name()='fmt-stem']").each do |fmt|
          prune_stem_twin(fmt)
        end
      end

      def prune_stem_twin(fmt)
        parent = fmt.parent
        twin = fmt.at_xpath("./*[local-name()='semx']")
        stem = semantic_twin(parent, twin)
        return unless stem && prunable_in?(parent, twin)

        if parent.name == "semx"
          adopt_fmt_content(stem, fmt, twin)
        else
          stem.remove
        end
      end

      # The <stem> beside the fmt-stem that its semx points back to.
      def semantic_twin(parent, twin)
        return unless twin && parent&.element?

        parent.element_children.find do |child|
          child.name == "stem" && child["id"] == twin["source"]
        end
      end

      # A formula falls back to its semantic stem when the fmt-stem
      # carries no MathML (FormulaRenderer#extract_mathml): keep it then.
      def prunable_in?(parent, twin)
        parent.name != "formula" ||
          !twin.at_xpath(".//*[local-name()='math']").nil?
      end

      # The kept stem carries the presentation rendering (decimal
      # comma, digit grouping); its own MathML holds the raw number.
      def adopt_fmt_content(stem, fmt, twin)
        stem.children = twin.children
        fmt.remove
        sync_number_copies(stem)
      end

      # A number-only stem is rendered from its asciimath copy, which
      # still holds the raw number; make it match the formatted MathML.
      def sync_number_copies(stem)
        number = single_math_number(stem)
        return unless number

        stem.element_children.each do |child|
          child.content = number if NUMBER_STEM_COPIES.include?(child.name)
        end
      end

      # The number of the stem's only <math>, when that is all it holds.
      def single_math_number(stem)
        maths = stem.element_children.select { |child| child.name == "math" }
        return unless maths.one? && !loose_text?(stem)

        math_number_text(maths.first)
      end

      # fmt-stem wraps its MathML in a semx that points back to the
      # semantic stem; flatten inside the semx so that link survives.
      def number_stem_container(stem)
        return stem unless stem.name == "fmt-stem"

        children = stem.element_children
        return stem unless children.one? && children.first.name == "semx"
        return if loose_text?(stem)

        children.first
      end

      # One number-only <math>, plus optional asciimath/latexmath copies
      # that hold the same number (the text the renderer prefers).
      def number_stem_text(container)
        return if loose_text?(container)

        maths, copies = container.element_children
          .partition { |child| child.name == "math" }
        return unless maths.one? && text_copies?(copies)

        number = math_number_text(maths.first)
        number if copies_match?(copies, number)
      end

      def text_copies?(nodes)
        nodes.all? { |child| NUMBER_STEM_COPIES.include?(child.name) }
      end

      # Whether every text copy holds +number+ (false without a number).
      def copies_match?(copies, number)
        return false unless number

        copies.all? { |child| child.text.strip == number }
      end

      def math_number_text(math)
        node = math
        while node.name == "math" || NUMBER_MATH_WRAPPERS.include?(node.name)
          return unless node.element_children.one?
          return if styled_wrapper?(node) || loose_text?(node)

          node = node.element_children.first
        end
        mn_number(node)
      end

      def mn_number(node)
        return unless plain_mn?(node)

        value = node.text
        value if NUMBER_PATTERN.match?(value)
      end

      # A MathML <mn> holding one text node.
      def plain_mn?(node)
        node.name == "mn" && node.namespace&.href == MATHML_NS &&
          node.children.one? && node.children.first.text?
      end

      def loose_text?(node)
        node.children.any? { |child| child.text? && !child.text.strip.empty? }
      end

      # mathcolor, scriptlevel etc. change rendering; only displaystyle
      # is invisible to the text path.
      def styled_wrapper?(node)
        NUMBER_MATH_WRAPPERS.include?(node.name) &&
          node.attribute_nodes.any? { |attr| attr.name != "displaystyle" }
      end
    end
  end
end
