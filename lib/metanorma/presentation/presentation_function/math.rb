require "bigdecimal"
require "plurimath"
require "plurimath/mathml/uncertainty_marker"

module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    MATHML = { "m" => "http://www.w3.org/1998/Math/MathML" }.freeze
    DEFAULT_LARGE_NOTATION_MIN = BigDecimal("1e-6")
    DEFAULT_LARGE_NOTATION_MAX = BigDecimal("1e6")
    ExplicitNumberFormatConfig = Struct.new(
      :symbols, :locale, :authority, :authority_format, :large_notation,
      :large_min, :large_max, :base, :has_budget, :formatter,
      keyword_init: true,
    )

    def mathml(docxml)
      docxml.xpath(ns("//stem")).each { |s| stem_dup(s) }
      locale = @lang.to_sym
      # number-authority / number-authority-format: the opt-in publication
      # conventions (ISO 80000-1, ITU, SI Brochure, ISO 2533 formats) the
      # formatter merges over the locale config (plurimath#657); unset, the
      # output is unchanged.
      @numfmt = Plurimath::NumberFormatter
        .new(locale, localize_number: @localizenumber,
                     symbols: effective_number_formatter_symbols(@number_authority),
                     authority: @number_authority)
      docxml.xpath("//m:math", MATHML).each do |f| # rubocop:disable Style/CombinableLoops
        f.parent&.parent&.name == "fmt-stem" or next
        mathml1(f, locale)
      end
    end

    # Descendant math elements named +name+, by direct traversal: the
    # descendant XPath form rebuilds the document's native element index
    # after any node creation, and the formula conversion inserts its
    # AsciiMath duplicate before these lookups (once per formula).
    def mathml_descendants(node, name)
      out = []
      node.each_node do |n|
        out << n if n.element? && n.name == name
      end
      out
    end

    def first_mathml_descendant(node, name)
      stack = []
      push_children_reversed(stack, node)
      until stack.empty?
        x = stack.pop
        return x if x.element? && x.name == name

        push_children_reversed(stack, x) if x.element?
      end
      nil
    end

    def push_children_reversed(stack, node)
      children = node.children
      i = children.size
      while i.positive?
        i -= 1
        stack << children[i]
      end
    end
    private :push_children_reversed

    # symbols is merged into the Plurimath formatter's locale symbols
    def localize_maths(node, locale, nodes = nil)
      each_mathml_descendant(node, "mn") do |x|
        localize_math_number(x, locale)
        nodes << x if nodes
      end
    end

    def localize_math_number(x, locale)
      fmt = x["data-metanorma-numberformat"]
      x.delete("data-metanorma-numberformat") if fmt
      res = localized_mn(x, locale, fmt)
      if res.is_a?(String) && !res.include?("<") && !res.include?("&")
        x.content = res
      else
        x.children = res
      end
    rescue ArgumentError
    rescue StandardError, RuntimeError => e
      number_format_failure(x, e)
    end

    def each_mathml_descendant(node, name)
      node.each_node do |n|
        yield n if n.element? && n.name == name
      end
    end

    def number_format_failure(node, error)
      if @log
        @log.add("ISODOC_2", node, params: [error.message],
                                  stage: :presentation)
      else
        warn "Failure to localise MathML/mn\n#{node.parent.to_xml}\n#{error}"
      end
    end

    def localized_mn(num, locale, fmt)
      if uncertainty_payload?(num)
        return uncertainty_number_formatter(num, locale, fmt)
      end
      return implicit_number_formatter(num, locale) if fmt.nil? ||
                                                    fmt.empty?

      explicit_number_formatter(num, locale, fmt)
    end

    # An <mn> under the mrow that carries a measurement-uncertainty marker
    # (plurimath#493): the digits are the statement — the GUM concise form
    # 1.230(4) means u = 0.004 through its decimal-place alignment, which
    # plurimath validates on parse — so nothing here may re-round them
    # (isodoc#1008).
    def uncertainty_payload?(num)
      current = num.parent
      while current && !current.document?
        if current.name == "mrow" && current["intent"]
          return Plurimath::Mathml::UncertaintyMarker.marker?(current["intent"])
        end
        current = current.parent
      end
      false
    end

    # The nearest ancestor element named +name+, or nil. A parent walk:
    # this runs once per <mn> of every formula — tens of thousands of
    # times on a 2000-formula standard — where an ancestor-axis xpath per
    # call is a document-wide round trip (Moxml::Node#ancestors(selector)
    # evaluates the selector over the whole document).
    def nearest_ancestor(node, name)
      current = node.parent
      while current && !current.document?
        return current if current.name == name

        current = current.parent
      end
      nil
    end

    # Separators only, through plurimath's exact-number rule
    # (plurimath#694): the payload's digits render as given under the same
    # symbol layers as every other number — the locale, the authority, the
    # flavour's symbols — while every digit-affecting option, from
    # whichever layer it came, is left unapplied. The text is passed
    # unnormalised: its digits are the statement's, trailing zeros included.
    def uncertainty_number_formatter(num, locale, options = nil)
      fmt = {}
      if options && !options.empty?
        fmt = numberformat_type(csv_attribute_extract(options))
        fmt.delete(:authority)
        fmt.delete(:format)
      end
      @numfmt.exact_number(num.text, locale: locale,
                                      format: number_authority_format(fmt))
    end

    # BigDecimal#to_s("F") always carries a fraction; an integer the source
    # wrote without one keeps none. A fraction the source carries — in its
    # digits or through its exponent ("5e-1") — is the value and stays.
    def normalise_number(num)
      n = BigDecimal(num).to_s("F")
      /\.\d/.match?(num) or n.sub!(/\.0+\z/, "")
      n
    end

    def implicit_number_formatter(num, locale)
      nearest_ancestor(num, "formula") and return
      ## by default, no formatting in formulas
      text = num.text
      cache = (@implicit_number_cache ||= {})
      key = [locale, text]
      return cache[key] if cache.key?(key)

      fmt = { significant: num_totaldigits(text, 10) }.compact
      fmt = number_authority_format(fmt)
      n = normalise_number(text)
      # a format of the authority that states its precision owns it; the
      # source's fraction width must not override the named budget
      precision = fmt.key?(:precision) || fmt.key?(:digit_count) ? nil : num_precision(text)
      cache[key] = @numfmt.localized_number(n, locale:, format: fmt, precision: precision)
    end

    # number-authority-format names a format the number authority declares
    # ("iso-5" under iso-2533): its options layer under the per-number ones.
    def number_authority_format(fmt)
      return fmt unless @number_authority && @number_authority_format

      opts = (@number_authority_format_opts ||= {})[
        [@number_authority, @number_authority_format]
      ] ||= Plurimath::Formatter::Numbers::Authorities
        .fetch(@number_authority).format(@number_authority_format).freeze
      opts.merge(fmt)
    end

    # The `data-metanorma-numberformat` options metanorma types, by target
    # type. The single source of truth lives here in isodoc (metanorma's
    # concern), not in plurimath.
    NUMBERFORMAT_INTEGER = %i(precision significant digit_count group_digits
                              secondary_group_digits minimum_grouping_digits
                              fraction_group_digits base padding_digits
                              padding_group_digits).freeze
    NUMBERFORMAT_SYMBOL = %i(notation exponent_sign number_sign locale
                             hex_capital hanging).freeze
    NUMBERFORMAT_NULLABLE = %i(base_prefix base_suffix).freeze
    # plurimath options metanorma deliberately passes through unchanged (string)
    NUMBERFORMAT_PASSTHROUGH = %i(fraction_group decimal group times e
                                  padding).freeze
    # not formatter options: the number authority a document opts into and
    # the name of a format it declares (plurimath#657)
    NUMBERFORMAT_AUTHORITY = %i(authority format).freeze
    # The notations Plurimath renders through an exponent
    # (Plurimath::Formatter::Numbers::FormattedNotation::STYLES). Compared
    # by name: a notation switching in through large_notation arrives as
    # the attribute's string.
    EXPONENT_NOTATION_NAMES = %w(e scientific engineering).freeze
    NUMBERFORMAT_KNOWN = (NUMBERFORMAT_INTEGER + NUMBERFORMAT_SYMBOL +
                          NUMBERFORMAT_NULLABLE + NUMBERFORMAT_PASSTHROUGH +
                          NUMBERFORMAT_AUTHORITY).freeze

    def numberformat_type(ret)
      numberformat_unclassified_warn
      NUMBERFORMAT_INTEGER.each { |i| ret[i] &&= ret[i].to_i }
      NUMBERFORMAT_SYMBOL.each { |i| ret[i] &&= ret[i].to_sym }
      NUMBERFORMAT_NULLABLE.each do |i|
        ["", "nil"].include?(ret[i]) and ret[i] = nil
      end
      NUMBERFORMAT_AUTHORITY.each do |i|
        ["", "nil"].include?(ret[i]) and ret[i] = nil
      end
      ret
    end

    # Union plurimath's option defaults against metanorma's known lists, and
    # warn (once) on anything plurimath exposes that metanorma has not
    # classified -- e.g. a passthrough option added upstream (potentially via a
    # direct Peter Wyatt request) that we would otherwise be none the wiser of.
    # DEFAULT_OPTIONS is the passthrough watch-point, not plurimath's entire
    # option surface. See metanorma/basicdoc-models#35.
    def numberformat_unclassified_warn
      @numberformat_warned and return
      @numberformat_warned = true
      unknown = Plurimath::Formatter::Standard::DEFAULT_OPTIONS.keys -
        NUMBERFORMAT_KNOWN
      unknown.empty? and return
      warn "[isodoc] plurimath number-format options not classified by " \
           "metanorma (treated as string passthrough): #{unknown.join(', ')}. " \
           "Classify them in IsoDoc numberformat_type."
    end

    def explicit_number_formatter(num, locale, options)
      cfg = explicit_number_format_config(options, locale)
      text = num.text
      n = normalise_number(text)
      symbols = cfg.symbols
      if cfg.large_notation
        n1 = large_notation_fmt1(text, cfg.large_notation,
                                 cfg.large_min, cfg.large_max)
        symbols = symbols.merge(notation: n1) if n1
      end
      significant = symbols[:significant]
      significant ||= num_totaldigits(text, cfg.base) unless cfg.has_budget
      precision = if cfg.authority_format
                    symbols[:precision]
                  else
                    symbols[:precision] ||
                      source_precision(text, symbols, significant, cfg.base)
                  end
      cfg.formatter.localized_number(
        n, precision: precision, format: symbols.merge(significant: significant)
      )
    end

    # The flavor's number symbols are defaults: an authority the document
    # opts into IS the choice, so it replaces them.
    def effective_number_formatter_symbols(authority = nil)
      decimal_sign_symbols(authority ? {} : number_formatter_symbols)
    end

    # The document's own decimal sign (the DocumentStyle numbers
    # convention resolved in metanorma, metanorma#1705) sits above every
    # other symbol layer: Plurimath merges the constructor symbols over
    # the locale config, the authority's options and its named formats.
    # Absent, nothing merges and the formatter's output is unchanged.
    def decimal_sign_symbols(symbols)
      @number_decimal_sign or return symbols
      symbols.merge(decimal: @number_decimal_sign)
    end

    # The precision an <mn> carries by its own shape when the format states
    # none: the source's fraction width is the author's statement of
    # precision for positional rendering. Under an exponent notation it
    # does not apply — the coefficient's fraction follows the digit budget
    # or the source's own significant digits — and handed to the formatter
    # as a precision it truncates the coefficient: 216.65 under
    # notation=e,digit_count=6 renders 2,160 00 +2 instead of 2,166 50 +2.
    def source_precision(text, symbols, significant, base)
      return nil if EXPONENT_NOTATION_NAMES.include?(symbols[:notation].to_s)

      num_precision(text) || num_precision_from_significant(text, significant, base)
    end

    # format=<name> on an mn selects a format the authority declares; its
    # options layer under the per-number options that follow it in the
    # attribute. Without an authority the name is ignored (nothing to
    # resolve against) — the document author's contract is the pair.
    def number_authority_named_format(ret, authority, named_format)
      return ret unless authority && named_format

      Plurimath::Formatter::Numbers::Authorities.fetch(authority)
        .format(named_format).merge(ret)
    end

    def explicit_number_formatter_cfg(num, fmt, authority: nil, authority_format: false)
      symbols = effective_number_formatter_symbols(authority)
        .dup.transform_values do |v|
          v.is_a?(String) ? HTMLEntities.new.decode(v) : v
        end.merge(fmt)
      symbols = large_notation_fmt(symbols, num.text)
      significant = explicit_number_formatter_signif(num, symbols)
      # a named format of the authority carries its own digit budget; the
      # source's fraction width must not narrow it
      precision = if authority_format then symbols[:precision]
                  else
                    symbols[:precision] || num_precision(num.text) ||
                      num_precision_from_significant(num.text, significant,
                                                     (symbols[:base] || 10).to_i)
                  end
      [precision, symbols, significant]
    end

    def explicit_number_formatter_signif(num, symbols)
      signif = symbols[:significant]
      (symbols.keys & %i(precision digit_count)).empty? and
        signif ||= num_totaldigits(num.text, (symbols[:base] || 10).to_i)
      signif
    end

    def large_notation_fmt(symbols, num)
      n = symbols[:large_notation]
      min = BigDecimal(symbols[:large_notation_min] || "1e-6")
      max = BigDecimal(symbols[:large_notation_max] || "1e6")
      n1 = large_notation_fmt1(num, n, min, max) and symbols[:notation] = n1
      symbols.delete(:large_notation)
      symbols.delete(:large_notation_min)
      symbols.delete(:large_notation_max)
      symbols
    end

    def large_notation_fmt1(num, notation, min, max)
      notation.nil? || notation == "nil" and return nil
      val = BigDecimal(num).abs
      val.zero? and return nil
      val < min and return notation
      val > max and return notation
      nil
    end

    def num_precision(num)
      precision = nil
      /\.(?!\d+e)/.match?(num) and
        precision = number_formatter_symbols[:precision] ||
          # [^.]* excludes the delimiter itself, preventing polynomial
          # backtracking on strings with multiple dots.
          num.sub(/\A[^.]*\./, "").size
      precision
    end

    def num_totaldigits(num, base = 10)
      totaldigits = nil
      /\.(?=\d+e)/.match?(num) and
        totaldigits = number_formatter_symbols[:significant] ||
          num_totaldigits_compute(num, base)
      totaldigits
    end

    # In base 10, total significant digits = source mantissa length.
    # In other bases, the converted value may have fewer digits. Per
    # https://github.com/metanorma/isodoc/issues/788: if the source has
    # no fractional part after E-notation expansion, return the
    # length of the integer in the target base (e.g. 123 -> 7B = 2
    # digits, not 3); if the source has a fractional part, preserve
    # the source mantissa length so Plurimath pads the converted
    # fraction (e.g. 123.25 -> 7B.400, 123.0 -> 7B.00).
    def num_totaldigits_compute(num, base)
      # [^.]* and [^e]* exclude their respective delimiters,
      # preventing polynomial backtracking.
      mantissa = num.sub(/\A0\./, ".").sub(/\A[^.]*\./, "")
        .sub(/e[^e]*\z/, "")
      return mantissa.size if base == 10

      m = num.match(/\A-?0?\.(\d+)e(-?\d+)\z/)
      if m && m[1].length <= m[2].to_i
        BigDecimal(num).to_i.abs.to_s(base).length
      else
        mantissa.size
      end
    end

    # When base != 10 and the source is in E-notation, derive the
    # target-base fractional digit count from the total significant
    # digit count we computed. Plurimath's default precision_from()
    # returns the decimal fractional digit count, which
    # Numbers::Fraction#change_base then uses as the target-base
    # fractional digit count -- producing too few fractional digits
    # in non-decimal bases. Workaround pending upstream fix; see
    # https://github.com/metanorma/isodoc/issues/788.
    def num_precision_from_significant(num, significant, base)
      base == 10 and return nil
      significant.nil? and return nil
      /\.(?=\d+e)/.match?(num) or return nil
      m = num.match(/\A-?0?\.(\d+)e(-?\d+)\z/) or return nil
      m[1].length <= m[2].to_i and return 0
      val = BigDecimal(num).abs
      integer_len = val.to_i.zero? ? 0 : val.to_i.to_s(base).length
      [significant - integer_len, 0].max
    end

    # Number-symbol injection hook, consulted by the Plurimath formatter
    # wiring above: a plain-hash override point passed to Plurimath
    # as `symbols:`. metanorma-iso (presentation_xml_convert.rb)
    # overrides it with ISO's NBSP group separator and comma decimal
    # mark, and the numberformat specs stub it. Renaming it again would
    # break the metanorma-iso override silently.
    def number_formatter_symbols
      {}
    end

    def asciimath_dup(node)
      @suppressasciimathdup || node.parent.at(ns("./asciimath")) and return
      math = node.to_xml.gsub(/ xmlns=["'][^"']*["']/, "")
        .gsub(%r{<[^:/>]*:}, "<").gsub(%r{</[^:/>]*:}, "</")
        .gsub(%r{ data-metanorma-numberformat="[^"]*"}, "")
      # Formula numbers follow the same authority as text numbers
      # (metanorma/isodoc#976): the AsciiMath duplicate feeds the text
      # outputs, so an opt-in authority (or named format) typesets its
      # numbers through a Plurimath formatter. Unset, the conversion is
      # the raw parse as before — the default output stays byte-identical.
      ret = asciimath_of(math)
      # An element of the document, not markup parsed at the math node:
      # in-context parsing gives an unprefixed element the math node's
      # default namespace (MathML), and the duplicate belongs to the
      # document like the one the semantic stage writes under the stem.
      dup = node.document.create_element("asciimath")
      dup.text = @c.encode(ret, :basic)
      node.next = dup
    rescue StandardError => e
      warn "Failure to convert MathML to AsciiMath\n#{node.parent.to_xml}\n#{e}"
    end

    # The MathML-to-AsciiMath parse is 7-8 ms a call and standards repeat
    # the same formula many times; the markup string is the whole input
    # (the authority options are fixed for the converter's lifetime).
    def asciimath_of(math)
      cache = (@asciimath_dup_cache ||= {})
      return cache[math] if cache.key?(math)

      cache[math] = if @number_authority || @number_authority_format
                      Plurimath::Math.parse(math, "mathml")
                        .to_asciimath(formatter: formula_number_formatter,
                                      authority: @number_authority,
                                      format: @number_authority_format)
                    else
                      Plurimath::Math.parse(math, "mathml").to_asciimath
                    end
    end

    def formula_number_formatter
      @formula_number_formatter ||= Plurimath::Formatter::Standard.new
    end

    def maths_just_numeral(node, mn_node = nil)
      mn_node ||= first_mathml_descendant(node, "mn")
      mn = mn_node.children.text
        .sub(/\^([0-9+-]+)$/, "<sup>\\1</sup>")
      if !mn.include?("<") && !mn.include?("&")
        node.replace(node.document.create_text(mn))
      else
        node.replace(mn)
      end
    end

    def mathml1(node, locale)
      mathml_style_inherit(node)
      mathml_number(node, locale)
    end

    # The fmt-stem wrapper and its semx duplicate are parsed as one
    # fragment, so the stem attaches with a single namespace
    # reconciliation pass instead of one per inserted element.
    def stem_dup(node)
      sem_xml_descendant?(node) and return
      add_id(node)
      ns = node.namespace&.href
      children = node.children
      if ns && children.empty? &&
          ns == (@semx_default_ns ||= node.document.root&.namespace&.href)
        ret = semx_fmt_dup(node)
        f = node.document.create_element("fmt-stem")
        t = node["type"] and f["type"] = t
        f << ret
        node.next = f
        return
      end

      markup = to_xml(children)
      t = node["type"] and t = " type='#{t}'"
      source = node["original-id"] || node["id"]
      fragment = "<fmt-stem#{t}><semx xmlns='#{ns}' " \
        "element='#{node.name}' source='#{source}'>#{markup}</semx></fmt-stem>"
      f = node.parse_markup_fragment(fragment).first
      strip_duplicate_ids(nil, node, f, markup: markup)
      node.next = f
    end

    MN_SUPERSCRIPT = %r{^(.+)\^([0-9+-]+)$}.freeze
    private_constant :MN_SUPERSCRIPT

    # convert any Ascii superscripts to correct(ish) MathML
    # Not bothering to match times, base of 1.0 x 10^-20, just ^-20
    def mn_to_msup(node)
      each_mathml_descendant(node, "mn") do |n|
        mn_to_msup_node(n)
      end
    end

    def mn_to_msup_node(n)
      text = n.text
      text.include?("^") or return
      m = MN_SUPERSCRIPT.match(text) or return
      n.replace("<msup><mn>#{m[1]}</mn><mn>#{m[2]}</mn></msup>")
    end

    def mathml_number(node, locale)
      mns, justnumeral = scan_mathml(node)
      justnumeral or asciimath_dup(node)
      mns.each { |x| localize_math_number(x, locale) }
      if justnumeral
        maths_just_numeral(node, mns.first)
      else
        mns.each { |n| mn_to_msup_node(n) }
      end
    end

    # One descendant walk answers both questions: which <mn> nodes need
    # number localisation, and whether the formula is a lone numeral.
    def scan_mathml(node)
      mns = []
      justnumeral = true
      stack = []
      push_element_children_reversed(stack, node)
      until stack.empty?
        x = stack.pop
        if x.name == "mn"
          justnumeral = false unless mns.empty?
          mns << x
        elsif !NUMERIC_MATHML_SKIP.include?(x.name)
          justnumeral = false
        end
        push_element_children_reversed(stack, x)
      end
      [mns, justnumeral && mns.size == 1]
    end

    def push_element_children_reversed(stack, node)
      children = node.elements
      i = children.size
      while i.positive?
        i -= 1
        stack << children[i]
      end
    end
    private :push_element_children_reversed

    NUMERIC_MATHML_SKIP = %w(mstyle mrow math text).freeze

    def numeric_mathml?(node)
      stack = []
      push_children_reversed(stack, node)
      seen_mn = false
      until stack.empty?
        x = stack.pop
        if x.name == "mn"
          return false if seen_mn

          seen_mn = true
        elsif !NUMERIC_MATHML_SKIP.include?(x.name)
          return false
        elsif x.element?
          push_children_reversed(stack, x)
        end
      end
      seen_mn
    end

    def mathml_style_inherit(node)
      nearest_ancestor(node, "strong") or return
      node.children =
        "<mstyle mathvariant='bold'>#{node.children.to_xml}</mstyle>"
    end

    def mathml_number_to_number(node)
      (node.elements.size == 1 && node.elements.first.name == "mn") or return
      repl = node.at("./m:mn", MATHML).children
      node.replace(repl)
    end

    private

    def explicit_number_format_config(options, locale)
      key = [options, locale, @number_authority, number_formatter_symbols]
      (@explicit_numfmt_configs ||= {})[key] ||=
        build_explicit_number_format_config(options, locale)
    end

    def build_explicit_number_format_config(options, locale)
      ret = numberformat_type(csv_attribute_extract(options.dup))
      authority = ret.delete(:authority) || @number_authority
      named_format = ret.delete(:format)
      l = ret[:locale] || locale
      ret = number_authority_named_format(ret, authority, named_format)
      symbols = decoded_formatter_symbols(authority).merge(ret)
      large_notation, large_min, large_max = extract_large_notation(symbols)
      formatter = (@explicit_numfmts ||= {})[[l, authority]] ||=
        Plurimath::NumberFormatter.new(l, authority: authority)
      ExplicitNumberFormatConfig.new(
        symbols: symbols.freeze,
        locale: l,
        authority: authority,
        authority_format: !named_format.nil?,
        large_notation: large_notation,
        large_min: large_min,
        large_max: large_max,
        base: (symbols[:base] || 10).to_i,
        has_budget: symbols.key?(:precision) || symbols.key?(:digit_count),
        formatter: formatter,
      )
    end

    def decoded_formatter_symbols(authority)
      decoder = @c || (@html_entities_decoder ||= HTMLEntities.new)
      effective_number_formatter_symbols(authority)
        .transform_values { |v| v.is_a?(String) ? decoder.decode(v) : v }
    end

    def extract_large_notation(symbols)
      notation = symbols.delete(:large_notation)
      min_str = symbols.delete(:large_notation_min)
      max_str = symbols.delete(:large_notation_max)
      return [nil, nil, nil] if notation.nil? || notation == "nil"

      [
        notation,
        min_str ? BigDecimal(min_str) : DEFAULT_LARGE_NOTATION_MIN,
        max_str ? BigDecimal(max_str) : DEFAULT_LARGE_NOTATION_MAX,
      ]
    end
  end
end
end
