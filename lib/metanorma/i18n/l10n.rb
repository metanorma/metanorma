require "moxml"
require_relative "../utils"
require_relative "l10n_cjk"

module Metanorma
  class I18n
    def self.l10n(text, lang = @lang, script = @script, options = {})
      l10n(text, lang, script, options)
    end

    # function localising spaces and punctuation
    # options[:prev] and options[:foll] are optional context strings
    # options[:proportional_mixed_cjk] allows contextual full-width vs
    # half-width punctuation
    def l10n(text, lang = @lang, script = @script, options = {})
      text = l10n_lane(text, lang, script, options)
      # Strip esc tags; the check avoids a regex scan on the common plain text.
      # The opening tag can carry attributes (a namespace declaration when the
      # fragment is serialised from a namespaced document), so match any
      # <esc ...> as well as the bare form.
      if text.is_a?(String) &&
          (text.include?("<esc") || text.include?("</esc>"))
        text.gsub!(/<esc(?:\s[^>]*)?\/?>|<\/esc>/, "")
      end
      bidiwrap(text, lang, script)
    end

    CJK_LANGS = %w(zh ja ko).map(&:freeze).freeze

    # Label tables drive the memoised lane results and the CJK punctuation
    # maps; drop both when a caller edits the labels at runtime.
    def reset_l10n_caches
      @l10n_memo = nil
      @zh_punct_map = nil
      @zh_punct_regex = nil
      @zh_change_regex = nil
    end

    def l10n_lane(text, lang, script, options)
      return l10n_cjk(text, lang, script, options) if CJK_LANGS.include?(lang)
      return text unless lang == "fr"

      l10n_fr_lane(text, options)
    end

    # The CJK and French lanes parse their input, scan every text node with
    # its context, and serialise the result again. One document repeats the
    # same label thousands of times (a paragraph's label is a bare counter
    # value), and every xref pass localises the same anchors once more, so
    # one i18n memoises per lane input. A hit answers a fresh copy, because
    # the caller keeps ownership of the string it handed in.
    L10N_MEMO_LIMIT = 10_000

    def l10n_cjk(text, lang, script, options)
      l10n_memo(text, :cjk, lang, script, options[:proportional_mixed_cjk],
                options[:prev], options[:foll]) do
        l10n_zh(text, script, options)
      end
    end

    def l10n_fr_lane(text, options)
      locale = options[:locale] || @locale || "FR"
      l10n_memo(text, :fr, locale, options[:prev], options[:foll]) do
        l10n_fr(text, locale, options)
      end
    end

    def l10n_memo(text, *key)
      memo = (@l10n_memo ||= {})
      key = [text.is_a?(String) ? text.dup : text, *key]
      cached = memo[key] and return cached.dup

      memo.clear if memo.size >= L10N_MEMO_LIMIT
      result = yield
      result.is_a?(String) and memo[key] = result.dup
      result
    end

    def bidiwrap(text, lang, script)
      by_lang = (@bidiwrap_flags ||= {})[lang] ||= {}
      flags = by_lang[script]
      unless flags
        my_script = script || Metanorma::Utils.default_script(lang)
        flags = [my_script, Metanorma::Utils.rtl_script?(my_script),
                 Metanorma::Utils.rtl_script?(@script ||
                   Metanorma::Utils.default_script(@lang))]
        by_lang[script] = flags
      end
      my_script, my_rtl, outer_rtl = flags
      if my_rtl && !outer_rtl
        mark = %w(Arab Aran).include?(my_script) ? "&#x61c;" : "&#x200f;"
        "#{mark}#{text}#{mark}"
      elsif !my_rtl && outer_rtl then "&#x200e;#{text}&#x200e;"
      else text
      end
    end

    def l10n_prep(text, options)
      context = l10n_moxml_context
      host = Thread.current[:metanorma_l10n_moxml][:host] ||= context.parse("<host/>")
      wrapper = context.parse_fragment(
        "<#{Moxml::DocumentFragment::WRAPPER_TAG}>#{text}</#{Moxml::DocumentFragment::WRAPPER_TAG}>",
        host: host,
      ).first
      xml = if wrapper
              wrapper
            else
              Moxml::DocumentFragment.parse(text, context)
            end
      wrap_tt_children_in_esc(xml) if text.is_a?(String) && text.include?("tt")
      t = []
      esc_indices = Set.new
      if wrapper && text.is_a?(String) && !text.include?("&")
        if text.include?("esc") || text.include?("tt")
          collect_l10n_text_nodes_fast(wrapper, t, esc_indices)
        else
          collect_l10n_text_nodes_simple(wrapper, t)
        end
      else
        collect_l10n_text_nodes(xml.children, t, esc_indices, false)
      end
      text_cache = build_text_cache(t, options[:prev], options[:foll])

      [t, text_cache, xml, options[:prev], options[:foll], esc_indices]
    end

    L10N_MOXML_CONTEXT_CALLS = 256

    # A fresh Moxml context for every fragment parse made the CJK label
    # path construct a parser/context thousands of times; reuse one
    # context and retire it periodically so wrapper retention stays
    # bounded.
    def l10n_moxml_context
      state = Thread.current[:metanorma_l10n_moxml] ||= { calls: 0 }
      state[:calls] += 1
      if state[:context].nil? || state[:calls] > L10N_MOXML_CONTEXT_CALLS
        state[:context] = Moxml.new
        state[:host] = nil
        state[:calls] = 1
      end
      state[:context]
    end

    # Collect text nodes and mark those under <esc> in one tree walk.
    # The XPath form ran three descendant queries per fragment, and one
    # document localises thousands of small label fragments.
    def collect_l10n_text_nodes(nodes, text_nodes, esc_indices, in_esc)
      nodes.each do |node|
        if node.text? || node.cdata?
          next if node.text.empty?

          esc_indices.add(text_nodes.size) if in_esc
          text_nodes << node
        elsif node.element?
          child_esc = in_esc || node.name.split(":").last == "esc"
          collect_l10n_text_nodes(node.children, text_nodes, esc_indices,
                                  child_esc)
        end
      end
    end

    # Native descendant walk for fragments without entities; falls back
    # to the recursive collector, which tracks <esc> context, when an
    # escaped element is present.
    def collect_l10n_text_nodes_fast(root, text_nodes, esc_indices)
      root.each_node do |node|
        if node.text? || node.cdata?
          text_nodes << node unless node.text.empty?
        elsif node.element? && node.name.split(":").last == "esc"
          text_nodes.clear
          esc_indices.clear
          collect_l10n_text_nodes(root.children, text_nodes, esc_indices,
                                  false)
          return
        end
      end
    end

    def collect_l10n_text_nodes_simple(root, text_nodes)
      root.each_node do |node|
        if node.text? || node.cdata?
          text_nodes << node unless node.text.empty?
        end
      end
    end

    # <tt> is an inline code element whose content is by definition Latin /
    # literal — it must not undergo punctuation localisation. Wrap its
    # children in <esc> so build_esc_indices skips them; the trailing
    # <esc>-strip in l10n removes the wrapper afterwards.
    def wrap_tt_children_in_esc(xml)
      xml.xpath(".//tt | .//*[local-name()='tt']").each do |tt|
        next if tt.children.empty?
        next if tt.children.all? { |c| c.element? && c.name == "esc" }

        tt.inner_xml = "<esc>#{tt.inner_xml}</esc>"
      end
    end

    # Build set of indices for text nodes within <esc> tags
    # Handles both namespaced and non-namespaced <esc> elements
    def build_esc_indices(xml, text_nodes)
      # Try both non-namespaced and namespace-agnostic queries
      esc_text_nodes = Set.new(xml.xpath(".//esc//text()") +
                               xml.xpath(".//*[local-name()='esc']//text()"))
      Set.new.tap do |indices|
        text_nodes.each_with_index do |node, i|
          indices.add(i) if esc_text_nodes.include?(node)
        end
      end
    end

    # Cache text content once per method call to avoid repeated .text calls
    # Build text cache with optional prepended/appended context
    # Also, reduce multiple spaces to single, to avoid miscrecognition of space
    def build_text_cache(text_nodes, prev_context = nil, foll_context = nil)
      text_cache = text_nodes.map { |x| x.text.gsub(/\s+/, " ") }
      text_cache.unshift(prev_context) if prev_context
      text_cache.push(foll_context) if foll_context
      text_cache
    end

    # previous, following context of current text node:
    # do not use just the immediately adjoining text tokens for context
    # deal with spaces and empty text by just concatenating entire context
    # Optimized to avoid O(n²) complexity by using pre-cached text content
    def l10n_context_cached(text_cache, idx)
      prev = text_cache[0...idx].join
      foll = text_cache[(idx + 1)...text_cache.size].join
      [prev, foll]
    end

    # Fallback method for backward compatibility
    def l10n_context(nodes, idx)
      prev = nodes[0...idx].map(&:text).join
      foll = nodes[(idx + 1)...(nodes.size)].map(&:text).join
      [prev, foll]
    end

    def l10n_fr(text, locale, options)
      t, text_cache, xml, prev, _foll, esc_indices = l10n_prep(text, options)
      t.each_with_index do |n, i|
        next if esc_indices.include?(i) # Skip escaped nodes

        prev_ctx, foll_ctx = l10n_context_cached(text_cache, prev ? i + 1 : i)
        original = n.text
        text = cleanup_entities(original, is_xml: false)
        localized = l10n_fr1(text, prev_ctx, foll_ctx, locale)
        n.content = localized unless localized == original
      end
      to_xml(xml)
    end

    # text: string we are scanning for instances of delim[0] to replace
    # prev: string preceding text, as additional token of context
    # foll: string following text, as additional token of context
    # delim: delim[0] is the symbol we want to replace, delim[1] its replacement
    # regexes: a list of regex pairs: the context before the found token,
    # and the context after the found token, under which replacing it
    # with delim[1] is permitted. If regex is nil, always allow the replacement
    def l10n_gsub(text, prev, foll, delim, regexes)
      delim[1] or return text
      token = delim[0]
      if token.is_a?(Regexp)
        token.match?(text) or return text
      elsif token
        text.include?(token) or return text
      end
      context = l10n_gsub_context(text, prev, foll, delim) or return text
      i = 1
      last = context.size - 1
      while i < last
        l10_context_valid?(context, i, delim, regexes) and
          context[i] = delim[1].gsub("\\0", context[i]) # Full-width equivalent
        i += 1
      end
      context[1...last].join
    end

    # split string being scanned, and its contextual tokens before and after,
    # into array of tokens determining whether to replace instances of delim[0]
    def l10n_gsub_context(text, prev, foll, delim)
      token = delim[0]
      split_re = (@l10n_split_regex ||= {})[token] ||= begin
        d = token.is_a?(Regexp) ? token : Regexp.quote(token)
        /(#{d})/
      end
      parts = text.split(split_re) # delim to replace
      parts.size == 1 and return
      context = [prev]
      parts.each { |part| context << part unless part.empty? }
      context << foll
      context
    end

    def l10_context_valid?(context, idx, delim, regex)
      l10n_context_found_delimiter?(context[idx], delim) or return false
      # A period with digits on both sides is a decimal point, not
      # punctuation: full-width conversion of "CV2.0" -> "CV2。0" is
      # never wanted, in any mode. Number ranges ("3-9", "3〜9") are
      # dash delimiters and stay convertible.
      delim[0].is_a?(String) && %w(. , ; :).include?(delim[0]) and
        return false if l10n_delimiter_decimal?(context, idx)

      regex.nil? and return true
      regex.detect do |r|
        r[0].match?(context[0...idx].join) && # preceding context
          r[1].match?(context[(idx + 1)..-1].join) # foll context
      end
    end

    def l10n_delimiter_decimal?(context, idx)
      context[0...idx].join.match?(/[0-9]$/) &&
        context[(idx + 1)..-1].join.match?(/\A[0-9]/)
    end

    def l10n_context_found_delimiter?(token, delim)
      if delim[0].is_a?(Regexp) # punct to convert
        delim[0].match?(token)
      else
        token == delim[0]
      end
    end

    def l10n_fr1(text, prev, foll, locale)
      text = l10n_gsub(text, prev, foll, [/[»›;?!]/, "\u202f\\0"],
                       [[/\p{Alnum}$/, /^(\s|$)/]])
      text = l10n_gsub(text, prev, foll, [/[«‹]/, "\\0\u202f"],
                       [[/$/, /^(?!\p{Zs})./]])
      colonsp = locale == "CH" ? "\u202f" : "\u00a0"
      l10n_gsub(text, prev, foll, [":", "#{colonsp}\\0"],
                [[/\p{Alnum}$/, /^(\s|$)/]])
    end

    def to_xml(node)
      return unless node

      if node.respond_to?(:inner_xml)
        node.inner_xml
      else
        node.to_xml(encoding: "UTF-8", indent: 0, expand_empty: false)
      end
    end
  end
end
