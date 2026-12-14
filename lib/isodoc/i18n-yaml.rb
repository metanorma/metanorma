require "yaml"
require "metanorma-utils"

module IsoDoc
  class I18n
    Hash.include Metanorma::Utils::Hash

    def load_yaml(lang, script, i18nyaml = nil, i18nhash = nil)
      ret = resolve_layer_binding(load_yaml1(lang, script))
      ret = merge_punctuation(ret, @punctuation) if @punctuation
      i18nyaml and return postprocess(merge_yaml_files(ret, i18nyaml))
      i18nhash and return postprocess(merge_hash_layer(ret, i18nhash))
      postprocess(ret)
    end

    def merge_hash_layer(ret, layer)
      binding = !@punctuation && pack_binding(layer)
      ret = merge_punctuation(ret, binding) if binding
      cleaned = strip_binding_from_layer(layer)
      ret.deep_merge(cleaned)
    end

    def resolve_layer_binding(ret)
      binding = !@punctuation && pack_binding(ret)
      ret = merge_punctuation(ret, binding) if binding
      ret["punct"]&.delete("binding")
      ret
    end

    def strip_binding_from_layer(layer)
      return layer unless layer.is_a?(::Hash) && layer["punct"].is_a?(::Hash) &&
        layer["punct"].key?("binding")

      layer.merge("punct" => layer["punct"].reject { |k, _| k == "binding" })
    end

    # A pack's punct block may carry binding: {profile:, variant:, overrides:}
    # declaring which written-language tradition its bytes follow (#1695).
    def pack_binding(ret)
      declared = ret.dig("punct", "binding") or return nil
      {
        profile: declared["profile"],
        variant: declared["variant"],
        overrides: declared["overrides"],
      }.compact
    end

    # The punctuation binding (the DocumentStyle shape): rhoella resolves the
    # written-language profile, and its marks overlay the pack bytes here —
    # under the caller's i18nyaml/i18nhash, which merge after this, so the
    # document always wins.
    def merge_punctuation(labels, binding = @punctuation)
      data = Rhoella::Punctuation.profile(
        binding[:profile],
        variant: binding[:variant],
        overrides: binding[:overrides]
      )
      labels.deep_merge("punct" => punctuation_marks(data))
    end

    def punctuation_marks(data)
      constructs = data["constructs"] || {}
      marks = {}
      if (sentence = constructs.dig("sentence", "marks"))
        marks["period"] = sentence["declarative"]
        marks["question-mark"] = sentence["interrogative"]
        marks["exclamation-mark"] = sentence["exclamatory"]
      end
      marks["colon"] = constructs.dig("label", "colon")
      # The CJK traditions write their reading comma at the clause boundary;
      # a Latin profile's clause mark is the semicolon, so the gate follows
      # the document script the pack was chosen by.
      marks["comma"] = constructs.dig("pause", "clause") if CJK_SCRIPTS.include?(@script)
      marks.update(level_marks(constructs.dig("quote", "levels"), "quote",
                               "nested-quote", %w(nested quote_within_quote)))
      marks.update(level_marks(constructs.dig("parenthetical", "levels"), "paren",
                               "bracket"))
      marks.compact
    end

    # The outer pair and, when the profile carries one, the inner pair; a
    # level the profile lacks leaves its keys to the pack.
    def level_marks(levels, outer_key, inner_key, inner_roles = [])
      return {} unless levels.is_a?(Array) && levels.any?

      outer = levels.find { |l| l["role"] == "default" } || levels.first
      inner = inner_roles.empty? ? (levels - [outer]).first
                             : levels.find { |l| inner_roles.include?(l["role"]) }
      marks = { "open-#{outer_key}" => outer["open"],
                "close-#{outer_key}" => outer["close"] }
      inner and marks.update("open-#{inner_key}" => inner["open"],
                             "close-#{inner_key}" => inner["close"])
      marks
    end

    # i18nyaml entries are nominally paths, but callers sometimes pass
    # YAML values (label keys, multi-line prose). The gate must be strict:
    # Windows + Ruby 3.2, when File.file? raises on a malformed path inside
    # a worker-pool thread, hits the unrescuable CRuby `[BUG] during_gc != 0`
    # crash. So we only call File.file? on strings that genuinely look like
    # a YAML path, and even then catch any StandardError as a final belt.
    def merge_yaml_files(ret, i18nyaml)
      Array(i18nyaml).compact.each do |y|
        next unless path_like?(y)
        next unless safe_file?(y)

        ret = merge_hash_layer(ret, YAML.load_file(y))
      end
      ret
    end

    def path_like?(entry)
      return false unless entry.is_a?(String)
      return false unless entry.match?(/\.ya?ml\z/i)

      str = entry.dup.force_encoding("UTF-8")
      return false if str.empty?
      return false unless str.valid_encoding?
      return false if str.match?(/[\x00-\x1f\x7f]/)

      true
    end

    def safe_file?(path)
      File.file?(path)
    rescue StandardError
      false
    end

    def postprocess(labels)
      resolve_fluent_terms(normalise_hash(labels))
    end

    # Resolve Fluent term references (e.g. `{ -punct-enum-comma }`) in pack
    # strings through Rhoella::Bundle (#1673) — real FTL parsed by rhoella,
    # never a custom parser or regex.
    def resolve_fluent_terms(labels)
      punct = labels["punct"]
      return labels unless punct.is_a?(::Hash)

      ftl_terms = build_punct_ftl_terms(punct)
      resolve_ftl_node(labels, ftl_terms)
    end

    def build_punct_ftl_terms(punct)
      punct.each_with_object(+"") do |(key, val), buf|
        next unless val.is_a?(String) && !val.empty?
        next if val.include?("\n") || val.include?("{") || val.include?("}")

        buf << "-punct-#{key} = #{val}\n"
      end
    end

    def resolve_ftl_node(obj, ftl_terms)
      case obj
      when ::Hash
        obj.transform_values { |v| resolve_ftl_node(v, ftl_terms) }
      when ::Array
        obj.map { |item| resolve_ftl_node(item, ftl_terms) }
      when String
        format_ftl_terms(obj, ftl_terms)
      else
        obj
      end
    end

    def format_ftl_terms(str, ftl_terms)
      return str unless str.include?("{ -punct-")

      bundle = Rhoella::Bundle.new(locales: [@lang || "en"], use_isolating: false)
      bundle.add_resource("#{ftl_terms}msg = #{str}\n")
      bundle.format("msg")
    end

    def normalise_hash(ret)
      case ret
      when Hash
        ret.each do |k, v|
          ret[k] = normalise_hash(v)
        end
        ret
      when Array then ret.map { |n| normalise_hash(n) }
      when String
        # Private copy: psych interns equal strings across loads, and an
        # in-place relabel can poison every later consumer (isodoc#850 —
        # intermittent "invalid byte sequence in UTF-8" under
        # unicode_normalize when a shared string arrives mislabelled).
        cleaned = +"#{ret}"
        cleaned.force_encoding(Encoding::UTF_8)
        cleaned.scrub! unless cleaned.valid_encoding?
        cleanup_entities(cleaned.unicode_normalize(:nfc))
      else ret
      end
    end

    def yaml_lang(lang, script)
      case lang
      when "en", "fr", "ru", "de", "es", "ar", "ja"
        lang
      when "zh"
        script ? "#{lang}-#{script}" : "zh-Hans"
      end
    end

    def load_yaml1(lang, script)
      case lang
      when "zh"
        if script.nil? || script == "Hans"
          load_yaml2("zh-Hans")
        else
          # zh-Hant and friends are punctuation deltas over the en pack:
          # without the base layer their label lookups return nil.
          load_yaml2("zh-#{script}", load_yaml2("en"))
        end
      when "ko"
        # The ko pack carries punctuation only; its labels base is en.
        load_yaml2("ko", load_yaml2("en"))
      else
        load_yaml2(lang)
      end
    end

    # locally defined in calling class. +base+ layers a complete pack under
    # a delta pack (the delta's keys win); a failed load falls back to en.
    # The base's binding declaration is stripped: it belongs to the en pack
    # alone, never to a delta layered over it.
    def load_yaml2(lang, base = nil)
      f = File.join(File.dirname(__FILE__),
                    "../isodoc-yaml/i18n-#{lang}.yaml")
      pack = YAML.load_file(f)
      base = strip_binding_from_layer(base) if base
      base ? base.deep_merge(pack) : pack
    rescue StandardError
      YAML.load_file(File.join(File.dirname(__FILE__),
                               "../isodoc-yaml/i18n-en.yaml"))
    end

    def get
      @labels
    end

    def set(key, val)
      @labels[key] = val
    end

    def merge(new_labels)
      @labels = @labels.deep_merge(new_labels)
    end
  end
end
