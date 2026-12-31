require "htmlentities"
require "rhoella"
require_relative "context"
require_relative "i18n/yaml"
require_relative "i18n/date"
require_relative "i18n/l10n"
require_relative "i18n/liquid"
require "liquid"
require_relative "i18n/version"
require "base64"

module Metanorma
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
    JOIN_PROBES = [%w(x y), %w(x y z), %w(x y z w)].freeze

    def liquid_init
      ::Liquid::Environment.default.register_filter(::Metanorma::I18n::Liquid)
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
      @label_keys = nil
      define_label_accessors
    end

    # Label accessors are methods on the class (i18n.index, i18n.see, ...).
    # Defining methods mutates a class shared by every Ractor, which is a
    # race when worker Ractors initialize i18n at once (VM crash under
    # concurrent define_method): the shipped packs' accessors are defined
    # in the main Ractor by RactorSeal, and a worker never defines any.
    # Other keys (a custom pack layer's, or one added later with set/merge)
    # resolve through method_missing.
    def define_label_accessors
      Ractor.current == Ractor.main or return

      @labels.each_key do |k|
        self.class.label_accessor_defined?(k.downcase) and next
        self.class.define_label_accessor(k.downcase, k)
      end
    end

    # A label accessor may not shadow an existing method.
    def self.label_accessor_defined?(name)
      name = name.to_sym
      method_defined?(name) || protected_method_defined?(name) ||
        private_method_defined?(name) || methods.include?(name)
    end

    # Define the accessors of every shipped i18n pack. Called at load time
    # in the main Ractor so workers only read the defined methods.
    def self.define_pack_label_accessors!
      pack_tags.each do |tag|
        keys = YAML.load_file(pack_path(tag))
        keys.is_a?(::Hash) or next
        keys.each_key do |k|
          next unless k.is_a?(String) && k != "inherits"
          next if label_accessor_defined?(k.downcase)

          define_label_accessor(k.downcase, k)
        end
      end
    end

    def self.pack_path(tag)
      File.join(File.dirname(__FILE__), "i18n-yaml/i18n-#{tag}.yaml")
    end

    # Define a label accessor. The defining Proc is made shareable — its
    # creation-time self is the class and the captured key is frozen — so
    # the accessor can be called from any Ractor (a define_method Proc is
    # otherwise Ractor-bound).
    def self.define_label_accessor(name, key)
      method_name = name.freeze
      label_key = key.frozen? ? key : key.dup.freeze
      define_method(method_name,
                    &Ractor.make_shareable(proc { get[label_key] }))
    end

    def method_missing(name, *args, &block)
      key = label_key(name)
      args.empty? && block.nil? && key ? get[key] : super
    end

    def respond_to_missing?(name, include_private = false)
      !label_key(name).nil? || super
    end

    def label_key(name)
      @label_keys ||= @labels.each_key.to_h { |k| [k.downcase.to_sym, k] }
      @label_keys[name]
    end
    private :label_key

    # populate with variables, Liquid, inflections, ordinals/spellout
    def populate(keys, vars = {})
      ::Metanorma::I18n::Liquid.set(self)
      ::Liquid::Template.parse(@labels.dig(*Array(keys)))
        .render(vars.merge("labels" => @labels))
    end

    # The CLDR LIST join (#1673): Rhoella::Cldr.list composes the items
    # over the locale's baked listPatterns; the pack templates stay the
    # catalog override for the <enum-comma>/<conn> markup bytes. A locale
    # moves onto it only when its pack templates and the CLDR patterns
    # reproduce each other byte for byte; otherwise boolean_conj keeps
    # the catalog path (the remaining catalog-conversion work).
    def boolean_conj(list, conn)
      case list.size
      when 0 then ""
      when 1 then list.first
      else
        rhoella_boolean_conj(list, conn) || catalog_boolean_conj(list, conn)
      end
    end

    def catalog_boolean_conj(list, conn)
      return binary_conj(list, conn) if list.size == 2

      head = l10n(list[0..-2].join(enum_comma), @lang, @script)
      @labels["multiple_#{conn}"].sub("%1", head).sub("%2", list[-1])
    end

    def binary_conj(list, conn)
      @labels["binary_#{conn}"].sub("%1", list[0]).sub("%2", list[1])
    end

    def rhoella_boolean_conj(list, conn)
      return nil if list.size < 2
      return nil unless rhoella_join_supported?

      rhoella_join_candidate(list, conn)
    end

    def rhoella_join_supported?
      key = join_support_key
      cache = (@rhoella_join_supported ||= {})
      return cache[key] if cache.key?(key)

      cache[key] = %w(and or).all? do |conn|
        rhoella_join_conn_supported?(conn)
      end
    end

    def join_support_key
      [@labels["binary_and"], @labels["multiple_and"],
       @labels["binary_or"], @labels["multiple_or"],
       enum_comma, @script, cldr_lang]
    end

    def rhoella_join_conn_supported?(conn)
      JOIN_PROBES.all? do |probe|
        candidate = rhoella_join_candidate(probe, conn)
        candidate && candidate == catalog_boolean_conj(probe, conn)
      end
    end

    def rhoella_join_candidate(list, conn)
      return rhoella_binary_join_candidate(list, conn) if list.size == 2

      rhoella_multiple_join_candidate(list, conn)
    end

    def rhoella_binary_join_candidate(list, conn)
      between = join_template("binary_#{conn}") or return nil
      seps = cldr_join_separators(2, conn) or return nil
      return nil unless seps == [strip_join_markup(between)]

      list[0] + between + list[1]
    end

    def rhoella_multiple_join_candidate(list, conn)
      between = join_template("multiple_#{conn}") or return nil
      seps = cldr_join_separators(list.size, conn) or return nil
      enum, enum_raw = enum_comma_parts
      return nil unless seps == expected_joins(list.size, enum_raw, between)

      interleave_join(list, enum, between)
    end

    def expected_joins(size, enum_raw, between)
      Array.new(size - 2, enum_raw) + [strip_join_markup(between)]
    end

    def interleave_join(list, enum, between)
      out = +list[0]
      (1...list.size).each do |i|
        out << (i == list.size - 1 ? between : enum)
        out << list[i]
      end
      out
    end

    def join_template(label)
      template = @labels[label] or return nil
      parts = join_template_parts(template) or return nil
      parts[0].empty? && parts[2].empty? ? parts[1] : nil
    end

    def join_template_parts(template)
      first = template.index("%1")
      second = template.index("%2")
      return nil unless first && second && first < second

      [template[0...first], template[(first + 2)...second],
       template[(second + 2)..]]
    end

    def strip_join_markup(text)
      text.gsub("<enum-comma>", "").gsub("</enum-comma>", "")
        .gsub("<conn>", "").gsub("</conn>", "")
    end

    # The enum comma is the CLDR listPattern's start separator wrapped in
    # the pack's <enum-comma> markup (the catalog override); nil when the
    # two disagree on the mark or spacing.
    def enum_comma
      rhoella_enum_comma || enum_comma_parts.first
    end

    def rhoella_enum_comma
      sep = cldr_join_separator(3, "and") or return nil
      mark = enum_comma_mark
      return nil unless sep.start_with?(mark)

      decorated = "<enum-comma>#{mark}</enum-comma>#{sep.delete_prefix(mark)}"
      decorated == enum_comma_parts.first ? decorated : nil
    end

    def enum_comma_parts
      c = @labels.dig("punct", "enum-comma")
      return ["<enum-comma>#{c}</enum-comma>", c] if enum_comma_cjk?(c)

      ["<enum-comma>,</enum-comma> ", ", "]
    end

    def enum_comma_cjk?(mark)
      mark && CJK_SCRIPTS.include?(@script)
    end

    def enum_comma_mark
      c = @labels.dig("punct", "enum-comma")
      enum_comma_cjk?(c) ? c : ","
    end

    # The literal separators Rhoella::Cldr.list puts between items,
    # recovered with opaque sentinel items so item text never affects the
    # scan.
    def cldr_join_separator(count, conn)
      cldr_join_separators(count, conn)&.first
    end

    def cldr_join_separators(count, conn)
      key = [count, conn, cldr_lang]
      cache = (@cldr_join_separators ||= {})
      return cache[key] if cache.key?(key)

      cache[key] = extract_cldr_join_separators(count, conn)
    end

    def extract_cldr_join_separators(count, conn)
      tokens = Array.new(count) { |i| "\u{E000}#{i}\u{E001}" }
      joined = Rhoella::Cldr.list(tokens, locale: cldr_lang, conj: conn)
      join_tokens_separators(joined, tokens)
    rescue Rhoella::Error
      nil
    end

    def join_tokens_separators(joined, tokens)
      return nil unless joined.start_with?(tokens.first)

      seps = []
      pos = 0
      tokens.each_with_index do |token, i|
        idx = joined.index(token, pos) or return nil
        seps << joined[pos...idx] if i.positive?
        pos = idx + token.length
      end
      pos == joined.length ? seps : nil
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

    # Delegate locale fallback directly to rhoella's CLDR subtag ladder.
    def cldr_lang
      [@lang, @script].compact.join("-")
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

require_relative "utils"
require_relative "requirements/i18n"

module Metanorma
  class I18n
    Hash.include Metanorma::Utils::Hash

    # Publish the engine's constants (language tables, punctuation patterns,
    # the date formatter and the Liquid filter module) for worker Ractors.
    def self.publish_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(self,
                                                            tolerant: true)
    end
  end
end

Metanorma::I18n.define_pack_label_accessors! if Ractor.current == Ractor.main
