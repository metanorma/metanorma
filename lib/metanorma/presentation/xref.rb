require_relative "xref/xref_anchor"
require_relative "xref/xref_counter"
require_relative "xref/xref_counter_types"
require_relative "xref/xref_gen_seq"
require_relative "xref/xref_gen"
require_relative "xref/xref_list_gen"
require_relative "xref/xref_sect_gen"
require_relative "xref/xref_util"
require_relative "class_utils"
require_relative "presentation_function/utils"

module Metanorma
  module Presentation
  class Xref
    include XrefGen::Anchor
    include XrefGen::Blocks
    include XrefGen::Sections
    include PresentationFunction::Utils

    attr_reader :klass
    attr_accessor :reqt_models

    # Note: if bibrender is no passed in, do not parse references
    def initialize(lang, script, klass, i18n, options = {})
      initialize_empty
      @lang = lang
      @script = script
      @klass = klass
      @options = options
      initialize_i18n(i18n)
      @klass.bibrender ||= options[:bibrender]
    end

    def initialize_empty
      @c = HTMLEntities.new
      @anchors = {}
      @parse_settings = {}
    end

    def initialize_i18n(i18n)
      @i18n = i18n
      @labels = @i18n.get
      @klass.i18n = @i18n
      @locale = @options[:locale]
    end

    def get
      @anchors
    end

    # parse only the elements set, if any are set
    # defined are: clause: true, refs: true, assets: true
    def parse_inclusions(options)
      @parse_settings.merge!(options)
      self
    end

    def anchor(ident, lbl, warning = true)
      return nil if ident.nil? || ident.empty?

      if warning && !@anchors[ident]
        @seen.seen(ident) or warn "No label has been processed for ID #{ident}"
        @seen.add(ident)
        return "[#{ident}]"
      end
      @anchors.dig(ident, lbl)
    end

    # extract names for all anchors, xref and label
    def parse(docxml)
      @doctype = docxml.at(ns("//bibdata/ext/doctype"))&.text
      @seen = SeenAnchor.new(docxml)
      amend_preprocess(docxml) if @parse_settings.empty?
      initial_anchor_names(docxml)
      back_anchor_names(docxml)
      asset_anchor_names(docxml)
      localise_anchors
      drop_flattened_sections
      @parse_settings = {}
    end

    ANCHOR_LOCALISED_FIELDS = %i(label value xref xref_bare modspec).freeze
    private_constant :ANCHOR_LOCALISED_FIELDS

    def localise_anchors(type = nil)
      @anchors_previous ||= {}
      @anchors.each do |id, v|
        type && v[:type] != type and next
        previous = @anchors_previous[id]
        ANCHOR_LOCALISED_FIELDS.each do |t|
          val = v[t]
          val && !val.empty? or next
          previous && previous[t] == val and next
          v[t] = localised_anchor_value(id, t, val)
        end
        @anchors_previous[id] = v.dup
      end
    end

    # A label repeated across parse passes (and across the document) has
    # one localised form per converter; parsing its markup again dominated
    # the re-parses, and the per-anchor snapshot recorded after localising
    # skips values that were not rebuilt since the previous pass.
    def localised_anchor_value(id, field, value)
      cache = (@anchor_l10n_cache ||= {})
      entry = cache.dig(id, field)
      return entry[1] if entry && entry[0] == value

      localized = @i18n.l10n(value)
      (cache[id] ||= {})[field] = [value, localized]
      localized
    end

    def ns(xpath)
      Common::ns(xpath)
    end

    EMPTY_L10N_OPTIONS = {}.freeze
    private_constant :EMPTY_L10N_OPTIONS

    def l10n(expr, lang = @lang, script = @script, opt = nil)
      if opt.nil?
        if @locale
          @i18n.l10n(expr, lang, script, { locale: @locale })
        else
          @i18n.l10n(expr, lang, script, EMPTY_L10N_OPTIONS)
        end
      else
        opt[:locale] ||= @locale
        @i18n.l10n(expr, lang, script, opt)
      end
    end

    include ::Metanorma::Presentation::XrefGen::Util
  end
end
end
