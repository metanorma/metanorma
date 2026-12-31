module Metanorma
  class I18n
    module Liquid
      # The I18n instance the filters read. Thread-local (a Ractor-local
      # slot in a non-main Ractor) rather than a class variable: class
      # variables cannot be read from worker Ractors.
      def self.set(i18n)
        Thread.current[:metanorma_i18n_liquid] = i18n
      end

      def self.current
        Thread.current[:metanorma_i18n_liquid]
      end

      def parse_hash(str, symbol: true)
        str.split(/,\s*/).each_with_object({}) do |e, m|
          k, v = e.split(/:/, 2)
          m[symbol ? k.to_sym : k.to_s] = v
        end
      end

      # word | inflect: nom,sg,neut
      def inflect(word, options)
        Metanorma::I18n::Liquid.current.inflect(word, parse_hash(options))
      end

      # num | ordinal_num: label, inflection
      # e.g. "3" | ordinal: "edition", "case:acc"
      # combines inflection information from label and inflection
      def ordinal_num(num, label = "", infl = "")
        i18n = Metanorma::I18n::Liquid.current
        l = i18n.labels[label]
        h = i18n.labels["inflection"]&.dig(l, "grammar") || {}
        grammar = h.merge(parse_hash(infl, symbol: false))
        i18n.inflect_ordinal(num.to_i, grammar, "OrdinalRules")
      end

      def ordinal_word(num, label = "", infl = "")
        i18n = Metanorma::I18n::Liquid.current
        l = i18n.labels[label]
        h = i18n.labels["inflection"]&.dig(l, "grammar") || {}
        grammar = h.merge(parse_hash(infl, symbol: false))
        i18n.inflect_ordinal(num.to_i, grammar, "SpelloutRules")
      end

      # value | date_i18n: fmt[, lang[, calendar]]
      # e.g. "2024-09-30" | date_i18n: "%EY[numeric]年%-m月%-d日", "ja"
      # lang defaults to the i18n instance's lang; calendar to language default.
      def date_i18n(value, fmt, lang = nil, calendar = nil)
        return value if value.nil? || value.to_s.empty?

        i18n = Metanorma::I18n::Liquid.current
        Metanorma::I18n::ExtendedDateFormatter.format(
          value, fmt,
          lang: lang || i18n.lang,
          script: lang ? nil : i18n.script,
          calendar: calendar
        )
      rescue StandardError
        value
      end
    end
  end
end
