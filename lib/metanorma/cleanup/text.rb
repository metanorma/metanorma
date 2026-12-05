module Metanorma
  module Standoc
    module Text
      def ancestor_include?(elem, ancestors)
        # Walk the parent chain instead of building elem.path: the libxml
        # path string plus regex/split ran per text node during
        # linebreak cleanup and smart-quote processing, and dominated
        # cleanup CPU on large documents.
        parent = elem.parent
        while parent && parent.element?
          return true if ancestors.include?(parent.name)

          parent = parent.parent
        end
        false
      end

      # process example/p, example/sourcecode, not example on its own:
      # this is about stripping lines for blocks containing inline elems & text
      def linebreak_cleanup(xmldoc)
        xmldoc.xpath(STRIP_LINEBREAK_ELEMENTS.map { |e| "//#{e}" }.join(" | "))
          .each do |b|
            # a nested strip element leaves this block's line breaks to
            # the inner block's own pass
            nested_strip_element?(b) and next
            linebreak_cleanup_block(gather_text_for_linebreak_cleanup(b))
          end
      end

      # The same question as the 31-branch `.//a | .//b | ...` union
      # XPath this replaces, which ran once per paragraph and table cell:
      # does the block contain a descendant strip element? An XPath name
      # test without a prefix matches only namespace-less elements, so
      # namespaced namesakes (MathML/SVG `title`, `annotation`) do not
      # count, exactly as before.
      def nested_strip_element?(block)
        stack = block.children.to_a
        until stack.empty?
          n = stack.pop
          next unless n.element?

          return true if n.namespace.nil? && STRIP_LINEBREAK_ELEMENTS_SET.key?(n.name)

          stack.concat(n.children.to_a)
        end
        false
      end

      def linebreak_cleanup_block(block)
        block.each_with_index do |e, i|
          e[:skip] and next
          lines = lines_strip_textspan(e, block[i + 1])
          out = Metanorma::Utils.line_sanitise(lines)
          e[:last] or out.pop
          /\s$/.match?(e[:text][-1]) or out[-1].rstrip!
          # do not accidentally XML tags when inserting text with &lt; back in to doc
          e[:elem].replace(@c.encode(out.join, :hexadecimal, :basic))
        end
      end

      def lines_strip_textspan(span, nextspan)
        lines = []
        span[:text] and
          lines = span[:text].lines[0..-2].map(&:rstrip) <<
            span[:text].lines[-1]&.sub(/\n$/, "")
        # no final line rstrip: can be space linking to next line
        span[:last] or lines << nextspan[:text].lines.first # next token context
        lines
      end

      def gather_text_for_linebreak_cleanup(block)
        x = gather_text_for_linebreak_cleanup1(block)
        x.empty? and return x
        x.each_with_index do |e, i|
          e[:skip] ||= !e[:text].include?("\n")
          # do not treat stem linebreaks as meaningful
          e[:skip] ||= x[i + 1]&.dig(:stem)
          e[:skip] ||= !e[:elem].text?
        end
        x[-1][:last] = true
        x
      end

      def gather_text_for_linebreak_cleanup1(block)
        block.xpath(".//text() | .//eref[not(text())] |  " \
                    ".//xref[not(text())] | .//termref[not(text())] | " \
                    ".//link[not(text())] ").map do |e|
          # x = block.xpath(".//text()").map do |e|
          { elem: e, text: e.text, stem: ancestor_include?(e, %w(stem)),
            skip: ancestor_include?(e, PRESERVE_LINEBREAK_ELEMENTS_SET) }
        end
      end

      def smartquotes_cleanup(xmldoc)
        xmldoc.xpath("//date").each { |d| Metanorma::Utils::endash_date(d) }
        if @smartquotes then smartquotes_cleanup1(xmldoc)
        else dumbquote_cleanup(xmldoc)
        end
        xmldoc.xpath("//passthrough[@formats = 'straightquotes']").each do |x|
          x.replace(x.children)
        end
      end

      def smartquotes_cleanup1(xmldoc)
        # prevent normalising boilerplate text twice
        uninterrupt_quotes_around_xml(xmldoc)
        dumb2smart_quotes(xmldoc)
      end

      # "abc<tag/>", def => "abc",<tag/> def
      def uninterrupt_quotes_around_xml(xmldoc)
        i = 0
        xmldoc.traverse do |n|
          Metanorma::Utils::GcBudget.gc_when_bloated! if ((i += 1) % 1000).zero?
          next unless n.text? && n&.previous&.element?
          next if uninterrupt_quotes_around_xml_skip(n)

          uninterrupt_quotes_around_xml1(n.previous)
        end
      end

      IGNORE_QUOTES_ELEMENTS =
        %w(pre tt sourcecode stem asciimath figure bibdata passthrough
           identifier metanorma-extension boilerplate).freeze
      # Membership copies of the element lists below: the smart-quote and
      # line-break passes test every text node against them, and an
      # Array scan per node was a measurable share of cleanup on large
      # documents.
      IGNORE_QUOTES_ELEMENTS_SET =
        IGNORE_QUOTES_ELEMENTS.to_h { |e| [e, true] }.freeze

      PRESERVE_LINEBREAK_ELEMENTS =
        %w(pre sourcecode passthrough metanorma-extension stem).freeze
      PRESERVE_LINEBREAK_ELEMENTS_SET =
        PRESERVE_LINEBREAK_ELEMENTS.to_h { |e| [e, true] }.freeze

      STRIP_LINEBREAK_ELEMENTS =
        %w(title name variant-title figure example annotation admonition
           note li th td dt dd p quote label annotation
           preferred admitted related deprecates field-of-application
           usage-info expression pronunciation grammar-value domain
           definition termnote termexample modification description
           newcontent floating-title).freeze
      STRIP_LINEBREAK_ELEMENTS_SET =
        STRIP_LINEBREAK_ELEMENTS.to_h { |e| [e, true] }.freeze

      def uninterrupt_quotes_around_xml_skip(elem)
        !(/\A['"]/.match?(elem.text) &&
        !ancestor_include?(elem.previous, IGNORE_QUOTES_ELEMENTS_SET) &&
          ((elem.previous.text.strip.empty? &&
            !empty_tag_with_text_content?(elem.previous)) ||
           ignoretext?(elem.previous)))
      end

      # "abc<tag/>", def => "abc",<tag/> def
      def uninterrupt_quotes_around_xml1(elem)
        prev = elem.at(".//preceding::text()[1]") or return
        /\S\Z/.match?(prev.text) or return
        foll = elem.at(".//following::text()[1]")
        /"$/.match?(prev.text) and /^"/.match?(foll&.text) and return # "<tag/>"
        m = /\A(["'][[:punct:]]*)(\s|\Z)/
          .match(@c.decode(foll&.text)) or return
        foll.content = foll.text.sub(/\A(["'][[:punct:]]*)/, "")
        prev.content = "#{prev.text}#{m[1]}"
      end

      IGNORE_TEXT_ELEMENTS = %w(index fn).to_h { |e| [e, true] }.freeze

      def ignoretext?(elem)
        IGNORE_TEXT_ELEMENTS.key? elem.name
      end

      BLOCK_ELEMENTS =
        %w(title name variant-title clause figure annex example introduction
           foreword acknowledgements executivesummary note li th td dt dd p
           quote label abstract preferred admitted related deprecates
           field-of-application usage-info expression pronunciation
           grammar-value domain definition termnote termexample modification
           description newcontent floating-title tab annotation admonition
           callout-annotation).to_h { |e| [e, true] }.freeze

      def block?(elem)
        BLOCK_ELEMENTS.key? elem.name
      end

      EMPTY_TAG_WITH_TEXT_ELEMENTS =
        %w(eref xref termref link).to_h { |e| [e, true] }.freeze

      def empty_tag_with_text_content?(elem)
        EMPTY_TAG_WITH_TEXT_ELEMENTS.key? elem.name
      end

      def dumb2smart_quotes(xmldoc)
        prev = ""
        n = 0
        xmldoc.traverse do |x|
          Metanorma::Utils::GcBudget.gc_when_bloated! if ((n += 1) % 1000).zero?
          block?(x) and prev = ""
          empty_tag_with_text_content?(x) and prev = "dummy"
          x.text? or next
          ancestor_include?(x, IGNORE_QUOTES_ELEMENTS_SET) and next
          dumb2smart_quotes1(x, prev)
          prev = x.text
        end
      end

      def dumb2smart_quotes1(curr, prev)
        /[-'"(<>]|\.\.|\dx/.match?(curr.text) or return

        /\A["']/.match?(curr.text) && prev.match?(/\S\Z/) and
          curr.content = curr.text.sub(/\A"/, "”").sub(/\A'/, "‘")
        curr.replace(Metanorma::Utils::smartformat(curr.text))
      end

      def dumbquote_cleanup(xmldoc)
        i = 0
        xmldoc.traverse do |node|
          Metanorma::Utils::GcBudget.gc_when_bloated! if ((i += 1) % 1000).zero?
          next unless node.text? && node.text.include?("\u2019")

          node.replace(@c.encode(
                         @c.decode(node.text)
            .gsub(/(?<=\p{Alnum})\u2019(?=\p{Alpha})/, "'"),
                      :basic, :hexadecimal
                    ))
        end
      end
    end
  end
end
