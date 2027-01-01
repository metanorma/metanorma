require "digest"
require "yaml"
require_relative "../metanorma/utils"
require "rhoella"

module IsoDoc
  class I18n
    Hash.include Metanorma::Utils::Hash

    PACK_CACHE_KEY = :isodoc_i18n_packs

    # The processed pack is immutable once built: its key covers the
    # language, script, locale, punctuation binding and the content of
    # every override layer. Each caller gets its own deep copy because
    # instances merge and set labels on their own table.
    def load_yaml(lang, script, i18nyaml = nil, i18nhash = nil)
      context = Metanorma::Context.current
      cache = context.fetch(PACK_CACHE_KEY) { {} }
      key = i18n_pack_cache_key(lang, script, i18nyaml, i18nhash)
      pack = cache[key] || context.synchronize(PACK_CACHE_KEY) do
        cache[key] ||= load_yaml_uncached(lang, script, i18nyaml, i18nhash)
      end
      deep_dup_labels(pack)
    end

    def load_yaml_uncached(lang, script, i18nyaml = nil, i18nhash = nil)
      ret = load_yaml1(lang, script)
      declared = pack_binding(ret)
      ret["punct"]&.delete("binding")
      binding = effective_punctuation_binding(declared)
      ret = merge_punctuation(ret, binding) if binding
      i18nyaml and return postprocess(merge_yaml_files(ret, i18nyaml))
      i18nhash and return postprocess(merge_hash_layer(ret, i18nhash))
      postprocess(ret)
    end

    # Merge an additional label layer (a Hash of string-keyed overrides)
    # over the loaded pack — e.g. a publisher's site-level labels such as
    # `generated_by`. Returns self, so callers can chain.
    def merge_labels(layer)
      return self unless layer.is_a?(::Hash) && !layer.empty?

      @labels = postprocess(merge_hash_layer(@labels, layer))
      self
    end

    def effective_punctuation_binding(declared)
      return @punctuation if @punctuation && @punctuation[:profile]
      return (declared || {}).merge(@punctuation) if @punctuation

      declared
    end

    def merge_hash_layer(ret, layer)
      binding = !@punctuation && pack_binding(layer)
      ret = merge_punctuation(ret, binding) if binding
      cleaned = strip_binding_from_layer(layer)
      ret.deep_merge(cleaned)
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

    # The available i18n pack tags, memoised per Ractor.
    def self.pack_tags
      Metanorma::Context.current.fetch(:isodoc_i18n_pack_tags) do
        pack_tags_data
      end
    end

    def self.pack_tags_data
      Dir.glob(File.join(File.dirname(__FILE__),
                         "../isodoc-yaml/i18n-*.yaml"))
        .map { |f| File.basename(f, ".yaml").delete_prefix("i18n-") }
        .freeze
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
      if (pause = constructs["pause"]) &&
          (comma_key = pause.dig("roles", "reading_comma"))
        marks["comma"] = pause[comma_key]
      end
      marks.update(level_marks(constructs.dig("quote", "levels"), "quote",
                               "nested-quote"))
      marks.update(level_marks(constructs.dig("parenthetical", "levels"),
                               "paren", "bracket"))
      marks.update(overlay_marks(constructs))
      marks.compact
    end

    # The overlay's second slice (metanorma#1693, the rhoella#158 role
    # vocabulary): the enumeration separator, the dash family and the
    # ellipsis follow the role each tradition binds, so the pack bytes
    # delegate wholesale. The pack-key correspondence follows rhoella's
    # documented table: enum-comma is pause.roles.enumerated_items,
    # number-en-dash the numeric range, en-dash the related-item span,
    # em-dash the typographic flow break, ellipse the ellipsis mark.
    # cjk-latin-separator stays pack-carried: every profile binds the gap
    # to aki or none — a typeset gap, never a character.
    def overlay_marks(constructs)
      {
        "enum-comma" => role_mark(constructs["pause"], "enumerated_items"),
        "number-en-dash" => role_mark(constructs["range"], "numeric_range"),
        "en-dash" => role_mark(constructs["range"], "related_item_span"),
        "em-dash" => role_mark(constructs["dash"], "flow_break"),
        "ellipse" => role_mark(constructs["ellipsis"], "omission"),
      }
    end

    # A role dereferences to the mark carrying it (rhoella#158): a pause
    # role names a pause mark key, a range role names a forms: entry (the
    # entry's mark when it is a structure), and the dash/ellipsis roles
    # name the construct's own mark. A role the tradition leaves nil — it
    # has no such construct — leaves the pack byte standing.
    def role_mark(construct, role_name)
      return unless construct.is_a?(Hash)

      target = construct.dig("roles", role_name)
      return unless target.is_a?(String)

      value = if (forms = construct["forms"]).is_a?(Hash) && forms.key?(target)
                forms[target]
              else
                construct[target]
              end
      value.is_a?(Hash) ? value["mark"] : value
    end



    # Levels are ordered outermost first per rhoella's profile contract:
    # index 0 is outer, index 1 (when present) is inner.
    def level_marks(levels, outer_key, inner_key)
      return {} unless levels.is_a?(Array) && levels.any?

      outer, inner = levels[0], levels[1]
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
      available = self.class.pack_tags
      primary = lang.to_s.split("-").first
      resolved_script = script ||
        Rhoella::Punctuation.metadata(lang, region: @locale)&.[]("scriptCode")
      candidates = [
        resolved_script && "#{primary}-#{resolved_script}",
        lang,
        primary,
      ].compact.uniq
      candidates.find { |tag| available.include?(tag) }
    end

    def load_yaml1(lang, script)
      tag = yaml_lang(lang, script) or return load_yaml2("en")

      pack = load_yaml2(tag)
      base_tag = pack.delete("inherits")
      return pack unless base_tag

      strip_binding_from_layer(load_yaml2(base_tag)).deep_merge(pack)
    end

    def pack_path(lang)
      self.class.pack_path(lang)
    end

    # locally defined in calling class. +base+ layers a complete pack under
    # a delta pack (the delta's keys win); a failed load falls back to en.
    # The base's binding declaration is stripped: it belongs to the en pack
    # alone, never to a delta layered over it.
    def load_yaml2(lang, base = nil)
      pack = YAML.load_file(pack_path(lang))
      base = strip_binding_from_layer(base) if base
      base ? base.deep_merge(pack) : pack
    rescue StandardError
      YAML.load_file(pack_path("en"))
    end

    def get
      @labels
    end

    def set(key, val)
      @labels[key] = val
      @label_keys = nil
      @l10n_memo = nil
    end

    def merge(new_labels)
      @labels = @labels.deep_merge(new_labels)
      @label_keys = nil
      @l10n_memo = nil
    end

    private

    def i18n_pack_cache_key(lang, script, i18nyaml, i18nhash)
      [self.class.name, i18n_cache_key_value(lang),
       i18n_cache_key_value(script), i18n_cache_key_value(@locale),
       i18n_pack_content_digests(i18nyaml, i18nhash),
       i18n_pack_extra_cache_key]
    end

    def i18n_cache_key_value(value)
      value.nil? ? nil : value.to_s.dup.freeze
    end

    def i18n_pack_content_digests(i18nyaml, i18nhash)
      [cache_digest(@punctuation), i18n_yaml_content_digest(i18nyaml),
       cache_digest(i18nhash)]
    end

    # Subclasses whose pack also depends on configuration override this.
    def i18n_pack_extra_cache_key
      nil
    end

    def i18n_yaml_content_digest(i18nyaml)
      return cache_digest(i18nyaml) if i18nyaml.is_a?(::Hash)

      entries = Array(i18nyaml).compact
        .map { |entry| yaml_entry_content(entry) }
      cache_digest(entries)
    end

    def yaml_entry_content(entry)
      return entry unless entry.is_a?(String) && path_like?(entry) &&
        safe_file?(entry)

      read_yaml_content(entry) || entry
    end

    def read_yaml_content(path)
      File.read(path)
    rescue StandardError
      nil
    end

    def cache_digest(value)
      return nil if value.nil?

      data = begin
        Marshal.dump(value)
      rescue StandardError
        value.inspect
      end
      Digest::SHA256.hexdigest(data)
    end

    def deep_dup_labels(value)
      return value.dup if value.is_a?(String)
      return value unless value.is_a?(::Hash) || value.is_a?(::Array)

      copy_labels(value)
    end

    def copy_labels(value)
      if value.is_a?(::Hash)
        value.to_h do |key, item|
          [deep_dup_labels(key), deep_dup_labels(item)]
        end
      else
        value.map { |item| deep_dup_labels(item) }
      end
    end
  end
end
