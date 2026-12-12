require "htmlentities"
require "rhoella"
require_relative "i18n-yaml"
require_relative "date"
require_relative "l10n"
require_relative "liquid/liquid"
require "liquid"
require_relative "i18n/version"
require "base64"

module IsoDoc
  class I18n
    attr_accessor :labels
    attr_reader :lang, :script, :locale

    def initialize(lang, script, locale: nil, i18nyaml: nil, i18nhash: nil,
                   punctuation: nil)
      @lang = lang
      @script = script
      @locale = locale
      @punctuation = punctuation
      @cal = calendar_data
      @cal_en = Rhoella.calendar_symbols("en")
      @c = HTMLEntities.new
      init_labels(i18nyaml, i18nhash)
      liquid_init
      self
    end

    CJK_SCRIPTS = %w(Hans Hant Jpan Kore).freeze

    def liquid_init
      ::Liquid::Environment.default.register_filter(::IsoDoc::I18n::Liquid)
    end

    # The gregorian calendar symbol tables (months, days, dayPeriods in
    # their CLDR keys) for this instance's locale, falling back to
    # English data when the sealed rhoella-cldr package does not carry
    # the locale — the same fallback law the retired engine applied.
    def calendar_data
      Rhoella.calendar_symbols(cldr_lang) || Rhoella.calendar_symbols("en")
    end

    def init_labels(i18nyaml, i18nhash)
      @labels = load_yaml(@lang, @script, i18nyaml, i18nhash)
      @labels["language"] = @lang
      @labels["script"] = @script
      @labels.each_key do |k|
        methods.include?(k.downcase.to_sym) ||
          self.class.methods.include?(k.downcase.to_sym) and next
        self.class.send(:define_method, k.downcase) { get[k] }
      end
    end

    # populate with variables, Liquid, inflections, ordinals/spellout
    def populate(keys, vars = {})
      ::IsoDoc::I18n::Liquid.set(self)
      ::Liquid::Template.parse(@labels.dig(*Array(keys)))
        .render(vars.merge("labels" => @labels))
    end

    def boolean_conj(list, conn)
      case list.size
      when 0 then ""
      when 1 then list.first
      when 2 then @labels["binary_#{conn}"].sub(/%1/, list[0])
        .sub(/%2/, list[1])
      else
        @labels["multiple_#{conn}"]
          .sub(/%1/, l10n(list[0..-2].join(enum_comma), @lang, @script))
          .sub(/%2/, list[-1])
      end
    end

    def enum_comma
      c = @labels.dig("punct", "enum-comma")
      c && CJK_SCRIPTS.include?(@script) and
        return "<enum-comma>#{c}</enum-comma>"
      "<enum-comma>,</enum-comma> "
    end

    def cleanup_entities(text, is_xml: true)
      if is_xml
        text.split(/([<>])/).each_slice(4).map do |a|
          a[0] = @c.decode(a[0])
          a
        end.join
      else
        @c.decode(text)
      end
    end

    # ord class is either SpelloutRules or OrdinalRules; the label
    # dictionaries name the CLDR RBNF ruleset to render through. The
    # ruleset names are passed to rhoella unchanged — its baked rbnf
    # artifacts carry the full SpelloutRules/OrdinalRules groups under
    # the same CLDR names the retired engine served (owner directive
    # 2026-11-30; rhoella/rhoella#24, metanorma/isodoc#949).
    def inflect_ordinal(num, term, ord_class)
      lbl = if @labels["ordinal_keys"].nil? || @labels["ordinal_keys"].empty?
              @labels[ord_class]
            else @labels[ord_class][ordinal_key(term)]
            end
      rhoella_ordinal(num, lbl, ord_class)
    rescue Rhoella::CldrError
      # The retired CLDR engine served locales missing from its resources
      # out of English fallback data; rhoella fails loudly instead, so
      # resolve that fallback here to keep the long-standing behaviour.
      rhoella_ordinal(num, lbl, ord_class, "en")
    end

    def rhoella_ordinal(num, lbl, ord_class, lang = cldr_lang)
      fn = ord_class == "OrdinalRules" ? :ordinal : :spellout
      Rhoella.public_send(fn, num, locale: lang, ruleset: lbl)
    end

    INFLECTIONS = {
      number: "sg",
      case: "nom",
      gender: "m",
      person: "3rd",
      voice: "act",
      mood: "ind",
      tense: "pres",
    }.freeze

    INFLECTION_ORDER = %i(voice mood tense number case gender person).freeze

    def ordinal_key(term)
      @labels["ordinal_keys"].each_with_object([]) do |k, m|
        m << (term[k.to_s] || INFLECTIONS[k.to_sym])
      end.join(".")
    end

    # The rhoella-cldr package keys the locale data by CLDR locale id;
    # map the lang/script pair onto the identifiers the package bakes
    # (zh-Hans is CLDR "zh", zh-Hant is "zh-Hant"; the retired engine
    # served these as zh-cn/zh-tw).
    def cldr_lang
      if @lang == "zh" && @script == "Hans" then "zh"
      elsif @lang == "zh" && @script == "Hant" then "zh-Hant"
      else @lang
      end
    end

    # can skip category if not present
    def inflect(word, options)
      i = @labels.dig("inflection", word) or return word
      i.is_a? String and return i
      INFLECTION_ORDER.each do |x|
        infl = options[x] || INFLECTIONS[x]
        i = i[infl] if i[infl]
        i.is_a? String and return i
      end
      word
    end
  end
end

require_relative "function/utils"
require_relative "../metanorma/requirements/i18n"

module IsoDoc
  class I18n
    Hash.include Metanorma::Utils::Hash

    def yaml_lang(lang, script)
      case lang
      when "en", "fr", "ru", "de", "es", "ar", "ja"
        lang
      when "zh"
        "#{lang}-#{script}"
      end
    end

    def load_yaml1(lang, script)
      load_yaml2(yaml_lang(lang, script))
    end

    def load_yaml2(str)
      f = File.join(__dir__, "../isodoc-yaml/i18n-#{str}.yaml")
      File.exist?(f) or
        f = File.join(__dir__, "../isodoc-yaml/i18n-en.yaml")
      YAML.load_file(f)
    end
  end
end
