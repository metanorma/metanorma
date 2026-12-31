require_relative "header"

module Metanorma
  module Input
    # Asciidoc input processor. Wraps Asciidoctor to convert raw
    # Asciidoc source into the flavor's semantic XML. Header parsing is
    # the pure {Header} module, included here for the legacy callers that
    # read it through this class.
    class Asciidoc < Base
      include Header

      # Convert +file+ to the target backend's output by running
      # +Asciidoctor.convert+ with safe-mode and metanorma-specific
      # attributes.
      #
      # @param file [String] raw Asciidoc source.
      # @param filename [String] +docfile+ value, used by Asciidoctor
      #   for include-relative path resolution.
      # @param type [Symbol] Asciidoctor backend symbol (e.g. +:iso+,
      #   +:standoc+).
      # @param options [Hash] passthrough options. Recognised:
      #   +:log+ (Asciidoctor logger), +:novalid+ (skip validation),
      #   +:output_dir+ (forwarded as the +output_dir+ attribute),
      #   +:base_dir+ (asset anchor: the directory that Asciidoctor
      #   resolves relative asset paths against and jails includes
      #   within; defaults to the process working directory).
      # @return [String] Asciidoctor convert output.
      # Enable STEM syntax handling (`stem:[...]`, `[stem]` blocks) for
      # every compile, without deciding the STEM flavor on the
      # document's behalf. The trailing `@` marks the attribute as a
      # soft set: it applies only when the document itself does not
      # carry a `:stem:` attribute entry. A hard set would clobber the
      # document's `:stem: latexmath` with Asciidoctor's empty default,
      # forcing every stem through the AsciiMath parser.
      STEM_ENABLE_ATTR = "stem@".freeze

      def process(file, filename, type, options = {})
        require "asciidoctor"
        require_relative "../../utils/asciidoctor_table_buffer"
        attrs = ["nodoc", STEM_ENABLE_ATTR, "docfile=#{filename}",
                 "output_dir=#{options[:output_dir]}"]
        # The converter reads novalid as a document ATTRIBUTE; the bare
        # Asciidoctor option never reaches it, so --no-valid silently
        # failed to skip validation (suma's --no-valid included).
        attrs << "novalid" if options[:novalid]
        out_opts = { to_file: false, safe: :safe, backend: type,
                     header_footer: true, log: options[:log],
                     novalid: options[:novalid],
                     syntax_highlighter_factory:
                       Metanorma::Core::NullSyntaxHighlighterFactory,
                     attributes: attrs }
        # A string conversion without base_dir anchors Asciidoctor at the
        # process working directory: asset macro targets and the
        # safe-mode include jail all resolve against it, making the
        # compile output depend on where it was invoked from. An
        # explicit base_dir anchors them at the given directory instead.
        options[:base_dir] and
          out_opts[:base_dir] = File.expand_path(options[:base_dir])
        ::Asciidoctor.convert(file, out_opts)
      end
    end
  end
end
