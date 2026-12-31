require_relative "../presentation"
require_relative "base_convert"
require_relative "metadata"
require_relative "xref"
require_relative "../i18n"
require_relative "utils"

module Metanorma
  module Generic
    module Init
      def metadata_init(lang, script, locale, i18n)
        @meta = Metadata.new(lang, script, locale, i18n)
      end

      def xref_init(lang, script, _klass, i18n, options)
        @xrefs = Xref.new(lang, script, xref_host(lang, script), i18n,
                          options)
      end

      # The host also runs #info for PresentationXMLConvert#bibdata, so it
      # needs Generic::BaseConvert#info (bibdata/ext metadata), not just the
      # base Convert.
      def xref_host(lang, script)
        XrefHost.new(language: lang, script: script)
      end

      def i18n_init(lang, script, locale, i18nyaml = nil)
        f = Metanorma::Generic.configuration.i18nyaml
        f = nil unless f.is_a? String
        @i18n = I18n.new(
          lang, script, locale: locale, i18nyaml: i18nyaml || f || @i18nyaml)
      end

      include Utils
    end

    # Xref host for the Generic flavor: the Generic converter behaviour
    # without an output-format (Word or HTML) stack.
    class XrefHost < ::Metanorma::Presentation::Convert
      include BaseConvert
      include Init
    end
  end
end

