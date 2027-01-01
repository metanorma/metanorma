# Registry of all Metanorma types and entry points
#

require_relative "../core/presentation_model_cache"

module Metanorma
  # Abstract base class for Metanorma flavor processors. Each flavor
  # gem (metanorma-iso, metanorma-itu, etc.) defines a subclass and
  # registers it with {Metanorma::Registry}; the registry then
  # dispatches input documents to the appropriate processor based on
  # the document's declared flavor / class.
  #
  # Subclasses MUST set +@short+, +@input_format+, and (if Asciidoctor
  # is the input parser) +@asciidoctor_backend+ in their +initialize+,
  # and MAY override {#output_formats}, {#use_presentation_xml},
  # {#options_preprocess}, and {#output} to customise their output
  # pipeline.
  class Processor
    # @return [Symbol] short name registered with the Registry
    #   (e.g. +:iso+, +:itu+).
    attr_reader :short

    # @return [Symbol] input parser identifier (typically +:asciidoc+).
    attr_reader :input_format

    # @return [Symbol, nil] Asciidoctor backend symbol used when the
    #   processor's input is Asciidoc (e.g. +:iso+, +:standoc+);
    #   +nil+ for non-Asciidoc inputs.
    attr_reader :asciidoctor_backend

    # Publish this class's own constants as shareable data for worker
    # Ractors; called from the main Ractor's seal step.
    def self.publish_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(self,
                                                             tolerant: true)
    end

    # @raise [RuntimeError] always — concrete flavors must override.
    def initialize
      raise "This is an abstract class!"
    end

    # The flavor's own configuration data: a data model the flavor loads
    # itself (e.g. a metanorma-taste Taste::Base built from the flavor's
    # config.yaml), or +nil+ when the flavor has none. Direct flavors
    # expose it here so core consumers (AsciiDoc header override
    # processing, collection attribute extraction) read the flavor's own
    # data without registering a taste.
    #
    # @return [Object, nil] a taste-shaped data model, or +nil+.
    def flavor_data
      nil
    end

    # Apply the flavor's own AsciiDoc header attribute overrides before
    # parsing. Returns true when this processor supplied the overrides (a
    # direct flavor with its own data); false when the overrides come
    # from a registered taste (or there are none).
    #
    # @param attrs [Array<String>] AsciiDoc attribute strings (mutated).
    # @param options [Hash] compile options (mutated).
    # @return [Boolean] true when overrides were applied from flavor data.
    def process_input_adoc_overrides(attrs, options)
      data = flavor_data or return false
      data.process_input_adoc_overrides(attrs, options)
      true
    end

    # Mapping of output-format name to file extension. Subclasses
    # typically extend this with HTML / Word / PDF entries.
    #
    # @return [Hash{Symbol => String}] format symbol -> file extension.
    def output_formats
      {
        xml: "xml",
        presentation: "presentation.xml",
        rxl: "rxl",
      }
    end

    # Per-format "document model" publishing specs. Override in a flavor to
    # register injected reader + transformer classes for a document-model
    # output leg (Presentation/Semantic XML -> reader -> transformer -> XML),
    # so the flavor declares two classes rather than re-implementing the
    # read/transform/serialise chain in {#output}. The classes need not live
    # in the +Metanorma::+ tree.
    #
    # Each value is a Hash with keys:
    #   :reader                  - responds to +.from_xml(String)+ -> model
    #                              (required)
    #   :transformer             - responds to +.new(model, options)+; the
    #                              instance responds to +#transform+ -> target,
    #                              and the target responds to +#to_xml+
    #                              (required)
    #   :to_xml_options          - Hash splatted into +target.to_xml(**opts)+
    #                              (default +{}+)
    #   :strip_default_namespace - strip +xmlns="..."+ before +from_xml+
    #                              (default +false+)
    #   :post_process            - callable +(xml, transformer, options)+
    #                              -> xml (default identity)
    #
    # @return [Hash{Symbol => Hash}] format symbol -> spec. Empty by default,
    #   so flavors that do not use this leg are unaffected.
    def document_transformers
      {}
    end

    # The flavor's own {#document_transformers}, merged with the document-model
    # specs contributed by the active taste (+options[:supplied_type]+). Those
    # specs come from +Metanorma::TasteRegister+ when it supports the per-taste
    # hook; base flavors (no taste), and installed tastes without the hook, are
    # unaffected -- the base map is returned unchanged. {#document_transformers}
    # stays zero-arg (flavors override it) and the taste specs are merged on
    # top. No per-build state is kept on the shared processor instance: the
    # taste identity rides entirely on +options[:supplied_type]+.
    #
    # @param options [Hash] processor options; reads +:supplied_type+.
    # @return [Hash{Symbol => Hash}] merged format symbol -> spec.
    def effective_document_transformers(options = {})
      base = document_transformers
      taste = options[:supplied_type]
      unless taste && defined?(Metanorma::TasteRegister) &&
          Metanorma::TasteRegister.respond_to?(:document_transformers_for)
        return base
      end

      contributed = Metanorma::TasteRegister.document_transformers_for(taste)
      base.merge(contributed || {})
    end

    # Convert an input file to Metanorma semantic XML by routing it
    # through the {Metanorma::Input::Asciidoc} processor with this
    # processor's Asciidoctor backend. Override for non-Asciidoc
    # inputs.
    #
    # @param file [String] the raw input contents.
    # @param filename [String] the source filename (used for relative
    #   path resolution in includes).
    # @param options [Hash] passthrough options for the input
    #   processor; see {Metanorma::Input::Asciidoc#process}.
    # @return [String] Metanorma semantic XML.
    def input_to_isodoc(file, filename, options = {})
      Metanorma::Input::Asciidoc.new.process(file, filename,
                                             @asciidoctor_backend, options)
    end

    # def input_to_isodoc(file, filename)
    #   raise "This is an abstract class!"
    # end

    # Whether the given output extension is downstream of the
    # presentation XML stage (and therefore needs presentation XML
    # generated first). Defaults to true for HTML/Word/PDF. Other formats
    # such as RFC and STS are generated directly from semantic XML
    #
    # @param ext [Symbol] output-format symbol.
    # @return [Boolean]
    def use_presentation_xml(ext)
      case ext
      when :html, :doc, :docx, :pdf then true
      else
        false
      end
    end

    # Mutate +options+ in place to ensure +:output_formats+ is set.
    # Override to add other flavor-specific defaults.
    #
    # @param options [Hash] processor options.
    # @return [Hash] +options+ with +:output_formats+ defaulted.
    def options_preprocess(options)
      options[:output_formats] ||= output_formats
    end

    # Default output-writer. If +format+ is registered in
    # {#document_transformers}, render it through the document-model leg
    # ({#render_via_document_model}); otherwise dump the rendered output
    # string to a UTF-8 file. Flavors override this for binary formats
    # (Word, PDF) that need different post-processing, calling +super+ for
    # the document-model and passthrough cases.
    #
    # @param isodoc_node [String, nil] rendered output content, or the
    #   semantic XML string on the document-model semantic leg.
    # @param inname [String] source filename.
    # @param outname [String] destination path.
    # @param format [Symbol] output format.
    # @param options [Hash] processor options.
    # @return [Object] bytes written (passthrough) or the serialised XML
    #   string (document-model leg).
    def output(isodoc_node, inname, outname, format, options = {})
      options_preprocess(options)
      transformers = effective_document_transformers(options)
      if transformers.key?(format)
        render_via_document_model(isodoc_node, inname, outname, format,
                                  options, transformers.fetch(format))
      else
        File.open(outname, "w:UTF-8") { |f| f.write(isodoc_node) }
      end
    end

    # Render a document-model output leg: read the input XML into a model via
    # the registered reader, transform it, serialise, optionally post-process,
    # and write. The input XML comes from +isodoc_node+ (semantic leg) or,
    # when that is nil, from reading +inname+ (presentation leg) — so both
    # {#use_presentation_xml} settings are supported transparently. The driver
    # is duck-typed: it never names a concrete reader/transformer/target-model
    # gem, keeping those out of metanorma-core's dependencies.
    #
    # @param isodoc_node [String, nil] semantic XML string, or nil on the
    #   presentation leg.
    # @param inname [String] input filename (read on the presentation leg).
    # @param outname [String, nil] destination path; written when non-nil.
    # @param format [Symbol] output-format symbol; must be a key of
    #   {#document_transformers}.
    # @param options [Hash] processor options, passed to the transformer and
    #   post-processor.
    # @param spec [Hash, nil] pre-resolved transformer spec; when nil it is
    #   resolved from {#effective_document_transformers} (so callers that pass
    #   the old five-argument signature still work).
    # @return [String] the serialised (and post-processed) output XML.
    def render_via_document_model(isodoc_node, inname, outname, format, options,
                                  spec = nil)
      spec ||= effective_document_transformers(options).fetch(format)
      out = document_model_output(spec, isodoc_node, inname, options)
      File.open(outname, "w:UTF-8") { |f| f.write(out) } if outname
      out
    end

    def document_model_output(spec, isodoc_node, inname, options)
      xml = document_model_input_xml(isodoc_node, inname)
      xml = xml.gsub(/\sxmlns="[^"]*"/, "") if spec[:strip_default_namespace]
      model = document_model_for(spec.fetch(:reader), xml,
                                 presentation: isodoc_node.nil?)
      transformer = spec.fetch(:transformer).new(model, options)
      out = transformer.transform.to_xml(**(spec[:to_xml_options] || {}))
      post = spec[:post_process]
      post ? post.call(out, transformer, options) : out
    end
    private :document_model_output

    # Read +xml+ through +reader+. A presentation-leg read (not the semantic
    # leg, whose input is not presentation XML) goes through the compile's
    # presentation model cache when one is bound, so outputs sharing a
    # reader and XML share one parse.
    def document_model_for(reader, xml, presentation:)
      cache = presentation &&
        Metanorma::Core::PresentationModelCache.current
      return reader.from_xml(xml) unless cache

      cache.fetch_model(xml, reader) { reader.from_xml(xml) }
    end
    private :document_model_for

    # Resolve the input XML string from whichever leg fired: the semantic
    # leg passes the XML as +isodoc_node+; the presentation leg passes nil
    # and the presentation-XML file path as +inname+.
    #
    # @param isodoc_node [String, nil] semantic XML string, or nil.
    # @param inname [String] presentation-XML file path (used when node nil).
    # @return [String] the input XML.
    def document_model_input_xml(isodoc_node, inname)
      return isodoc_node if isodoc_node

      File.read(inname, encoding: "UTF-8")
    end
    private :document_model_input_xml

    # Read processor-relevant options from the input file's header
    # via {Metanorma::Input::Asciidoc#extract_options}, merging in
    # this processor's +output_formats+ for downstream stages.
    #
    # @param file [String] raw input contents.
    # @return [Hash] extracted options.
    def extract_options(file)
      Metanorma::Input::Asciidoc.new.extract_options(file)
        .merge(output_formats: output_formats)
    end

    # Read metanorma-specific options from the input file's header
    # via {Metanorma::Input::Asciidoc#extract_metanorma_options}.
    #
    # @param file [String] raw input contents.
    # @return [Hash] metanorma-specific options
    #   (+:type+, +:extensions+, +:relaton+, +:asciimath+, +:novalid+).
    def extract_metanorma_options(file)
      Metanorma::Input::Asciidoc.new.extract_metanorma_options(file)
    end
  end
end