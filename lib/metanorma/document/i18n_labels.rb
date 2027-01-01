# frozen_string_literal: true

require_relative "../../isodoc-i18n"

module Metanorma
  module Document
    # Resolves the reader chrome labels from the shared document i18n
    # table (the IsoDoc::I18n packs, e.g. lib/isodoc-yaml/i18n-zh-Hans.yaml).
    #
    # The English chrome wording stays the default: an English document
    # (or an unavailable/partial table) keeps the caller's English
    # default; a non-English language takes the pack's value when the
    # pack has one.
    module I18nLabels
      module_function

      # The label table for +language+ (a tag such as "zh-Hans" or
      # "zh"). An unavailable table resolves to an empty hash so the
      # caller keeps its English default.
      def table(language)
        tag = language.to_s.strip
        return {} if tag.empty? || english?(tag)

        lang, script = language_tag_parts(tag)
        IsoDoc::I18n.new(lang, script).get
      rescue StandardError
        {}
      end

      # The i18n value for +key+ in +table+, or +default+ when absent.
      def label(table, key, default)
        value = table[key.to_s]
        value.is_a?(String) && !value.empty? ? value : default
      end

      # The primary language and the optional script subtag of a BCP 47
      # tag ("zh-Hans" → ["zh", "Hans"]; "zh-CN" → ["zh", nil]). The
      # script is nil when the tag has none, letting IsoDoc::I18n infer
      # it from the language's CLDR metadata.
      def language_tag_parts(tag)
        parts = tag.split("-")
        script = parts.drop(1).find { |part| part.match?(/\A[A-Za-z]{4}\z/) }
        [parts.first, script]
      end

      def english?(tag)
        tag.split("-").first.to_s.downcase == "en"
      end
    end
  end
end
