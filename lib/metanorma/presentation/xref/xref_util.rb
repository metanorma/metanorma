module Enumerable
  def noblank
    reject do |n|
      (n["id"].nil? || n["id"].empty?)
    end
  end
end

class Object
  def blank?
    nil? || empty?
  end
end

module Metanorma
  module Presentation
  module XrefGen
    module Util
      def blank?(text)
        text.nil? || text.empty?
      end

      def noblank(xpath)
        xpath.reject { |n| blank?(n["id"]) }
      end

      def hiersep
        "."
      end

      def hierfigsep
        "-"
      end

      def hierreqtsep
        "-"
      end

      def hier_separator(markup: false)
        h = hiersep
        h.blank? || !markup or h = delim_wrap(h)
        h
      end

      def subfigure_separator(markup: false)
        h = hierfigsep
        h.blank? || !markup or h = delim_wrap(h)
        h
      end

      def subreqt_separator(markup: false)
        h = hierreqtsep
        h.blank? || !markup or h = delim_wrap(h)
        h
      end

      def subfigure_delim
        ""
      end

      def nodeSet(clauses)
        case clauses
        when Moxml::Node
          [clauses]
        when Moxml::NodeSet
          clauses
        end
      end

      SECTIONS_XPATH =
        "//foreword | //introduction | //acknowledgements | " \
        "//executivesummary | //preface/abstract | " \
        "//preface/terms | //preface/definitions | //preface/references | " \
        "//preface/clause | //sections/terms | //annex | " \
        "//sections/clause | //sections/definitions | " \
        "//bibliography/references | //bibliography/clause".freeze

      def sections_xpath
        SECTIONS_XPATH
      end

      def child_asset_path(asset)
        "./*[not(self::xmlns:clause) and not(self::xmlns:appendix) and " \
        "not(self::xmlns:terms) and not(self::xmlns:definitions)]//xmlns:X | " \
        "./xmlns:X".gsub("X", asset)
      end

      CHILD_SECTIONS = "./clause | ./appendix | ./terms | ./definitions | " \
                 "./references".freeze
      CHILD_SECTION_NAMES = %w[clause appendix terms definitions references].freeze
      SUB_CLAUSE_NAMES = %w[clause references term terms definitions].freeze

      def child_sections
        CHILD_SECTIONS
      end

      def ancestor_element(node, name)
        current = node.parent
        while current.is_a?(Moxml::Element)
          return current if current.name == name

          current = current.parent
        end
        nil
      end

      # Direct child element selection for the child-axis section queries:
      # a child XPath pays the XPath dispatch on every clause walked, and
      # the section naming runs over the document's full clause tree.
      def child_section_elements(section)
        section.elements.select { |c| CHILD_SECTION_NAMES.include?(c.name) }
      end

      def subclause_elements(clause)
        clause.elements.select { |c| SUB_CLAUSE_NAMES.include?(c.name) }
      end

      CONTENT_SECTION_NAMES = %w[clause appendix terms definitions].freeze
      LIST_SECTION_NAMES = %w[clause appendix].freeze

      # Elements named +name+ inside a section's own content: direct
      # children, plus descendants of direct children that are not nested
      # section containers (the child_asset_path XPath as a tree walk).
      # A +skip+ proc prunes subtrees whose elements cannot contribute.
      def content_elements(section, name, skip: nil)
        out = []
        stack = []
        section.elements.each do |c|
          out << c if c.name == name
          next if CONTENT_SECTION_NAMES.include?(c.name)
          next if skip&.call(c)

          collect_descendants_named(c, name, out, skip, stack)
        end
        out
      end

      def collect_descendants_named(node, name, out, skip, stack = nil)
        stack ||= []
        stack.clear
        children = node.elements
        i = children.size
        while i.positive?
          i -= 1
          stack << children[i]
        end
        until stack.empty?
          c = stack.pop
          out << c if c.name == name
          next if skip&.call(c)

          children = c.elements
          i = children.size
          while i.positive?
            i -= 1
            stack << children[i]
          end
        end
      end

      # Top-level +name+ assets of a section: descendants not nested in a
      # section container or in another asset of the same kind (the
      # list/deflist anchor XPath as a tree walk).
      def top_level_content_elements(section, name)
        out = []
        stack = []
        children = section.elements
        i = children.size
        while i.positive?
          i -= 1
          stack << children[i]
        end
        until stack.empty?
          node = stack.pop
          next if LIST_SECTION_NAMES.include?(node.name)

          if node.name == name
            out << node
            next
          end
          children = node.elements
          i = children.size
          while i.positive?
            i -= 1
            stack << children[i]
          end
        end
        out
      end

      def collect_top_level_asset(node, name, out)
        return if LIST_SECTION_NAMES.include?(node.name)

        if node.name == name
          out << node
          return
        end
        node.elements.each { |c| collect_top_level_asset(c, name, out) }
      end

      # Visit +sections+ and their child sections in document order without
      # growing the Ruby call stack: deeply nested documents (the ISO 10303
      # schema corpora) otherwise overflow the recursive anchor passes.
      # Every asset pass of one parse walks the same node set, so the
      # traversal is built once per node set and reused.
      def each_section(sections, &)
        flattened_sections(sections).each(&)
      end

      # +sections+ and their child sections, flattened in document order.
      # Memoised against the node set it was built from: a node set is minted
      # per parse, so each parse walks afresh. Xref#parse drops the memo once
      # the pass is over, to leave no document pinned.
      def flattened_sections(sections)
        return @flattened_sections if @flattened_sections_from.equal?(sections)

        @flattened_sections_from = sections
        @flattened_sections = section_flattening(sections)
      end

      def section_flattening(sections)
        flattened = []
        stack = Array(sections).reverse
        until stack.empty?
          section = stack.pop
          flattened << section
          stack.concat(child_section_elements(section).reverse)
        end
        flattened
      end

      def drop_flattened_sections
        @flattened_sections_from = @flattened_sections = nil
      end

      SUBCLAUSES =
        "./clause | ./references | ./term  | ./terms | ./definitions".freeze

      def subclauses
        SUBCLAUSES
      end

      FIRST_LVL_REQ_RULE = <<~XPATH.freeze
        [not(ancestor::permission or ancestor::requirement or ancestor::recommendation)]
      XPATH

      FIRST_LVL_REQ = <<~XPATH.freeze
        .//permission#{FIRST_LVL_REQ_RULE} | .//requirement#{FIRST_LVL_REQ_RULE} | .//recommendation#{FIRST_LVL_REQ_RULE}
      XPATH

      def first_lvl_req
        FIRST_LVL_REQ
      end

      REQ_CHILDREN = <<~XPATH.freeze
        ./permission | ./requirement | ./recommendation
      XPATH

      def req_children
        REQ_CHILDREN
      end

      # if hierarchically marked up node in label already,
      # leave alone, else wrap in semx
      def semx(node, label, element = "autonum")
        label = label.to_s
        id = node["id"] || node[:id] || node["original-id"]
        scan = 0
        while (start = label.index("<semx element='", scan))
          quote = label.index("'", start + 15)
          if quote && quote > start + 15 &&
              label.index(" source='#{id}'", quote + 1) == quote + 1
            return label
          end
          scan = start + 15
        end
        l = stripsemx(label)
        %(<semx element='#{element}' source='#{id}'>#{l}</semx>)
      end

      # assume parent is already semantically annotated with semx
      def hiersemx(parent, parentlabel, counter, element, sep: nil)
        sep ||= hier_separator(markup: true)
        "#{semx(parent, parentlabel)}#{sep}#{semx(element, counter.print)}"
      end

      def delim_wrap(delim, klass = "fmt-autonum-delim")
        delim.blank? and return ""
        "<span class='#{klass}'><esc>#{delim}</esc></span>"
      end

      SEMX_STRIP_XPATH =
        "//*[self::semx or (self::span and starts-with(@class, 'fmt-'))]"
          .freeze

      def stripsemx(elem)
        elem.nil? and return elem
        fragment_verbatim_text?(elem) and return text_node_xml(elem)
        xml = parse_presentation_fragment(elem)
        while (target = xml.at(SEMX_STRIP_XPATH))
          target.replace(target.children)
        end
        xml.to_xml(encoding: "UTF-8", indent: 0, expand_empty: false)
      end

      # A label's markup is assembled from document text (a title can hold a
      # raw `&`), and the legacy Nokogiri fragment parse recovered malformed
      # input; keep that recovery contract on the Moxml parse.
      def parse_presentation_fragment(text)
        wrapper = Moxml::DocumentFragment::WRAPPER_TAG
        context = Moxml.new(:leptris)
        root = context.parse("<#{wrapper}>#{text}</#{wrapper}>", strict: false).root
        Moxml::DocumentFragment.new(root, context)
      end

      def labelled_autonum(label, autonum)
        label.blank? and return autonum
        "<span class='fmt-element-name'>#{label}</span> #{autonum}"
      end

      def increment_label(elems, node, counter, increment: true)
        elems.size == 1 && !node["number"] and return ""
        counter.increment(node) if increment
        counter.print
      end
    end
  end
end
end
