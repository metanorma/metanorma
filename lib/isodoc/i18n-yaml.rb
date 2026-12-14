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
      self_reference_resolve(normalise_hash(labels))
    end

    def self_reference_resolve(labels)
      resolve_references(labels, labels)
    end

    def resolve_references(obj, labels)
      case obj
      when Hash
        obj.transform_values { |v| resolve_references(v, labels) }
      when Array
        obj.map { |item| resolve_references(item, labels) }
      when String
        resolve_string_references(obj, labels)
      else
        obj
      end
    end

    def resolve_string_references(str, labels)
      return str unless str.include?("\#{")

      out = +""
      pos = 0
      len = str.length
      while pos < len
        open_idx = str.index("\#{", pos)
        unless open_idx
          out << str[pos..]
          break
        end
        out << str[pos...open_idx]
        parsed = parse_self_reference(str, open_idx)
        if parsed
          segments, next_pos = parsed
          original = str[open_idx...next_pos]
          out << resolve_path(segments, labels, original)
          pos = next_pos
        else
          out << "\#{"
          pos = open_idx + 2
        end
      end
      out
    end

    def resolve_path(segments, labels, original_expr)
      current = labels

      segments.each do |segment|
        case current
        when Hash
          current.key?(segment) or
            raise "Self-reference error: Path '#{original_expr}' not found - key '#{segment}' does not exist"
          current = current[segment]
        when Array
          index = Integer(segment, 10, exception: false)
          index && index >= 0 && index < current.length or
            raise "Self-reference error: Path '#{original_expr}' not found - invalid array index '#{segment}'"
          current = current[index]
        else
          raise "Self-reference error: Path '#{original_expr}' not found - cannot navigate through non-collection type"
        end
      end

      current.to_s
    end

    def parse_self_reference(str, open_idx)
      i = skip_spaces(str, open_idx + 2)
      return nil unless str[i, 4] == "self"

      i += 4
      segments = []
      while i < str.length
        case str[i]
        when "."
          seg, i = read_dot_segment(str, i + 1)
          return nil unless seg

          segments << seg
        when "["
          seg, i = read_bracket_segment(str, i + 1)
          return nil unless seg

          segments << seg
        else
          break
        end
      end
      return nil if segments.empty?

      i = skip_spaces(str, i)
      return nil unless str[i] == "}"

      [segments, i + 1]
    end

    def skip_spaces(str, idx)
      idx += 1 while idx < str.length && (str[idx] == " " || str[idx] == "\t")
      idx
    end

    def read_dot_segment(str, idx)
      start = idx
      while idx < str.length
        ch = str[idx]
        break unless ch == "_" || ch == "-" ||
          (ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z") ||
          (ch >= "0" && ch <= "9")

        idx += 1
      end
      return nil if idx == start

      [str[start...idx], idx]
    end

    def read_bracket_segment(str, idx)
      idx = skip_spaces(str, idx)
      return nil if idx >= str.length

      if str[idx] == '"' || str[idx] == "'"
        quote = str[idx]
        idx += 1
        start = idx
        idx += 1 while idx < str.length && str[idx] != quote
        return nil if idx >= str.length

        seg = str[start...idx]
        idx = skip_spaces(str, idx + 1)
        return nil unless str[idx] == "]"

        [seg, idx + 1]
      else
        close_idx = str.index("]", idx)
        return nil unless close_idx

        seg = str[idx...close_idx].strip
        return nil if seg.empty?

        [seg, close_idx + 1]
      end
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
